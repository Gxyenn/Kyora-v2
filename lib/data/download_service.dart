import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';

class DownloadSource {
  const DownloadSource({
    required this.quality,
    required this.host,
    required this.url,
    this.headers = const {},
  });
  factory DownloadSource.fromJson(Map<String, dynamic> j) => DownloadSource(
    quality: '${j['quality'] ?? ''}',
    host: '${j['host'] ?? ''}',
    url: '${j['url'] ?? ''}',
    headers: (j['headers'] is Map
        ? (j['headers'] as Map).map((k, v) => MapEntry('$k', '$v'))
        : const <String, String>{}),
  );
  final String quality, host, url;
  final Map<String, String> headers;
  Map<String, dynamic> toJson() => {
    'quality': quality,
    'host': host,
    'url': url,
    'headers': headers,
  };
}

class DownloadTask {
  DownloadTask({
    required this.episodeSlug,
    required this.animeSlug,
    required this.animeTitle,
    required this.episodeTitle,
    required this.poster,
    required this.sources,
    required this.directory,
    this.status = 'queued',
    this.received = 0,
    this.total = 0,
    this.filePath = '',
    this.error = '',
    this.createdAt = 0,
  });
  factory DownloadTask.fromJson(Map<String, dynamic> j) => DownloadTask(
    episodeSlug: '${j['episodeSlug'] ?? ''}',
    animeSlug: '${j['animeSlug'] ?? ''}',
    animeTitle: '${j['animeTitle'] ?? ''}',
    episodeTitle: '${j['episodeTitle'] ?? ''}',
    poster: '${j['poster'] ?? ''}',
    sources: (j['sources'] is List ? j['sources'] as List : const [])
        .whereType<Map>()
        .map((e) => DownloadSource.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    directory: '${j['directory'] ?? ''}',
    status: '${j['status'] ?? 'paused'}',
    received: j['received'] is num ? (j['received'] as num).toInt() : 0,
    total: j['total'] is num ? (j['total'] as num).toInt() : 0,
    filePath: '${j['filePath'] ?? ''}',
    error: '${j['error'] ?? ''}',
    createdAt: j['createdAt'] is num ? (j['createdAt'] as num).toInt() : 0,
  );
  final String episodeSlug, animeSlug, animeTitle, episodeTitle, poster;
  final List<DownloadSource> sources;
  final String directory;
  String status; // queued | downloading | paused | done | error
  int received, total;
  String filePath, error;
  final int createdAt;
  double get progress => total > 0 ? (received / total).clamp(0, 1) : 0;
  bool get done => status == 'done';

  Map<String, dynamic> toJson() => {
    'episodeSlug': episodeSlug,
    'animeSlug': animeSlug,
    'animeTitle': animeTitle,
    'episodeTitle': episodeTitle,
    'poster': poster,
    'sources': sources.map((e) => e.toJson()).toList(),
    'directory': directory,
    'status': status,
    'received': received,
    'total': total,
    'filePath': filePath,
    'error': error,
    'createdAt': createdAt,
  };
}

/// Pengelola unduhan offline: MP4 dengan resume HTTP Range, HLS (m3u8 + segmen),
/// multi-host fallback, dan penyimpanan metadata di SharedPreferences.
class DownloadManager extends ChangeNotifier {
  DownloadManager._();
  static final DownloadManager instance = DownloadManager._();
  static const _key = 'downloads:v1';
  final List<DownloadTask> tasks = [];
  final Set<String> _active = {};
  final Set<String> _paused = {};
  SharedPreferences? _prefs;
  Directory? _root;
  bool _initialized = false;

  Future<void> init(SharedPreferences prefs) async {
    if (_initialized) return;
    _prefs = prefs;
    _initialized = true;
    try {
      final docs = await getApplicationDocumentsDirectory();
      _root = Directory('${docs.path}/downloads');
      await _root!.create(recursive: true);
    } catch (_) {}
    try {
      final raw = prefs.getString(_key);
      if (raw != null) {
        final list = jsonDecode(raw);
        if (list is List) {
          tasks.addAll(
            list.whereType<Map>().map(
              (e) => DownloadTask.fromJson(Map<String, dynamic>.from(e)),
            ),
          );
          for (final t in tasks) {
            if (t.status == 'downloading' || t.status == 'queued') {
              t.status = 'paused';
            }
            if (t.done &&
                t.filePath.isNotEmpty &&
                !File(t.filePath).existsSync()) {
              t.status = 'error';
              t.error = 'Berkas unduhan tidak ditemukan.';
            }
          }
        }
      }
    } catch (_) {}
    _save();
    notifyListeners();
  }

