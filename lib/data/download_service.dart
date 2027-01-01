import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import 'cache_swr.dart';
import 'catalog_api.dart';
import 'extra_models.dart';
import 'hls_unduh.dart';
import 'models.dart';
import 'unduh_komik.dart';

class DownloadSource {
  const DownloadSource({
    required this.quality,
    required this.host,
    required this.url,
    this.headers = const {},
    this.diambilPadaMs = 0,
  });
  factory DownloadSource.fromJson(Map<String, dynamic> j) => DownloadSource(
    quality: '${j['quality'] ?? ''}',
    host: '${j['host'] ?? ''}',
    url: '${j['url'] ?? ''}',
    headers: (j['headers'] is Map
        ? (j['headers'] as Map).map((k, v) => MapEntry('$k', '$v'))
        : const <String, String>{}),
    diambilPadaMs: j['diambilPadaMs'] is num
        ? (j['diambilPadaMs'] as num).toInt()
        : 0,
  );
  final String quality, host, url;
  final Map<String, String> headers;

  /// Kapan URL ini diambil dari katalog (ms epoch). URL unduhan membawa
  /// token kedaluwarsa ±1 jam, jadi sumber hanya sah [ttlSumberUnduhan];
  /// catatan lama tanpa cap waktu (0) dianggap sudah kedaluwarsa.
  final int diambilPadaMs;

  static const ttlSumberUnduhan = Duration(minutes: 30);

  bool kedaluwarsaPada(DateTime sekarang) =>
      diambilPadaMs <= 0 ||
      sekarang.millisecondsSinceEpoch - diambilPadaMs >=
          ttlSumberUnduhan.inMilliseconds;

  DownloadSource denganCapWaktu(int ms) => DownloadSource(
    quality: quality,
    host: host,
    url: url,
    headers: headers,
    diambilPadaMs: ms,
  );

  bool get isHls {
    final path = url.toLowerCase().split('?').first;
    return path.endsWith('.m3u8');
  }

  Map<String, dynamic> toJson() => {
    'quality': quality,
    'host': host,
    'url': url,
    'headers': headers,
    'diambilPadaMs': diambilPadaMs,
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
    this.akun = 'guest',
    this.quality = '',
    this.host = '',
    this.status = 'queued',
    this.received = 0,
    this.total = 0,
    this.filePath = '',
    this.error = '',
    this.createdAt = 0,
    this.updatedAt = 0,
    this.episodeNumber = '',
    this.sizeBytes = 0,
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
    akun: '${j['akun'] ?? 'guest'}',
    quality: '${j['quality'] ?? ''}',
    host: '${j['host'] ?? ''}',
    status: '${j['status'] ?? 'paused'}',
    received: j['received'] is num ? (j['received'] as num).toInt() : 0,
    total: j['total'] is num ? (j['total'] as num).toInt() : 0,
    filePath: '${j['filePath'] ?? ''}',
    error: '${j['error'] ?? ''}',
    createdAt: j['createdAt'] is num ? (j['createdAt'] as num).toInt() : 0,
    updatedAt: j['updatedAt'] is num ? (j['updatedAt'] as num).toInt() : 0,
    episodeNumber: '${j['episodeNumber'] ?? ''}',
    sizeBytes: j['sizeBytes'] is num ? (j['sizeBytes'] as num).toInt() : 0,
  );
  final String episodeSlug, animeSlug, animeTitle, episodeTitle, poster;
  final String directory;

  /// Ruang akun pemilik unduhan (isolasi per akun, cermin `tasks__<id>`
  /// Kotlin). Berkasnya pun di folder akun ini.
  final String akun;

  /// Sumber terakhir yang benar-benar dipakai (cadangan resume saat
  /// katalog tak terjangkau). URL antrean TIDAK dibekukan di sini:
  /// sumber disegarkan dari endpoint episode saat unduhan mulai.
  List<DownloadSource> sources;

  /// Kualitas yang diminta, diganti label yang benar-benar dipakai
  /// (untuk HLS: tinggi varian terpilih, mis. `720p`).
  String quality;
  String host;
  String status; // queued | downloading | paused | done | error
  int received, total;
  String filePath, error;
  final int createdAt;
  int updatedAt;

  /// Nomor episode/chapter untuk label dan pengurutan daftar unduhan.
  String episodeNumber;

  /// Ukuran sebenarnya di disk (byte) saat selesai. Untuk komik
  /// [received]/[total] menghitung halaman, jadi ukuran tidak bisa
  /// diturunkan dari sana; video mengisinya dari berkas hasil.
  int sizeBytes;

  /// Chapter komik dikenali dari awalan slug (mg--/mw--/mh--), sama
  /// seperti `ModeKonten.slugKomik` Kotlin — bukan field terpisah
  /// supaya catatan lama tetap terbaca benar.
  bool get komik => slugKomikUnduh(episodeSlug);
  String get satuan => komik ? 'Chapter' : 'Episode';

  /// Ukuran untuk ditampilkan: [sizeBytes] tercatat, atau dihitung
  /// dari disk (berkas video lama / halaman komik yang sudah turun).
  int get ukuran => sizeBytes > 0 ? sizeBytes : ukuranDisk;

  double get progress => total > 0 ? (received / total).clamp(0, 1) : 0;
  bool get done => status == 'done';

  /// Ukuran di disk (berkas selesai, atau `.part` yang sedang jalan).
  /// HLS audio-terpisah: jumlah trek video + audio di folder episode.
  int get ukuranDisk {
    try {
      if (komik) {
        // filePath menunjuk manifes; ukurannya halaman-halaman di folder.
        var jumlah = 0;
        final dir = Directory(directory);
        if (dir.existsSync()) {
          for (final e in dir.listSync()) {
            if (e is File && !e.path.endsWith('.part')) {
              jumlah += e.lengthSync();
            }
          }
        }
        return jumlah;
      }
      if (done && filePath.isNotEmpty) {
        final f = File(filePath);
        if (filePath.endsWith('.m3u8')) {
          var jumlah = 0;
          for (final e in Directory(directory).listSync()) {
            if (e is File && !e.path.endsWith('.m3u8')) {
              jumlah += e.lengthSync();
            }
          }
          return jumlah;
        }
        if (f.existsSync()) return f.lengthSync();
      }
      var jumlah = 0;
      final dir = Directory(directory);
      if (dir.existsSync()) {
        for (final e in dir.listSync()) {
          if (e is File && e.path.endsWith('.part')) jumlah += e.lengthSync();
        }
      }
      if (jumlah > 0) return jumlah;
    } catch (_) {}
    // Berkas langsung: received/total memang byte.
    return done && total > 0 ? total : 0;
  }

  Map<String, dynamic> toJson() => {
    'episodeSlug': episodeSlug,
    'animeSlug': animeSlug,
    'animeTitle': animeTitle,
    'episodeTitle': episodeTitle,
    'poster': poster,
    // URL bertoken tidak disimpan lebih lama dari masa sahnya, dan
    // unduhan selesai tidak membutuhkannya lagi sama sekali.
    'sources': done
        ? const []
        : sources
              .where((e) => !e.kedaluwarsaPada(DateTime.now()))
              .map((e) => e.toJson())
              .toList(),
    'directory': directory,
    'akun': akun,
    'quality': quality,
    'host': host,
    'status': status,
    'received': received,
    'total': total,
    'filePath': filePath,
    'error': error,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'episodeNumber': episodeNumber,
    'sizeBytes': sizeBytes,
  };
}