  DownloadTask? byEpisode(String slug) =>
      tasks.where((t) => t.episodeSlug == slug).firstOrNull;

  Future<void> _save() async {
    try {
      await _prefs?.setString(
        _key,
        jsonEncode(tasks.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<DownloadTask?> enqueue({
    required String episodeSlug,
    required String animeSlug,
    required String animeTitle,
    required String episodeTitle,
    required String poster,
    required List<DownloadSource> sources,
  }) async {
    final valid = sources.where((s) => s.url.startsWith('http')).toList();
    if (valid.isEmpty) return null;
    final old = byEpisode(episodeSlug);
    if (old != null) {
      if (old.done) return old;
      await delete(episodeSlug);
    }
    final safe = episodeSlug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dir = '${_root?.path ?? ''}/$safe';
    final task = DownloadTask(
      episodeSlug: episodeSlug,
      animeSlug: animeSlug,
      animeTitle: animeTitle,
      episodeTitle: episodeTitle,
      poster: poster,
      sources: valid,
      directory: dir,
      status: 'queued',
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    tasks.insert(0, task);
    await _save();
    notifyListeners();
    unawaited(_run(task));
    return task;
  }

  Future<void> pause(String slug) async {
    _paused.add(slug);
    final t = byEpisode(slug);
    if (t != null && t.status == 'downloading') {
      t.status = 'paused';
      await _save();
      notifyListeners();
    }
  }

  Future<void> resume(String slug) async {
    final t = byEpisode(slug);
    if (t == null || t.done) return;
    _paused.remove(slug);
    t.error = '';
    unawaited(_run(t));
  }

  Future<void> delete(String slug) async {
    _paused.add(slug);
    final t = byEpisode(slug);
    if (t != null) {
      tasks.remove(t);
      try {
        final dir = Directory(t.directory);
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
      await _save();
      notifyListeners();
    }
  }

  Future<void> _run(DownloadTask task) async {
    if (_active.contains(task.episodeSlug)) return;
    _active.add(task.episodeSlug);
    _paused.remove(task.episodeSlug);
    task.status = 'downloading';
    task.error = '';
    notifyListeners();
    try {
      final dir = Directory(task.directory);
      if (!await dir.exists()) await dir.create(recursive: true);
      Object? lastError;
      for (final source in task.sources) {
        if (_paused.contains(task.episodeSlug)) return;
        try {
          final isHls = source.url
              .toLowerCase()
              .split('?')
              .first
              .endsWith('.m3u8');
          if (isHls) {
            final file = await _downloadHls(task, source, dir);
            if (file == null) continue;
            task.filePath = file.path;
          } else {
            final file = await _downloadFile(task, source, dir);
            if (file == null) continue;
            task.filePath = file.path;
          }
          task.status = 'done';
          task.received = task.total;
          task.error = '';
          await _save();
          notifyListeners();
          return;
        } catch (e) {
          lastError = e;
        }
      }
      if (_paused.contains(task.episodeSlug)) {
        task.status = 'paused';
      } else {
        task.status = 'error';
        task.error = lastError == null
            ? 'Semua sumber unduhan gagal.'
            : 'Unduhan gagal. Coba lagi atau pilih host lain.';
      }
    } catch (e) {
      task.status = _paused.contains(task.episodeSlug) ? 'paused' : 'error';
      task.error = 'Unduhan gagal. Coba lagi.';
    } finally {
      _active.remove(task.episodeSlug);
      await _save();
      notifyListeners();
    }
  }

  Map<String, String> _headers(DownloadSource s) => {
    'Accept': '*/*',
    'User-Agent': AppConfig.streamAgent,
    ...s.headers,
  };

  Future<File?> _downloadFile(
    DownloadTask task,
    DownloadSource source,
    Directory dir,
  ) async {
    final name =
        '${source.quality.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_').isEmpty ? 'video' : source.quality.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.mp4';
    final file = File('${dir.path}/$name');
    final part = File('${dir.path}/$name.part');
    var start = 0;
    if (await part.exists()) start = await part.length();
    if (start > 0 && await file.exists()) {
      task.total = await file.length();
      task.received = task.total;
      return file;
    }
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(source.url))
        ..headers.addAll(_headers(source));
      if (start > 0) req.headers['Range'] = 'bytes=$start-';
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200 && res.statusCode != 206) {
        throw Exception('HTTP ${res.statusCode}');
      }
      var append = start > 0 && res.statusCode == 206;
      if (!append) start = 0;
      final totalHeader = res.headers['content-range']?.split('/').last;
      final length = int.tryParse(totalHeader ?? '') ?? res.contentLength ?? 0;
      task.total = length > 0 ? length + (append ? start : 0) : 0;
      task.received = start;
      final sink = part.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var lastSave = DateTime.now();
      await for (final chunk in res.stream) {
        if (_paused.contains(task.episodeSlug)) {
          await sink.flush();
          await sink.close();
          client.close();
          return null;
        }
        sink.add(chunk);
        task.received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastSave).inMilliseconds > 400) {
          lastSave = now;
          notifyListeners();
          unawaited(_save());
        }
      }
      await sink.flush();
      await sink.close();
      if (await file.exists()) await file.delete();
      final done = await part.rename(file.path);
      return done;
    } finally {
      client.close();
    }
  }