/// Ukuran ringkas ala `AnimeUnduhan.ukuranTeks` Kotlin: `1,4 GB`/`320 MB`.
String formatUkuranUnduhan(int b) {
  if (b <= 0) return '—';
  final kb = b / 1024.0;
  final mb = kb / 1024.0;
  final gb = mb / 1024.0;
  String koma(double v) => v.toStringAsFixed(1).replaceAll('.', ',');
  if (gb >= 1.0) return '${koma(gb)} GB';
  if (mb >= 1.0) return '${mb.toStringAsFixed(0)} MB';
  return '${kb.toStringAsFixed(0)} KB';
}

/// Label kualitas baku — port `KyoraDownloads.labelKualitas` Kotlin.
String labelKualitasUnduhan(String? kualitas) {
  final s = kualitas?.trim() ?? '';
  final angka = RegExp(r'(\d{3,4})').firstMatch(s)?.group(1);
  if (angka != null) return '${angka}p';
  final r = s.toLowerCase();
  if (r.contains('4k')) return '2160p';
  if (r.contains('fhd')) return '1080p';
  if (r.contains('hd')) return '720p';
  if (r.contains('sd')) return '480p';
  return s.isEmpty ? 'Video' : s;
}

/// Validasi hasil unduhan — port `validasiBerkas` Kotlin: content-type
/// halaman galat ditolak, lalu magic bytes harus video (MP4 `ftyp` di
/// offset 4, WebM/Matroska `1A45DFA3`, MPEG-TS `0x47`). Trek audio
/// terpisah menerima juga ADTS/MP3/Ogg. Mengembalikan pesan galat atau
/// null bila sah.
String? galatMagicBytes(
  List<int> head,
  String? contentType, {
  bool audio = false,
}) {
  final ct = (contentType ?? '').toLowerCase();
  if (ct.contains('text/html') ||
      ct.contains('application/json') ||
      ct.contains('text/plain')) {
    return 'Server mengirim halaman web, bukan berkas video';
  }
  if (head.length < 12) return 'Berkas video tidak lengkap';
  final mp4 =
      head[4] == 0x66 && head[5] == 0x74 && head[6] == 0x79 && head[7] == 0x70;
  final webm =
      head[0] == 0x1A && head[1] == 0x45 && head[2] == 0xDF && head[3] == 0xA3;
  final ts = head[0] == 0x47;
  if (mp4 || webm || ts) return null;
  if (audio) {
    final adts = head[0] == 0xFF && (head[1] & 0xF6) == 0xF0;
    final mp3 =
        (head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) ||
        (head[0] == 0xFF && (head[1] & 0xE0) == 0xE0);
    final ogg =
        head[0] == 0x4F &&
        head[1] == 0x67 &&
        head[2] == 0x67 &&
        head[3] == 0x53;
    if (adts || mp3 || ogg) return null;
  }
  return 'Berkas yang diunduh bukan video yang bisa diputar';
}

/// Total byte yang benar untuk resume: `Content-Range: bytes a-b/TOTAL`
/// adalah total keseluruhan (bukan ditambah posisi mulai — bug lama),
/// 206 tanpa Content-Range = mulai + Content-Length.
int totalResumeUnduhan({
  required int statusCode,
  required int mulai,
  required int? contentLength,
  required String? contentRange,
}) {
  final totalRange = int.tryParse((contentRange ?? '').split('/').last.trim());
  if (totalRange != null && totalRange > 0) return totalRange;
  final panjang = contentLength ?? 0;
  if (statusCode == 206 && panjang > 0) return mulai + panjang;
  return panjang > 0 ? panjang : 0;
}

/// Awal rentang dari `Content-Range: bytes AWAL-akhir/total`.
int? awalContentRange(String? contentRange) {
  final m = RegExp(r'bytes\s+(\d+)-').firstMatch(contentRange ?? '');
  return int.tryParse(m?.group(1) ?? '');
}

/// Penyegar sumber: daftar sumber segar terurut untuk satu tugas,
/// dipanggil saat unduhan benar-benar mulai (bukan saat enqueue).
typedef PenyegarSumberUnduhan =
    Future<List<DownloadSource>> Function(DownloadTask task);

class _Jeda implements Exception {
  const _Jeda();
}

class _Batal implements Exception {
  const _Batal(this.pesan);
  final String pesan;
}

/// Pengelola unduhan offline — port `KyoraDownloads` + `DownloadStore`
/// Kotlin:
///
/// - antrean paralel terbatas **3** (`maxParalel` Kotlin),
/// - per-akun: catatan `downloads:v2:<akun>` + folder berkas per akun,
/// - URL sumber disegarkan dari endpoint episode saat mulai; sumber
///   saat enqueue hanya cache memori + cadangan terakhir yang dipakai,
/// - resume Range dengan total benar + tangani 416 (mulai ulang),
/// - validasi content-type + magic bytes sebelum dianggap selesai,
/// - HLS: MAP, byte-range, audio terpisah, ENDLIST, resume per segmen
///   (`.seg`), tolak EXT-X-KEY non-NONE; label = varian terpilih,
/// - foreground service Android (notifikasi progres + Jeda/Batal)
///   menahan proses; pekerjaan tetap di isolate Dart ini — persis
///   pembagian Kotlin (DownloadService hanya lapisan notifikasi,
///   KyoraDownloads yang bekerja di proses yang sama),
/// - chapter komik (slug mg--/mw--/mh--) lewat mesin
///   `unduh_komik.dart` di antrean yang sama: ikut batas 3, ruang
///   per-akun, dan notifikasi FGS (received/total = halaman).
class DownloadManager extends ChangeNotifier {
  DownloadManager._({
    http.Client Function()? klien,
    PenyegarSumberUnduhan? penyegar,
    Directory? root,
    bool pakaiFgs = true,
    this.klienGambar,
    this.pengambilChapter,
    this.jedaUlangChapter = const Duration(seconds: 15),
    DateTime Function()? sekarang,
  }) : _klienFactory = klien ?? http.Client.new,
       _penyegar = penyegar,
       _rootAwal = root,
       _pakaiFgs = pakaiFgs,
       _sekarang = sekarang ?? DateTime.now {
    _cacheSumber = CacheLru(
      maksEntri: 24,
      ttl: DownloadSource.ttlSumberUnduhan,
      sekarang: _sekarang,
    );
  }
  static final DownloadManager instance = DownloadManager._();

  @visibleForTesting
  factory DownloadManager.untukTest({
    http.Client Function()? klien,
    PenyegarSumberUnduhan? penyegar,
    Directory? root,
    http.Client? klienGambar,
    Future<ChapterPage> Function(String slug)? pengambilChapter,
    Duration jedaUlangChapter = const Duration(seconds: 15),
    DateTime Function()? sekarang,
  }) => DownloadManager._(
    klien: klien,
    penyegar: penyegar,
    root: root,
    pakaiFgs: false,
    klienGambar: klienGambar,
    pengambilChapter: pengambilChapter,
    jedaUlangChapter: jedaUlangChapter,
    sekarang: sekarang,
  );

  /// Alias ejaan area komik untuk [untukTest].
  @visibleForTesting
  factory DownloadManager.untukTes({
    Directory? root,
    http.Client? klienGambar,
    Future<ChapterPage> Function(String slug)? pengambilChapter,
    Duration jedaUlangChapter = const Duration(seconds: 15),
  }) => DownloadManager.untukTest(
    root: root,
    klienGambar: klienGambar,
    pengambilChapter: pengambilChapter,
    jedaUlangChapter: jedaUlangChapter,
  );

  /// Batas unduhan bersamaan — persis `maxParalel = 3` Kotlin.
  static const maxParalel = 3;
  static const _kunciLegacy = 'downloads:v1';
  static String _kunci(String akun) => 'downloads:v2:$akun';
  static const _channel = MethodChannel('kyora/downloads');

  final http.Client Function() _klienFactory;
  final PenyegarSumberUnduhan? _penyegar;
  final Directory? _rootAwal;
  final bool _pakaiFgs;
  final DateTime Function() _sekarang;

  /// Naik saat notifikasi unduhan diketuk (buka halaman Unduhan).
  final ValueNotifier<int> bukaUnduhan = ValueNotifier(0);

  /// Pengambil isi chapter segar dari katalog, dipasang saat app mulai
  /// (`main.dart`). Diambil ulang saat tugas benar-benar jalan karena
  /// URL gambar bisa kedaluwarsa — sama seperti Kotlin.
  Future<ChapterPage> Function(String slug)? pengambilChapter;

  /// Katalog bersama milik AppState (dipasang di `main.dart`) supaya
  /// cache stream 30 menit + invalidasi ruang akun yang sama berlaku
  /// untuk unduhan; tanpa ini dibuat katalog sendiri sebagai cadangan.
  CatalogApi? katalogBersama;

  /// Klien HTTP halaman komik; null = klien baru per chapter.
  http.Client? klienGambar;

  /// Jeda ulangan pembatas laju server saat mengambil chapter.
  Duration jedaUlangChapter;

  /// Dipanggil setiap status/progres unduhan berubah (cermin
  /// `KyoraDownloads.onPerubahan` Kotlin). Notifikasi FGS internal
  /// sudah tersambung lewat [_sinkronFgs]; ini titik dengar tambahan.
  void Function()? onPerubahan;

  @override
  void notifyListeners() {
    super.notifyListeners();
    onPerubahan?.call();
  }

  List<DownloadTask> tasks = [];
  final Set<String> _active = {};
  final Set<String> _paused = {};
  final Set<String> _dibatalkan = {};
  final Set<DownloadTask> _dihapus = {};

  /// Stream yang sudah diketahui dari detail/watch — hanya memori,
  /// tidak ditulis ke disk (tokennya bisa kedaluwarsa), cermin
  /// `CacheStream` Kotlin. Dibatasi 24 episode + TTL 30 menit.
  late final CacheLru<String, List<DownloadSource>> _cacheSumber;
  SharedPreferences? _prefs;
  Directory? _root;
  CatalogApi? _catalog;
  String _akun = 'guest';
  bool _initialized = false;
  bool _fgsJalan = false;
  bool _fgsDihentikanManual = false;
  int _selesaiAwalFgs = 0;
  DateTime _fgsTerakhir = DateTime.fromMillisecondsSinceEpoch(0);

  String get akun => _akun;
  bool get sedangSibuk =>
      _active.isNotEmpty || tasks.any((t) => t.status == 'queued');

  Future<void> init(SharedPreferences prefs) async {
    if (_initialized) return;
    _prefs = prefs;
    _initialized = true;
    _root = _rootAwal;
    if (_root == null) {
      try {
        final docs = await getApplicationDocumentsDirectory();
        _root = Directory('${docs.path}/downloads');
      } catch (_) {}
    }
    try {
      await _root?.create(recursive: true);
    } catch (_) {}
    if (_pakaiFgs) {
      _channel.setMethodCallHandler((call) async {
        switch (call.method) {
          case 'jedaSemua':
            await pauseAll();
          case 'batalSemua':
            await cancelAll();
          case 'bukaUnduhan':
            unawaited(_panggilFgs('ambilBukaUnduhan', const {}));
            bukaUnduhan.value++;
        }
        return null;
      });
      // Ketukan notifikasi saat cold start: ambil sinyal tertunda.
      unawaited(() async {
        try {
          final tertunda = await _channel.invokeMethod<bool>(
            'ambilBukaUnduhan',
          );
          if (tertunda == true) bukaUnduhan.value++;
        } catch (_) {}
      }());
    }
    _muatAkun(_akun);
    notifyListeners();
    _pump();
  }

  /// Ganti ruang akun (login/logout/ganti pengguna). Unduhan aktif
  /// akun lama dijeda (berkas `.part` tetap, bisa dilanjutkan saat
  /// akun itu masuk lagi); daftar yang tampil milik akun baru saja.
  Future<void> setAccount(String? id) async {
    final baru = (id == null || id.isEmpty) ? 'guest' : id;
    if (!_initialized || baru == _akun) return;
    _cacheSumber.bersihkan();
    for (final t in tasks) {
      if (_active.contains(t.episodeSlug)) _paused.add(t.episodeSlug);
    }
    await _save();
    _akun = baru;
    _muatAkun(baru);
    notifyListeners();
    _sinkronFgs(paksa: true);
    _pump();
  }

  void _muatAkun(String akun) {
    final prefs = _prefs;
    tasks = [];
    if (prefs == null) return;
    var raw = prefs.getString(_kunci(akun));
    if (raw == null) {
      // Migrasi sekali dari format lama tanpa akun: diadopsi akun
      // pertama yang memuat sesudah pembaruan ini.
      final legacy = prefs.getString(_kunciLegacy);
      if (legacy != null) {
        raw = legacy;
        unawaited(prefs.remove(_kunciLegacy));
      }
    }
    if (raw == null) return;
    try {
      final list = jsonDecode(raw);
      if (list is! List) return;
      tasks = list
          .whereType<Map>()
          .map((e) => DownloadTask.fromJson(Map<String, dynamic>.from(e)))
          .where((t) => t.episodeSlug.isNotEmpty)
          .toList();
      for (final t in tasks) {
        t.sources = t.done
            ? []
            : t.sources.where((e) => !e.kedaluwarsaPada(_sekarang())).toList();
        if (t.quality.isEmpty && t.sources.isNotEmpty) {
          t.quality = t.sources.first.quality;
        }
        if (t.host.isEmpty && t.sources.isNotEmpty) {
          t.host = t.sources.first.host;
        }
        if (t.status == 'downloading') t.status = 'paused';
        if (t.done && (t.filePath.isEmpty || !File(t.filePath).existsSync())) {
          t.status = 'error';
          t.error = 'Berkas unduhan tidak ditemukan.';
        }
      }
      tasks.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      tasks = [];
    }
    unawaited(_save());
  }

  DownloadTask? byEpisode(String slug) =>
      tasks.where((t) => t.episodeSlug == slug).firstOrNull;