  Future<File?> _downloadHls(
    DownloadTask task,
    DownloadSource source,
    Directory dir,
  ) async {
    final client = http.Client();
    try {
      final base = Uri.parse(source.url);
      var text = await _getText(client, base, _headers(source));
      // Master playlist: pilih bandwidth tertinggi.
      if (text.contains('#EXT-X-STREAM-INF')) {
        final lines = const LineSplitter().convert(text);
        String? bestUrl;
        var bestBandwidth = -1;
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i].trim();
          if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
          final m = RegExp(r'BANDWIDTH=(\d+)').firstMatch(line);
          final bw = int.tryParse(m?.group(1) ?? '') ?? 0;
          String? next;
          for (var j = i + 1; j < lines.length; j++) {
            if (lines[j].trim().isNotEmpty && !lines[j].startsWith('#')) {
              next = lines[j].trim();
              break;
            }
          }
          if (next != null && bw > bestBandwidth) {
            bestBandwidth = bw;
            bestUrl = next;
          }
        }
        if (bestUrl == null) throw Exception('Master HLS kosong');
        final child = base.resolve(bestUrl);
        text = await _getText(client, child, _headers(source));
        return _downloadHlsPlaylist(client, task, child, text, dir, source);
      }
      return _downloadHlsPlaylist(client, task, base, text, dir, source);
    } finally {
      client.close();
    }
  }

  Future<File?> _downloadHlsPlaylist(
    http.Client client,
    DownloadTask task,
    Uri base,
    String text,
    Directory dir,
    DownloadSource source,
  ) async {
    if (text.contains('METHOD=AES-128')) {
      throw Exception('HLS terenkripsi belum didukung');
    }
    final lines = const LineSplitter().convert(text);
    final out = <String>[];
    final segments = <Uri>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) {
        if (line.startsWith('#EXT-X-KEY')) continue;
        out.add(line);
      } else {
        final uri = base.resolve(line);
        final index = segments.length;
        segments.add(uri);
        final ext = uri.path.contains('.')
            ? uri.path.substring(uri.path.lastIndexOf('.'))
            : '.ts';
        out.add('seg_${index.toString().padLeft(5, '0')}$ext');
      }
    }
    if (segments.isEmpty) throw Exception('Playlist HLS tidak berisi segmen');
    task.total = segments.length;
    task.received = 0;
    for (var i = 0; i < segments.length; i++) {
      if (_paused.contains(task.episodeSlug)) return null;
      final ext = segments[i].path.contains('.')
          ? segments[i].path.substring(segments[i].path.lastIndexOf('.'))
          : '.ts';
      final file = File('${dir.path}/seg_${i.toString().padLeft(5, '0')}$ext');
      if (await file.exists() && await file.length() > 0) {
        task.received = i + 1;
        continue;
      }
      final res = await client
          .get(segments[i], headers: _headers(source))
          .timeout(const Duration(seconds: 40));
      if (res.statusCode != 200) {
        throw Exception('Segmen HTTP ${res.statusCode}');
      }
      await file.writeAsBytes(res.bodyBytes, flush: true);
      task.received = i + 1;
      notifyListeners();
      unawaited(_save());
    }
    final playlist = File('${dir.path}/index.m3u8');
    await playlist.writeAsString(out.join('\n'), flush: true);
    return playlist;
  }

  Future<String> _getText(
    http.Client client,
    Uri uri,
    Map<String, String> headers,
  ) async {
    final res = await client
        .get(uri, headers: headers)
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('Playlist HTTP ${res.statusCode}');
    }
    return res.body;
  }
}