  Future<void> _save() async {
    try {
      await _prefs?.setString(
        _kunci(_akun),
        jsonEncode(tasks.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Simpan tugas yang mungkin milik akun lain (baru dijeda karena
  /// ganti akun selagi jalan) ke ruang akunnya sendiri.
  Future<void> _simpanTugas(DownloadTask task) async {
    if (task.akun == _akun) return _save();
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      final raw = prefs.getString(_kunci(task.akun));
      final list = raw == null ? <dynamic>[] : jsonDecode(raw) as List;
      final peta = list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final i = peta.indexWhere((e) => e['episodeSlug'] == task.episodeSlug);
      if (i >= 0) {
        peta[i] = task.toJson();
      } else if (!_dihapus.contains(task)) {
        peta.add(task.toJson());
      }
      await prefs.setString(_kunci(task.akun), jsonEncode(peta));
    } catch (_) {}
  }

  void _sentuh(DownloadTask task) {
    task.updatedAt = DateTime.now().millisecondsSinceEpoch;
    if (task.akun == _akun) notifyListeners();
    unawaited(_simpanTugas(task));
    _sinkronFgs();
  }

  Future<DownloadTask?> enqueue({
    required String episodeSlug,
    required String animeSlug,
    required String animeTitle,
    required String episodeTitle,
    required String poster,
    required List<DownloadSource> sources,
    String? quality,
    String episodeNumber = '',
  }) async {
    final valid = sources.where((s) => s.url.startsWith('http')).toList();
    final preferensi = (quality != null && quality.isNotEmpty)
        ? quality
        : (valid.isNotEmpty ? valid.first.quality : '');
    if (valid.isEmpty && preferensi.isEmpty) return null;
    // Sumber saat enqueue hanya cache memori (cadangan), bukan dibekukan.
    if (valid.isNotEmpty) {
      final kini = _sekarang().millisecondsSinceEpoch;
      _cacheSumber.simpan(episodeSlug, [
        for (final s in valid) s.diambilPadaMs > 0 ? s : s.denganCapWaktu(kini),
      ]);
    }
    final old = byEpisode(episodeSlug);
    if (old != null) {
      if (old.done && File(old.filePath).existsSync()) return old;
      if (_active.contains(episodeSlug) || old.status == 'queued') return old;
      // Gagal/dijeda: pakai ulang catatan + berkas .part untuk resume.
      old.quality = preferensi;
      if (episodeNumber.isNotEmpty) old.episodeNumber = episodeNumber;
      old.error = '';
      old.status = 'queued';
      _paused.remove(episodeSlug);
      _dibatalkan.remove(episodeSlug);
      _sentuh(old);
      _pump();
      return old;
    }
    final safe = episodeSlug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final akunAman = _akun.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final now = DateTime.now().millisecondsSinceEpoch;
    final task = DownloadTask(
      episodeSlug: episodeSlug,
      animeSlug: animeSlug,
      animeTitle: animeTitle,
      episodeTitle: episodeTitle,
      poster: poster,
      sources: const [],
      directory: '${_root?.path ?? ''}/$akunAman/$safe',
      akun: _akun,
      quality: preferensi,
      host: valid.isNotEmpty ? valid.first.host : '',
      status: 'queued',
      createdAt: now,
      updatedAt: now,
      episodeNumber: episodeNumber,
    );
    _fgsDihentikanManual = false;
    tasks.insert(0, task);
    await _save();
    notifyListeners();
    _sinkronFgs(paksa: true);
    _pump();
    return task;
  }

  /// Antrekan satu chapter komik ke antrean yang sama dengan video
  /// (maks [maxParalel], per-akun, notifikasi FGS). Chapter yang sudah
  /// selesai tidak diunduh ulang; yang parsial (dijeda/gagal)
  /// diteruskan dari halaman yang sudah ada di foldernya.
  Future<DownloadTask?> enqueueKomik({
    required String episodeSlug,
    required String animeSlug,
    required String animeTitle,
    required String episodeTitle,
    required String episodeNumber,
    required String poster,
    required String quality,
  }) async {
    if (episodeSlug.isEmpty) return null;
    final old = byEpisode(episodeSlug);
    if (old != null) {
      if (old.done && File(old.filePath).existsSync()) return old;
      if (_active.contains(episodeSlug) || old.status == 'queued') return old;
      old.quality = quality;
      if (episodeNumber.isNotEmpty) old.episodeNumber = episodeNumber;
      old.error = '';
      old.status = 'queued';
      _paused.remove(episodeSlug);
      _dibatalkan.remove(episodeSlug);
      _sentuh(old);
      _sinkronFgs(paksa: true);
      _pump();
      return old;
    }
    final safe = episodeSlug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final akunAman = _akun.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final now = DateTime.now().millisecondsSinceEpoch;
    final task = DownloadTask(
      episodeSlug: episodeSlug,
      animeSlug: animeSlug,
      animeTitle: animeTitle,
      episodeTitle: episodeTitle,
      poster: poster,
      sources: const [],
      directory: '${_root?.path ?? ''}/$akunAman/$safe',
      akun: _akun,
      quality: quality,
      status: 'queued',
      createdAt: now,
      updatedAt: now,
      episodeNumber: episodeNumber,
    );
    _fgsDihentikanManual = false;
    tasks.insert(0, task);
    await _save();
    notifyListeners();
    _sinkronFgs(paksa: true);
    _pump();
    return task;
  }

  /// Chapter terunduh yang siap dibaca offline, atau null. Bila
  /// [hanyaUnduhan], navigasi dan daftar chapter dibatasi ke chapter
  /// yang memang ada di perangkat (port `chapterLokal` Kotlin).
  ChapterLokal? chapterLokal(String slug, {bool hanyaUnduhan = false}) {
    final t = byEpisode(slug);
    if (t == null || !t.done || t.filePath.isEmpty) return null;
    final manifes = bacaManifesChapter(File(t.filePath));
    if (manifes == null) return null;
    final folder = File(t.filePath).parent.path;
    final halaman = [for (final nama in manifes.halaman) '$folder/$nama'];
    // Halaman hilang/rusak: anggap belum terunduh supaya reader
    // mengambil dari jaringan, bukan menampilkan halaman kosong.
    for (final jalur in halaman) {
      final f = File(jalur);
      if (!f.existsSync() || f.lengthSync() == 0) return null;
    }
    var sebelum = manifes.sebelum;
    var sesudah = manifes.sesudah;
    var daftar = manifes.daftar;
    if (hanyaUnduhan) {
      final terunduh =
          tasks
              .where((e) => e.animeSlug == t.animeSlug && e.done && e.komik)
              .toList()
            ..sort(
              (a, b) => Episode(a.episodeSlug, a.episodeTitle, a.episodeNumber)
                  .order
                  .compareTo(
                    Episode(
                      b.episodeSlug,
                      b.episodeTitle,
                      b.episodeNumber,
                    ).order,
                  ),
            );
      daftar = [
        for (final e in terunduh)
          Episode(e.episodeSlug, e.episodeTitle, e.episodeNumber),
      ];
      final i = daftar.indexWhere((e) => e.slug == slug);
      sebelum = i > 0 ? daftar[i - 1].slug : '';
      sesudah = i >= 0 && i + 1 < daftar.length ? daftar[i + 1].slug : '';
    }
    return ChapterLokal(
      slug: slug,
      judul: manifes.judul.isNotEmpty ? manifes.judul : t.episodeTitle,
      seriSlug: t.animeSlug,
      seriJudul: t.animeTitle,
      poster: t.poster,
      halaman: halaman,
      sebelum: sebelum,
      sesudah: sesudah,
      daftar: daftar,
    );
  }

  /// Hapus seluruh unduhan satu judul (berkas + catatan).
  Future<void> hapusJudul(String animeSlug) async {
    for (final t in tasks.where((e) => e.animeSlug == animeSlug).toList()) {
      await delete(t.episodeSlug);
    }
  }

  Future<void> pause(String slug) async {
    final t = byEpisode(slug);
    if (t == null || t.done) return;
    _paused.add(slug);
    if (t.status == 'queued') {
      t.status = 'paused';
      _sentuh(t);
    }
    // Yang sedang jalan berhenti di potongan berikutnya (_Jeda).
  }

  /// Jeda semua (tombol Jeda notifikasi) — `.part` tetap untuk resume.
  Future<void> pauseAll() async {
    _fgsDihentikanManual = true;
    for (final t in [...tasks]) {
      if (t.status == 'downloading' || t.status == 'queued') {
        await pause(t.episodeSlug);
      }
    }
  }

  Future<void> resume(String slug) async {
    final t = byEpisode(slug);
    if (t == null || t.done || _active.contains(slug)) return;
    _paused.remove(slug);
    _dibatalkan.remove(slug);
    t.error = '';
    t.status = 'queued';
    _sentuh(t);
    _sinkronFgs(paksa: true);
    _pump();
  }

  /// Ulangi semua yang gagal — cermin `cobaLagiSemua` Kotlin.
  Future<void> retryAll() async {
    var ada = false;
    for (final t in tasks) {
      if (t.status == 'error') {
        _paused.remove(t.episodeSlug);
        _dibatalkan.remove(t.episodeSlug);
        t.error = '';
        t.status = 'queued';
        t.updatedAt = DateTime.now().millisecondsSinceEpoch;
        ada = true;
      }
    }
    if (!ada) return;
    await _save();
    notifyListeners();
    _sinkronFgs(paksa: true);
    _pump();
  }

  /// Batalkan satu: ditandai gagal `Dibatalkan` (cermin Kotlin),
  /// berkas `.part` tetap sehingga Coba lagi bisa melanjutkan.
  Future<void> cancel(String slug) async {
    final t = byEpisode(slug);
    if (t == null || t.done) return;
    _dibatalkan.add(slug);
    if (!_active.contains(slug)) {
      t.status = 'error';
      t.error = 'Dibatalkan';
      _sentuh(t);
    }
  }

  /// Batalkan semua (tombol Batal notifikasi).
  Future<void> cancelAll() async {
    _fgsDihentikanManual = true;
    for (final t in [...tasks]) {
      if (t.status == 'downloading' || t.status == 'queued') {
        await cancel(t.episodeSlug);
      }
    }
    _sinkronFgs(paksa: true);
  }

  Future<void> delete(String slug) async {
    final t = byEpisode(slug);
    if (t == null) return;
    _dihapus.add(t);
    _paused.add(slug);
    tasks.remove(t);
    _cacheSumber.hapus(slug);
    try {
      final dir = Directory(t.directory);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    await _save();
    notifyListeners();
    _sinkronFgs(paksa: true);
  }

  /* ------------------------------------------------------------ antrean ---- */

  void _pump() {
    while (_active.length < maxParalel) {
      final antre = tasks.where((t) => t.status == 'queued').toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (antre.isEmpty) break;
      final task = antre.first;
      if (_active.contains(task.episodeSlug)) break;
      _active.add(task.episodeSlug);
      unawaited(_run(task));
    }
    _sinkronFgs();
  }

  Future<void> _run(DownloadTask task) async {
    _paused.remove(task.episodeSlug);
    task.status = 'downloading';
    task.error = '';
    _sentuh(task);
    try {
      final dir = Directory(task.directory);
      if (!await dir.exists()) await dir.create(recursive: true);
      if (task.komik) {
        await _runKomik(task, dir);
        return;
      }
      final sumber = await _sumberSegar(task);
      if (sumber.isEmpty) {
        throw const _Batal(
          'Episode ini tidak menyediakan berkas yang bisa diunduh',
        );
      }
      Object? lastError;
      for (final source in sumber) {
        _periksa(task);
        try {
          final hasil = source.isHls
              ? await _downloadHls(task, source, dir)
              : await _downloadFile(task, source, dir);
          _periksa(task);
          task.filePath = hasil.$1.path;
          task.quality = hasil.$2;
          task.host = source.host;
          // Simpan sumber terpilih: cadangan resume bila katalog mati.
          task.sources = [source];
          task.status = 'done';
          if (task.total > 0) task.received = task.total;
          task.sizeBytes = task.ukuranDisk;
          task.error = '';
          _sentuh(task);
          return;
        } on _Jeda {
          rethrow;
        } on _Batal {
          rethrow;
        } catch (e) {
          lastError = e;
        }
      }
      throw lastError ?? const _Batal('Semua sumber unduhan gagal.');
    } on _Jeda {
      if (!_dihapus.contains(task)) {
        task.status = 'paused';
        task.error = '';
        _sentuh(task);
      }
    } on _Batal catch (e) {
      if (!_dihapus.contains(task)) {
        task.status = 'error';
        task.error = e.pesan;
        _sentuh(task);
      }
    } catch (e) {
      if (!_dihapus.contains(task)) {
        task.status = 'error';
        task.error = _pesanRamah(e);
        _sentuh(task);
      }
    } finally {
      _active.remove(task.episodeSlug);
      if (_dihapus.contains(task)) {
        // Dihapus selagi jalan: jangan hidupkan lagi berkasnya.
        try {
          final dir = Directory(task.directory);
          if (await dir.exists()) await dir.delete(recursive: true);
        } catch (_) {}
      }
      await _simpanTugas(task);
      if (task.akun == _akun) notifyListeners();
      _pump();
      _sinkronFgs(paksa: true);
    }
  }

  /// Jalankan satu unduh chapter komik lewat mesin `unduh_komik.dart`.
  /// Jeda/batal/hapus diterjemahkan ke [_Jeda]/[_Batal] yang sama
  /// dengan video supaya status + FGS konsisten.
  Future<void> _runKomik(DownloadTask task, Directory dir) async {
    final ambil = pengambilChapter;
    if (ambil == null) {
      throw const _Batal('Pengambil chapter belum siap. Coba lagi.');
    }
    try {
      final hasil = await unduhChapterKeFolder(
        folder: dir,
        ambilChapter: () => ambil(task.episodeSlug),
        nomorCadangan: task.episodeNumber,
        kualitas: task.quality,
        client: klienGambar,
        jedaUlang: jedaUlangChapter,
        berhenti: () =>
            _paused.contains(task.episodeSlug) ||
            _dibatalkan.contains(task.episodeSlug) ||
            _dihapus.contains(task),
        onProgres: (selesai, total, bytes) {
          task.received = selesai;
          task.total = total;
          task.sizeBytes = bytes;
          _sentuh(task);
        },
      );
      _periksa(task);
      task.filePath = hasil.manifes.path;
      task.received = hasil.jumlahHalaman;
      task.total = hasil.jumlahHalaman;
      task.sizeBytes = hasil.ukuranBytes;
      task.status = 'done';
      task.error = '';
      _sentuh(task);
    } on DijedaUnduh {
      // Berhenti bisa berarti jeda, batal, atau hapus — bedakan di sini.
      _periksa(task); // melempar _Batal bila batal/hapus
      throw const _Jeda();
    } on GalatUnduhChapter catch (e) {
      throw _Batal(e.pesan);
    }
  }

  void _periksa(DownloadTask task) {
    if (_dihapus.contains(task)) throw const _Batal('Dibatalkan');
    if (_dibatalkan.contains(task.episodeSlug)) {
      throw const _Batal('Dibatalkan');
    }
    if (_paused.contains(task.episodeSlug)) throw const _Jeda();
  }

  /// Sumber segar dari endpoint episode (token URL bisa kedaluwarsa),
  /// kualitas dipilih aturan Kotlin; gagal → cache memori, lalu sumber
  /// terakhir yang dipakai.
  Future<List<DownloadSource>> _sumberSegar(DownloadTask task) async {
    try {
      final segar = _penyegar != null
          ? await _penyegar(task)
          : await _sumberDariKatalog(task);
      final kini = _sekarang();
      final valid = [
        for (final s in segar.where((s) => s.url.startsWith('http')))
          if (!(s.diambilPadaMs > 0
                  ? s
                  : s.denganCapWaktu(kini.millisecondsSinceEpoch))
              .kedaluwarsaPada(kini))
            s.diambilPadaMs > 0
                ? s
                : s.denganCapWaktu(kini.millisecondsSinceEpoch),
      ];
      if (valid.isNotEmpty) {
        _cacheSumber.simpan(task.episodeSlug, valid);
        return valid;
      }
    } catch (_) {
      // Jatuh ke cadangan di bawah.
    }
    final cache = _cacheSumber
        .ambil(task.episodeSlug)
        ?.where((s) => !s.kedaluwarsaPada(_sekarang()))
        .toList();
    if (cache != null && cache.isNotEmpty) return cache;
    // Cadangan persisten hanya bila belum kedaluwarsa.
    return task.sources.where((s) => !s.kedaluwarsaPada(_sekarang())).toList();
  }

  Future<List<DownloadSource>> _sumberDariKatalog(DownloadTask task) async {
    final prefs = _prefs;
    if (prefs == null) return const [];
    final catalog = katalogBersama ?? (_catalog ??= CatalogApi(prefs));
    var video = await catalog.episode(task.episodeSlug);
    final serverUtama = (prefs.getInt('server_utama') ?? 1).clamp(1, 3);
    final audio = prefs.getString('audio_pilihan') == 'dub' ? 'dub' : 'sub';
    if (video.availableAudio.contains(audio)) {
      final serverAudio = video.serverUntukAudio(audio);
      if (serverAudio == null || serverAudio.streams.isEmpty) {
        try {
          final segar = await catalog.episode(
            task.episodeSlug,
            server: serverAudio?.nomor ?? (audio == 'dub' ? offsetDub + 1 : 1),
          );
          if (segar.streams.isNotEmpty) video = segar.denganServerDari(video);
        } catch (_) {
          // Sumber audio yang ada tetap dipakai.
        }
      }
    }
    final streams = semuaStreamUnduh(video, serverUtama, audio: audio);
    var urut = urutStreamUnduh(streams, task.quality);
    // Playlist HLS "Auto" dipakai bila kualitas diminta tidak ada
    // sebagai berkas langsung — resolusi dipilih dari isi playlist.
    final target = peringkatKualitas(task.quality);
    final hlsAuto = urut
        .where((s) => s.isHls && peringkatKualitas(s.quality) == 0)
        .firstOrNull;
    if (hlsAuto != null &&
        target > 0 &&
        !urut.any((s) => peringkatKualitas(s.quality) == target)) {
      urut = [hlsAuto, ...urut.where((s) => s != hlsAuto)];
    }
    return [
      for (final st in urut)
        DownloadSource(
          // Master HLS belum terbukti kualitasnya: label Auto, bukan
          // kualitas yang diminta. Label akhir = varian terpilih.
          quality: st.isHls && peringkatKualitas(st.quality) == 0
              ? 'Auto'
              : labelKualitasUnduhan(st.quality),
          host: st.provider.isEmpty ? 'Stream utama' : st.provider,
          url: st.url,
          headers: video.headersFor(st),
          diambilPadaMs: _sekarang().millisecondsSinceEpoch,
        ),
    ];
  }

  Map<String, String> _headers(DownloadSource s) {
    final h = <String, String>{'Accept': '*/*'};
    s.headers.forEach((k, v) {
      if (k.trim().isNotEmpty && v.trim().isNotEmpty) h[k] = v;
    });
    if (!h.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      h['User-Agent'] = AppConfig.streamAgent;
    }
    // Header API menang; header tetap per host hanya mengisi kosong.
    final fixed = headerStream(s.url);
    if (fixed != null) {
      for (final e in fixed.entries) {
        if (!h.keys.any((k) => k.toLowerCase() == e.key.toLowerCase())) {
          h[e.key] = e.value;
        }
      }
    }
    return h;
  }

  /* --------------------------------------------------------- berkas utuh ---- */

  Future<(File, String)> _downloadFile(
    DownloadTask task,
    DownloadSource source,
    Directory dir,
  ) async {
    final file = File('${dir.path}/video.mp4');
    final part = File('${dir.path}/video.part');
    // Sisa unduhan HLS tidak bisa disambung berkas langsung.
    final catatanHls = File('${dir.path}/video.seg');
    if (await catatanHls.exists()) {
      await catatanHls.delete();
      if (await part.exists()) await part.delete();
    }
    final client = _klienFactory();
    try {
      for (var percobaan = 0; percobaan < 2; percobaan++) {
        var mulai = await part.exists() ? await part.length() : 0;
        final req = http.Request('GET', Uri.parse(source.url))
          ..headers.addAll(_headers(source));
        if (mulai > 0) req.headers['Range'] = 'bytes=$mulai-';
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        // Server menolak rentang (berkas berubah) → mulai dari awal.
        if (res.statusCode == 416 && mulai > 0) {
          await res.stream.drain<void>().catchError((_) {});
          if (await part.exists()) await part.delete();
          continue;
        }
        if (res.statusCode != 200 && res.statusCode != 206) {
          await res.stream.drain<void>().catchError((_) {});
          throw Exception(
            'Server video menolak unduhan (HTTP ${res.statusCode})',
          );
        }
        final contentType = res.headers['content-type'];
        final galatCt = galatMagicBytes(const [
          0,
          0,
          0,
          0,
          0x66,
          0x74,
          0x79,
          0x70,
          0,
          0,
          0,
          0,
        ], contentType);
        if (galatCt != null) {
          await res.stream.drain<void>().catchError((_) {});
          if (await part.exists()) await part.delete();
          throw _Batal(galatCt);
        }
        var menyambung = res.statusCode == 206 && mulai > 0;
        if (menyambung) {
          final awal = awalContentRange(res.headers['content-range']);
          if (awal != null && awal != mulai) {
            // Rentang yang dikirim bukan lanjutan kita: ulang bersih.
            await res.stream.drain<void>().catchError((_) {});
            if (await part.exists()) await part.delete();
            continue;
          }
        } else {
          mulai = 0;
        }
        final total = totalResumeUnduhan(
          statusCode: res.statusCode,
          mulai: mulai,
          contentLength: res.contentLength,
          contentRange: res.headers['content-range'],
        );
        task.total = total;
        task.received = mulai;
        _sentuh(task);
        final sink = part.openWrite(
          mode: menyambung ? FileMode.append : FileMode.write,
        );
        var terakhir = DateTime.now();
        try {
          await for (final chunk in res.stream.timeout(
            const Duration(seconds: 60),
          )) {
            _periksa(task);
            sink.add(chunk);
            task.received += chunk.length;
            final now = DateTime.now();
            if (now.difference(terakhir).inMilliseconds > 500) {
              terakhir = now;
              _sentuh(task);
            }
          }
        } finally {
          await sink.flush();
          await sink.close();
        }
        final panjang = await part.length();
        if (total > 0 && panjang < total) {
          throw const _Batal('Unduhan terputus di tengah jalan');
        }
        await _validasi(part, contentType);
        if (await file.exists()) await file.delete();
        final done = await part.rename(file.path);
        task.total = total > 0 ? total : await done.length();
        task.received = task.total;
        return (done, labelKualitasUnduhan(source.quality));
      }
      throw const _Batal('Server video menolak unduhan (HTTP 416)');
    } finally {
      client.close();
    }
  }

  Future<void> _validasi(
    File f,
    String? contentType, {
    bool audio = false,
  }) async {
    if (!await f.exists() || await f.length() <= 0) {
      throw const _Batal('Berkas yang diunduh kosong');
    }
    final head = await f
        .openRead(0, 16)
        .fold<List<int>>([], (a, b) => a..addAll(b));
    final galat = galatMagicBytes(head, contentType, audio: audio);
    if (galat != null) {
      // Berkas bukan video: buang supaya resume tidak menyambung sampah.
      try {
        await f.delete();
      } catch (_) {}
      throw _Batal(galat);
    }
  }

  /* ----------------------------------------------------------------- HLS ---- */

  Future<(File, String)> _downloadHls(
    DownloadTask task,
    DownloadSource source,
    Directory dir,
  ) async {
    final client = _klienFactory();
    try {
      var (alamat, isi) = await _getText(client, Uri.parse(source.url), source);
      // Master HLS = Auto sampai varian playlist terbaca; label sumber
      // (apalagi dari API) tidak dipercaya sebagai kualitas berkas.
      var label = 'Auto';
      AudioHls? audio;
      final induk = bacaIndukHls(isi, alamat);
      if (!induk.kosong) {
        final target = peringkatKualitas(task.quality);
        final pilihan = pilihVarianHls(induk.varian, target > 0 ? target : 720);
        // Label kualitas HLS = varian yang benar-benar dipilih.
        if (pilihan.label.isNotEmpty) label = pilihan.label;
        audio = induk.audioUntuk(pilihan.grupAudio);
        final berikut = await _getText(client, Uri.parse(pilihan.url), source);
        alamat = berikut.$1;
        isi = berikut.$2;
      }
      final mediaVideo = bacaMediaHls(isi, alamat);
      MediaHls? mediaAudio;
      if (audio != null) {
        final (alamatAudio, isiAudio) = await _getText(
          client,
          Uri.parse(audio.url),
          source,
        );
        mediaAudio = bacaMediaHls(isiAudio, alamatAudio);
      }
      final totalBagian =
          mediaVideo.bagian.length + (mediaAudio?.bagian.length ?? 0);
      task.total = totalBagian;
      task.received = 0;
      task.quality = label;
      _sentuh(task);

      var selesaiBagian = 0;
      void progres() {
        task.received = selesaiBagian;
        _sentuh(task);
      }

      final berkasVideo = await _unduhTrekHls(
        client,
        task,
        source,
        dir,
        'video',
        mediaVideo,
        label,
        totalBagian,
        (n) {
          selesaiBagian = n;
          progres();
        },
      );
      selesaiBagian = mediaVideo.bagian.length;
      progres();
      if (mediaAudio == null) {
        // Bersihkan sisa trek audio/index dari percobaan sebelumnya.
        for (final nama in [
          'audio.m4a',
          'audio.part',
          'audio.seg',
          'index.m3u8',
          'video.m3u8',
          'audio.m3u8',
        ]) {
          final f = File('${dir.path}/$nama');
          if (await f.exists()) await f.delete();
        }
        await _validasi(berkasVideo, null);
        final target = File('${dir.path}/video.mp4');
        if (berkasVideo.path != target.path) {
          if (await target.exists()) await target.delete();
          await berkasVideo.rename(target.path);
        }
        return (target, label);
      }
      final berkasAudio = await _unduhTrekHls(
        client,
        task,
        source,
        dir,
        'audio',
        mediaAudio,
        label,
        totalBagian,
        (n) {
          selesaiBagian = mediaVideo.bagian.length + n;
          progres();
        },
      );
      await _validasi(berkasVideo, null);
      await _validasi(berkasAudio, null, audio: true);
      final targetVideo = File('${dir.path}/video.mp4');
      if (berkasVideo.path != targetVideo.path) {
        if (await targetVideo.exists()) await targetVideo.delete();
        await berkasVideo.rename(targetVideo.path);
      }
      final targetAudio = File('${dir.path}/audio.m4a');
      if (berkasAudio.path != targetAudio.path) {
        if (await targetAudio.exists()) await targetAudio.delete();
        await berkasAudio.rename(targetAudio.path);
      }
      // Playlist lokal: pemutar (ExoPlayer) menggabungkan kedua trek.
      String mediaLokal(String nama, double durasi) =>
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:${durasi.ceil() < 1 ? 1 : durasi.ceil()}\n'
          '#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:VOD\n'
          '#EXTINF:${durasi.toStringAsFixed(3)},\n$nama\n#EXT-X-ENDLIST\n';
      await File('${dir.path}/video.m3u8').writeAsString(
        mediaLokal('video.mp4', mediaVideo.durasiTotal),
        flush: true,
      );
      await File('${dir.path}/audio.m3u8').writeAsString(
        mediaLokal('audio.m4a', mediaAudio.durasiTotal),
        flush: true,
      );
      final index = File('${dir.path}/index.m3u8');
      await index.writeAsString(
        '#EXTM3U\n#EXT-X-VERSION:3\n'
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="Audio",DEFAULT=YES,AUTOSELECT=YES,URI="audio.m3u8"\n'
        '#EXT-X-STREAM-INF:BANDWIDTH=1000000,AUDIO="audio"\nvideo.m3u8\n',
        flush: true,
      );
      return (index, label);
    } on GalatHls catch (e) {
      throw _Batal(e.pesan);
    } finally {
      client.close();
    }
  }

  /// Unduh satu trek HLS disambung ke `<nama>.part`; catatan
  /// `<nama>.seg` menyimpan `tanda selesaiBagian byteUtuh` sehingga
  /// resume meneruskan per segmen dan segmen parsial (tertulis
  /// sebagian saat jeda/mati) dipotong kembali ke byte utuh terakhir.
  Future<File> _unduhTrekHls(
    http.Client client,
    DownloadTask task,
    DownloadSource source,
    Directory dir,
    String nama,
    MediaHls media,
    String label,
    int totalBagian,
    void Function(int selesai) onProgres,
  ) async {
    final part = File('${dir.path}/$nama.part');
    final catatan = File('${dir.path}/$nama.seg');
    final tanda = '$label/${media.bagian.length}/$totalBagian';
    var mulai = 0;
    var panjangUtuh = 0;
    try {
      if (await catatan.exists() && await part.exists()) {
        final isi = (await catatan.readAsString()).split(' ');
        if (isi.length == 3 && isi[0] == tanda) {
          final n = int.tryParse(isi[1]) ?? 0;
          final b = int.tryParse(isi[2]) ?? 0;
          if (n >= 0 && n <= media.bagian.length && await part.length() >= b) {
            mulai = n;
            panjangUtuh = b;
          }
        }
      }
    } catch (_) {}
    final raf = await part.open(mode: FileMode.append);
    try {
      await raf.truncate(panjangUtuh);
      await raf.setPosition(panjangUtuh);
      onProgres(mulai);
      for (var i = mulai; i < media.bagian.length; i++) {
        _periksa(task);
        await _unduhBagian(client, task, source, media.bagian[i], raf);
        await raf.flush();
        await catatan.writeAsString(
          '$tanda ${i + 1} ${await raf.position()}',
          flush: true,
        );
        onProgres(i + 1);
      }
    } finally {
      await raf.close();
    }
    if (await catatan.exists()) await catatan.delete();
    return part;
  }

  Future<void> _unduhBagian(
    http.Client client,
    DownloadTask task,
    DownloadSource source,
    BagianHls bagian,
    RandomAccessFile raf,
  ) async {
    final req = http.Request('GET', Uri.parse(bagian.url))
      ..headers.addAll(_headers(source));
    final rentang = bagian.rentang;
    if (rentang != null) {
      req.headers['Range'] = 'bytes=${rentang.offset}-${rentang.akhir}';
    }
    final res = await client.send(req).timeout(const Duration(seconds: 40));
    if (res.statusCode != 200 && res.statusCode != 206) {
      await res.stream.drain<void>().catchError((_) {});
      throw Exception('Server video menolak unduhan (HTTP ${res.statusCode})');
    }
    // Server mengabaikan Range (200): lewati offset, ambil sepanjang
    // rentang saja. 206: isi sudah tepat rentangnya.
    var lewati = (rentang != null && res.statusCode == 200)
        ? rentang.offset
        : 0;
    var sisa = rentang?.panjang ?? -1;
    await for (final chunk in res.stream.timeout(const Duration(seconds: 60))) {
      _periksa(task);
      var data = chunk;
      if (lewati > 0) {
        if (data.length <= lewati) {
          lewati -= data.length;
          continue;
        }
        data = data.sublist(lewati);
        lewati = 0;
      }
      if (sisa >= 0) {
        if (sisa == 0) break;
        if (data.length > sisa) data = data.sublist(0, sisa);
        sisa -= data.length;
      }
      await raf.writeFrom(data);
      if (sisa == 0) break;
    }
    if (rentang != null && sisa > 0) {
      throw const _Batal('Unduhan terputus di tengah jalan');
    }
  }

  Future<(Uri, String)> _getText(
    http.Client client,
    Uri uri,
    DownloadSource source,
  ) async {
    final res = await client
        .get(uri, headers: _headers(source))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception('Server video menolak unduhan (HTTP ${res.statusCode})');
    }
    final ct = (res.headers['content-type'] ?? '').toLowerCase();
    if (ct.contains('text/html') || ct.contains('application/json')) {
      throw const _Batal('Server mengirim halaman web, bukan berkas video');
    }
    // URL akhir sesudah redirect jadi dasar resolusi segmen.
    return (res.request?.url ?? uri, res.body);
  }

  String _pesanRamah(Object err) {
    final pesan = '$err'.replaceFirst('Exception: ', '');
    if (pesan.contains('HTTP 403') || pesan.contains('HTTP 401')) {
      return 'Server video menolak permintaan (HTTP 403)';
    }
    if (pesan.contains('HTTP 404')) {
      return 'Berkas tidak ditemukan di server (HTTP 404)';
    }
    if (pesan.contains('SocketException') ||
        pesan.contains('TimeoutException') ||
        pesan.contains('Connection closed') ||
        pesan.contains('Failed host lookup')) {
      return 'Koneksi terputus saat mengunduh';
    }
    return pesan.isEmpty ? 'Unduhan gagal' : pesan;
  }

  /* ------------------------------------------- foreground service ---- */

  /// Sinkronkan notifikasi FGS dengan keadaan antrean (satu notifikasi
  /// ringkasan, cermin DownloadService Kotlin). Di platform tanpa
  /// channel (test/desktop) diam saja.
  void _sinkronFgs({bool paksa = false}) {
    if (!_pakaiFgs) return;
    final now = DateTime.now();
    if (!paksa && now.difference(_fgsTerakhir).inMilliseconds < 500) return;
    _fgsTerakhir = now;
    final aktif = tasks.where((t) => t.status == 'downloading').length;
    final menunggu = tasks.where((t) => t.status == 'queued').length;
    if (aktif + menunggu > 0) {
      if (!_fgsJalan) {
        _fgsJalan = true;
        _selesaiAwalFgs = tasks.where((t) => t.done).length;
      }
      final jalan = tasks.where(
        (t) => t.status == 'downloading' || t.status == 'queued',
      );
      final progresJalan = jalan.fold<double>(0, (a, t) => a + t.progress);
      final selesai = tasks.where((t) => t.done).length;
      final keseluruhan = selesai + aktif + menunggu == 0
          ? 0.0
          : ((selesai + progresJalan) / (selesai + aktif + menunggu)).clamp(
              0.0,
              1.0,
            );
      final pertama = tasks.where((t) => t.status == 'downloading').firstOrNull;
      unawaited(
        _panggilFgs('perbarui', {
          'judul': aktif > 0
              ? 'Mengunduh ${aktif + menunggu} episode…'
              : 'Menunggu $menunggu episode…',
          'teks': pertama == null
              ? 'Menyiapkan berkas…'
              : pertama.komik && pertama.total > 0
              ? '${pertama.episodeTitle} · halaman ${pertama.received}/${pertama.total}'
              : '${pertama.episodeTitle} · ${(pertama.progress * 100).toInt()}%',
          'progres': keseluruhan > 0 ? (keseluruhan * 100).round() : -1,
        }),
      );
      return;
    }
    if (!_fgsJalan) return;
    _fgsJalan = false;
    if (_fgsDihentikanManual) {
      _fgsDihentikanManual = false;
      unawaited(_panggilFgs('berhenti', const {}));
      return;
    }
    final baru = tasks.where((t) => t.done).length - _selesaiAwalFgs;
    final gagal = tasks.where((t) => t.status == 'error').length;
    if (baru > 0 && gagal == 0) {
      unawaited(
        _panggilFgs('selesai', {
          'judul': baru == 1
              ? 'Episode selesai diunduh'
              : '$baru episode selesai diunduh',
          'teks': 'Siap ditonton tanpa internet · buka halaman Unduhan',
          'gagal': false,
        }),
      );
    } else if (gagal > 0) {
      unawaited(
        _panggilFgs('selesai', {
          'judul': 'Unduhan gagal',
          'teks': '$gagal episode gagal — buka Unduhan untuk mencoba lagi',
          'gagal': true,
        }),
      );
    } else {
      unawaited(_panggilFgs('berhenti', const {}));
    }
  }

  Future<void> _panggilFgs(String metode, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(metode, args);
    } catch (_) {
      // Bukan Android / channel belum terpasang: unduhan tetap jalan.
    }
  }
}
