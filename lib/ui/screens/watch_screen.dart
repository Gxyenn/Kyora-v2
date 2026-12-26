import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../core/title_pref.dart';
import '../../data/download_service.dart';
import '../../data/models.dart';
import '../../data/subtitle_parser.dart';
import '../../state/app_state.dart';
import '../../state/mini_player.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/broadcast_offline.dart';
import '../widgets/unduh_sheet.dart';
import '../kyora_icons.dart';
import 'comments_sheet.dart';

class WatchScreen extends StatefulWidget {
  const WatchScreen({
    super.key,
    required this.detail,
    required this.initialEpisode,
    this.komentarAwal,
  });
  final AnimeDetail detail;
  final Episode initialEpisode;
  final String? komentarAwal;
  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> with WidgetsBindingObserver {
  late Episode _episode;
  late AppState _app;
  VideoPlayerController? _player;
  EpisodeVideo? _video;
  VideoStream? _stream;
  Timer? _saveTimer, _hideTimer, _hudTimer, _seekHudTimer;
  String? _error;
  bool _loading = true,
      _fullscreen = false,
      _controls = true,
      _fill = false,
      _locked = false;
  bool _switching = false, _autoTriggered = false, _disposed = false;
  bool _recovering = false, _recoverTried = false;
  double _speed = 1;
  int _generation = 0;
  DateTime _lastPaint = DateTime.fromMillisecondsSinceEpoch(0);
  int? _lastSecond;

  // Subtitle eksternal (VTT/SRT).
  List<SubtitleTrack> _tracks = const [];
  SubtitleTrack? _subtitle;
  bool _subtitleOff = false;
  List<SubtitleCue> _cues = const [];
  String _cueText = '';
  int _subtitleGen = 0;
  final Map<String, List<SubtitleCue>> _subCache = {};

  // Lewati intro/outro (data dari backend, kosong = tidak ada tombol).
  SkipTimes _skip = const SkipTimes();
  double _skipDoneUntil = -1;

  // Gestur kecerahan / volume.
  double _brightness = 0.5, _volume = 1;
  bool _brightnessChanged = false;
  bool _dragLeft = false;
  double _dragBaseBrightness = 0.5, _dragBaseVolume = 1, _dragAccumY = 0;
  String? _hudLabel;
  double _hudValue = 0;
  IconData? _hudIcon;
  String? _seekHud;
  bool _seekHudForward = true;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _episode = widget.initialEpisode;
    _speed = _app.playbackSpeed;
    WidgetsBinding.instance.addObserver(this);
    final session = MiniPlayerSession.instance;
    final reused = session.takeFor(widget.initialEpisode.slug);
    if (reused != null) {
      _player = reused.controller;
      _video = reused.video;
      _stream = reused.stream;
      _speed = reused.speed;
      _loading = false;
      _tracks = _video?.subtitlesFor(_stream) ?? const [];
      _prepareSubtitleSelection();
      _selectSubtitleForCurrent();
      _player!.addListener(_tick);
      _scheduleHide();
      unawaited(_loadSkip());
    } else {
      if (session.controller != null) unawaited(session.clear());
      _loadEpisode();
    }
    _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) => _persist());
    SystemControls.getBrightness().then((value) {
      if (mounted) _brightness = value;
    });
    SystemControls.getVolume().then((value) {
      if (mounted) _volume = value;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _player?.pause();
      _persist();
    }
  }

  Future<void> _persist() async {
    final player = _player;
    if (player == null ||
        !player.value.isInitialized ||
        player.value.duration.inMilliseconds <= 0) {
      return;
    }
    final entry = WatchEntry(
      animeSlug: widget.detail.anime.slug,
      animeTitle: widget.detail.anime.title,
      poster: widget.detail.anime.poster,
      episodeSlug: _episode.slug,
      episodeTitle: 'Episode ${_episode.label}',
      positionMs: player.value.position.inMilliseconds,
      durationMs: player.value.duration.inMilliseconds,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _app.saveProgress(entry);
  }

  Future<void> _loadEpisode({
    Duration? resumeOverride,
    bool silent = false,
  }) async {
    final generation = ++_generation;
    final old = _player;
    if (old != null) {
      unawaited(_persist());
      old.removeListener(_tick);
      _player = null;
      await old.dispose();
    }
    if (!mounted) return;
    setState(() {
      if (!silent) {
        _loading = true;
        _error = null;
        _video = null;
        _stream = null;
      }
      _controls = true;
      _autoTriggered = false;
      _recovering = false;
      _recoverTried = false;
      _tracks = const [];
      _subtitle = null;
      _subtitleOff = false;
      _cues = const [];
      _cueText = '';
      _skip = const SkipTimes();
      _skipDoneUntil = -1;
    });
    try {
      final offline = DownloadManager.instance.byEpisode(_episode.slug);
      if (offline != null &&
          offline.done &&
          offline.filePath.isNotEmpty &&
          await File(offline.filePath).exists()) {
        final previous = _app.entryFor(_episode.slug);
        final resume =
            resumeOverride ??
            (previous != null && !previous.completed
                ? Duration(milliseconds: previous.positionMs)
                : Duration.zero);
        final ok = await _initializeLocalFile(
          offline.filePath,
          resume,
          generation,
        );
        if (ok) return;
      }
      final data = await _app.catalog.episode(_episode.slug);
      if (!mounted || generation != _generation) return;
      if (data.streams.isEmpty) {
        throw const AppFailure(
          'Stream belum tersedia untuk episode ini. Coba lagi nanti.',
        );
      }
      final picked = pilihEpisodeServer(data, _app.quality, _app.serverUtama);
      _video = picked.$1;
      final selected = picked.$2 ?? _video!.streams.first;
      _tracks = _video!.subtitlesFor(selected);
      _prepareSubtitleSelection();
      final previous = _app.entryFor(_episode.slug);
      final resume =
          resumeOverride ??
          (previous != null && !previous.completed
              ? Duration(milliseconds: previous.positionMs)
              : Duration.zero);
      final ordered = <VideoStream>[
        selected,
        ..._video!.streams.where((s) => !identical(s, selected)),
      ];
      var started = false;
      for (final stream in ordered) {
        if (await _initializeStream(stream, resume, generation, play: true)) {
          _tracks = _video!.subtitlesFor(stream);
          _selectSubtitleForCurrent();
          started = true;
          break;
        }
        if (!mounted || generation != _generation) return;
      }
      if (!started) {
        throw const AppFailure(
          'Video belum bisa diputar. Ambil ulang tautan video dan coba lagi.',
        );
      }
      unawaited(_loadSkip());
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
          _recovering = false;
        });
      }
    }
  }

  Future<bool> _initializeStream(
    VideoStream stream,
    Duration position,
    int generation, {
    required bool play,
  }) async {
    final video = _video;
    if (video == null) return false;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(stream.url),
      formatHint: stream.needsHlsHint ? VideoFormat.hls : null,
      httpHeaders: video.headersFor(stream),
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: false,
      ),
    );
    try {
      await controller.initialize().timeout(const Duration(seconds: 35));
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return false;
      }
      final duration = controller.value.duration;
      var target = position;
      if (duration > Duration.zero && target >= duration) {
        target = Duration.zero;
      }
      if (target > Duration.zero) {
        await controller.seekTo(target);
      }
      await controller.setPlaybackSpeed(_speed);
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return false;
      }
      _player = controller;
      _stream = stream;
      controller.addListener(_tick);
      if (play) await controller.play();
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
          _recovering = false;
          _recoverTried = false;
        });
      }
      _scheduleHide();
      return true;
    } catch (_) {
      controller.removeListener(_tick);
      if (identical(_player, controller)) _player = null;
      await controller.dispose();
      return false;
    }
  }

  Future<bool> _initializeLocalFile(
    String path,
    Duration position,
    int generation,
  ) async {
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return false;
      }
      final duration = controller.value.duration;
      var target = position;
      if (duration > Duration.zero && target >= duration) {
        target = Duration.zero;
      }
      if (target > Duration.zero) await controller.seekTo(target);
      await controller.setPlaybackSpeed(_speed);
      _player = controller;
      _stream = null;
      controller.addListener(_tick);
      await controller.play();
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
          _recovering = false;
          _recoverTried = false;
        });
      }
      _scheduleHide();
      return true;
    } catch (_) {
      await controller.dispose();
      return false;
    }
  }

  Future<void> _recoverPlayback() async {
    if (_recovering) return;
    _recovering = true;
    final pos = _player?.value.position ?? Duration.zero;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    await _loadEpisode(resumeOverride: pos, silent: true);
    if (mounted) setState(() => _recovering = false);
  }

  void _prepareSubtitleSelection() {
    if (_tracks.isEmpty) {
      _subtitle = null;
      _cues = const [];
      _cueText = '';
      return;
    }
    if (_subtitleOff) {
      _subtitle = null;
      _cues = const [];
      _cueText = '';
      return;
    }
    final prev = _subtitle?.url;
    _subtitle =
        _tracks.where((t) => t.url == prev).firstOrNull ??
        _tracks.where((t) => t.lang == 'id').firstOrNull ??
        _tracks.where((t) => t.isDefault).firstOrNull ??
        _tracks.first;
    _cues = const [];
    _cueText = '';
  }

  void _selectSubtitleForCurrent() {
    _prepareSubtitleSelection();
    _subtitleGen++;
    final track = _subtitle;
    if (track == null) {
      _cues = const [];
      _cueText = '';
      return;
    }
    final cached = _subCache[track.url];
    if (cached != null) {
      _cues = cached;
      return;
    }
    _cues = const [];
    unawaited(_fetchSubtitle(track, _subtitleGen));
  }

  Future<void> _fetchSubtitle(SubtitleTrack track, int generation) async {
    try {
      final video = _video;
      final headers =
          video?.headersForSubtitle(track) ?? const <String, String>{};
      final res = await http
          .get(Uri.parse(track.url), headers: headers)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final cues = parseSubtitle(res.body);
      _subCache[track.url] = cues;
      if (mounted && generation == _subtitleGen) {
        setState(() {
          _cues = cues;
          _cueText = cueAt(cues, _player?.value.position ?? Duration.zero);
        });
      }
    } catch (_) {
      // Subtitle gagal dimuat: video tetap berjalan tanpa overlay.
    }
  }

  Future<void> _loadSkip() async {
    final video = _video;
    if (video == null) return;
    final anime = video.animeSlug.isNotEmpty
        ? video.animeSlug
        : widget.detail.anime.slug;
    if (anime.isEmpty) return;
    try {
      final dur = _player?.value.duration.inSeconds ?? 0;
      final result = await _app.cloud.skipTimes(
        anime: anime,
        episode: _episode.label,
        title: judul(widget.detail.anime),
        durationSeconds: dur,
      );
      if (mounted && result.ada && _episode.slug.isNotEmpty) {
        setState(() => _skip = result);
      }
    } catch (_) {
      // Data skip opsional; tidak menghalangi pemutaran.
    }
  }

  Future<void> _switchToStream(
    VideoStream stream, {
    EpisodeVideo? video,
    bool saveQuality = false,
    int? saveServer,
  }) async {
    if (_loading || stream.url == _stream?.url) return;
    final old = _player;
    final position = old?.value.position ?? Duration.zero;
    final playing = old?.value.isPlaying ?? true;
    unawaited(_persist());
    final generation = ++_generation;
    old?.removeListener(_tick);
    _player = null;
    await old?.dispose();
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      if (video != null) _video = video;
    });
    if (saveQuality) unawaited(_app.setQuality(stream.quality));
    if (saveServer != null) unawaited(_app.setServerUtama(saveServer));
    final ok = await _initializeStream(
      stream,
      position,
      generation,
      play: playing,
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _loading = false;
        _error = 'Kualitas ini belum bisa diputar. Coba muat ulang video.';
      });
      return;
    }
    _tracks = _video!.subtitlesFor(stream);
    _selectSubtitleForCurrent();
    setState(() {});
  }

  Future<void> _quality(VideoStream stream) async {
    if (_loading || stream.url == _stream?.url) return;
    await _switchToStream(stream, saveQuality: true);
  }

  Future<void> _switchServer(int nomor) async {
    final video = _video;
    if (video == null || _loading) return;
    final server = video.servers.where((sv) => sv.nomor == nomor).firstOrNull;
    if (server == null || !server.available || server.streams.isEmpty) return;
    final next = video.withServer(nomor);
    final stream =
        pilihStreamUntukKualitas(next.streams, _app.quality) ??
        next.streams.first;
    await _switchToStream(
      stream,
      video: next,
      saveQuality: true,
      saveServer: nomor,
    );
  }

  void _tick() {
    if (!mounted || _disposed) return;
    final value = _player?.value;
    if (value == null) return;
    if (value.hasError) {
      if (!_recovering && !_recoverTried) {
        _recoverTried = true;
        unawaited(_recoverPlayback());
      } else if (!_recovering && _error == null) {
        setState(() {
          _error =
              'Koneksi video terputus. Muat ulang untuk mendapatkan tautan baru.';
          _loading = false;
        });
      }
      return;
    }
    if (value.isPlaying) {
      final sec = value.position.inSeconds;
      final last = _lastSecond;
      if (last == null || sec < last || sec - last > 3) {
        _lastSecond = sec;
      } else if (sec > last) {
        _app.recordWatchSeconds(sec - last);
        _lastSecond = sec;
      }
    } else {
      _lastSecond = null;
    }
    if (_cues.isNotEmpty) {
      final cue = cueAt(_cues, value.position);
      if (cue != _cueText) setState(() => _cueText = cue);
    }
    if (value.isCompleted && !_autoTriggered) {
      _autoTriggered = true;
      unawaited(_persist());
      final next = _adjacent(1);
      if (_app.autoplay && next != null) unawaited(_switchEpisode(next));
    }
    if (DateTime.now().difference(_lastPaint).inMilliseconds > 400) {
      _lastPaint = DateTime.now();
      setState(() {});
    }
  }

  Episode? _adjacent(int delta) {
    final episodes = widget.detail.episodes;
    final index = episodes.indexWhere((e) => e.slug == _episode.slug) + delta;
    return index < 0 || index >= episodes.length ? null : episodes[index];
  }

  Future<void> _switchEpisode(Episode episode) async {
    if (_switching || _loading || episode.slug == _episode.slug) return;
    _switching = true;
    unawaited(_persist());
    _player?.removeListener(_tick);
    final old = _player;
    _player = null;
    await old?.dispose();
    if (!mounted) return;
    setState(() => _episode = episode);
    await _loadEpisode();
    _switching = false;
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!mounted || MediaQuery.accessibleNavigationOf(context)) return;
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _player?.value.isPlaying == true) {
        setState(() => _controls = false);
      }
    });
  }

  void _togglePlay() {
    final player = _player;
    if (player == null) return;
    player.value.isPlaying ? player.pause() : player.play();
    setState(() => _controls = true);
    _scheduleHide();
  }

  void _maybeSampleSeek(double from, double to) {
    final video = _video;
    if (video == null) return;
    if (from <= 240 && to > from + 20 && to <= 300) {
      final anime = video.animeSlug.isNotEmpty
          ? video.animeSlug
          : widget.detail.anime.slug;
      unawaited(
        _app.cloud
            .skipSample(
              anime: anime,
              episode: _episode.label,
              from: from,
              to: to,
            )
            .catchError((_) {}),
      );
    }
  }

  Future<void> _seekTo(Duration target, {bool sample = true}) async {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final duration = player.value.duration;
    final clamped = Duration(
      milliseconds: target.inMilliseconds.clamp(0, duration.inMilliseconds),
    );
    final before = player.value.position;
    await player.seekTo(clamped);
    if (sample) {
      _maybeSampleSeek(
        before.inSeconds.toDouble(),
        clamped.inSeconds.toDouble(),
      );
    }
    if (mounted) {
      setState(() => _controls = true);
      _scheduleHide();
    }
  }

  void _seekBy(int seconds, {bool forward = true}) {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final target = player.value.position + Duration(seconds: seconds);
    unawaited(_seekTo(target));
    if (mounted) {
      setState(() {
        _seekHudForward = forward;
        _seekHud = forward
            ? '+${seconds.abs()} detik'
            : '−${seconds.abs()} detik';
      });
      _seekHudTimer?.cancel();
      _seekHudTimer = Timer(const Duration(milliseconds: 750), () {
        if (mounted) setState(() => _seekHud = null);
      });
    }
  }

  void _showGestureHud(String label, double value, IconData icon) {
    if (mounted) {
      setState(() {
        _hudLabel = label;
        _hudValue = value.clamp(0, 1);
        _hudIcon = icon;
      });
    }
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hudLabel = null);
    });
  }

  void _startDrag(DragStartDetails details, double width, double height) {
    _dragLeft = details.localPosition.dx < width / 2;
    _dragBaseBrightness = _brightness;
    _dragBaseVolume = _volume;
    _dragAccumY = 0;
  }

  void _updateDrag(DragUpdateDetails details, double height) {
    if (height <= 0) return;
    final dx = details.delta.dx.abs();
    final dy = details.delta.dy.abs();
    if (dy < dx) return;
    _dragAccumY += details.delta.dy;
    final delta = -_dragAccumY / height * 0.55;
    if (_dragLeft) {
      final value = (_dragBaseBrightness + delta).clamp(0.02, 1.0);
      _brightness = value;
      _brightnessChanged = true;
      unawaited(SystemControls.setBrightness(value));
      _showGestureHud('Kecerahan', value, KyoraIcons.brightness6);
    } else {
      final value = (_dragBaseVolume + delta).clamp(0.0, 1.0);
      _volume = value;
      unawaited(SystemControls.setVolume(value));
      _showGestureHud(
        'Volume',
        value,
        value <= 0.01 ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
      );
    }
  }

  Future<void> _setFullscreen(bool value) async {
    if (!mounted) return;
    setState(() {
      _fullscreen = value;
      _controls = true;
    });
    await SystemChrome.setEnabledSystemUIMode(
      value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
    await SystemChrome.setPreferredOrientations(
      value
          ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
          : [DeviceOrientation.portraitUp],
    );
    _scheduleHide();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _subtitleGen++;
    unawaited(_persist());
    unawaited(_app.finishWatchSession());
    _saveTimer?.cancel();
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _seekHudTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final player = _player;
    _player = null;
    if (player != null) {
      player.removeListener(_tick);
      final keepMini =
          player.value.isInitialized &&
          !player.value.hasError &&
          _error == null &&
          _app.user != null;
      if (keepMini) {
        MiniPlayerSession.instance.adopt(
          controller: player,
          video: _video,
          stream: _stream,
          detail: widget.detail,
          episode: _episode,
          speed: _speed,
          app: _app,
        );
      } else {
        unawaited(player.dispose());
      }
    }
    if (_brightnessChanged) unawaited(SystemControls.resetBrightness());
    unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  String _time(Duration d) {
    String pad(int v) => v.toString().padLeft(2, '0');
    return d.inHours > 0
        ? '${d.inHours}:${pad(d.inMinutes % 60)}:${pad(d.inSeconds % 60)}'
        : '${d.inMinutes}:${pad(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    // Episode yang berkasnya sudah terunduh adalah halaman luring:
    // popup offline tidak boleh menutupinya (cermin Kotlin).
    final unduhan = DownloadManager.instance.byEpisode(_episode.slug);
    final luring =
        unduhan != null && unduhan.done && unduhan.filePath.isNotEmpty;
    final isi = PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _setFullscreen(false);
      },
      child: KyoraBackdrop(
        child: Scaffold(
          backgroundColor: _fullscreen ? Colors.black : Colors.transparent,
          body: _fullscreen
              ? SizedBox.expand(child: _playerArea())
              : SafeArea(
                  child: Column(
                    children: [
                      AspectRatio(aspectRatio: 16 / 9, child: _playerArea()),
                      Expanded(child: _halaman(context)),
                    ],
                  ),
                ),
        ),
      ),
    );
    return luring ? PenandaHalamanLuring(child: isi) : isi;
  }

  Widget _halaman(BuildContext context) {
    final anime = widget.detail.anime;
    final app = context.watch<AppState>();
    final sinopsis = widget.detail.synopsis
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .trim();
    final rilis = textOf(widget.detail.metadata['aired']);
    final episodes = widget.detail.episodes;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              '▶  EPISODE ${_episode.label}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: .6,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          judul(anime),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: K.text,
            fontSize: 21,
            fontWeight: FontWeight.w800,
            height: 27 / 21,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: K.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (anime.poster.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Poster(
                    anime.poster,
                    width: 116,
                    height: 176,
                    label: judul(anime),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sinopsis.isEmpty
                          ? 'Belum ada deskripsi untuk judul ini.'
                          : sinopsis,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: K.muted,
                        fontSize: 12.5,
                        height: 18 / 12.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        if (anime.status.isNotEmpty) _tag(anime.status),
                        if (anime.score.isNotEmpty) _tag('Skor ${anime.score}'),
                        if (rilis.isNotEmpty) _tag(rilis),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: K.accent.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(KyoraIcons.playlistPlay, color: K.accent, size: 18),
            ),
            const SizedBox(width: 10),
            Text(
              'Daftar Episode (${episodes.length})',
              style: const TextStyle(
                color: K.text,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _StripEpisode(
          episodes: episodes,
          aktif: _episode.slug,
          entryFor: app.entryFor,
          onPilih: _loading ? null : _switchEpisode,
        ),
        const SizedBox(height: 28),
        CommentsSheet(
          key: ValueKey(_episode.slug),
          episodeSlug: _episode.slug,
          animeSlug: widget.detail.anime.slug,
          inline: true,
          sorotAwal: widget.komentarAwal,
        ),
      ],
    );
  }

  Widget _tag(String teks) => Container(
    constraints: const BoxConstraints(maxWidth: 190),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: K.tagIsi,
      borderRadius: BorderRadius.circular(50),
    ),
    child: Text(
      teks,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: K.tagTeks,
        fontSize: 10.5,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  Widget _skipButton(Duration position) {
    final seconds = position.inMilliseconds / 1000;
    final inOp =
        _skip.op != null &&
        seconds >= _skip.op!.mulai &&
        seconds < _skip.op!.selesai;
    final inEd =
        !inOp &&
        _skip.ed != null &&
        seconds >= _skip.ed!.mulai &&
        seconds < _skip.ed!.selesai;
    final range = inOp ? _skip.op : (inEd ? _skip.ed : null);
    if (range == null || seconds <= _skipDoneUntil) {
      return const SizedBox.shrink();
    }
    final label = inOp ? 'Lewati Intro' : 'Lewati Outro';
    final progress = ((seconds - range.mulai) / (range.selesai - range.mulai))
        .clamp(0.0, 1.0);
    return Positioned(
      right: 14,
      bottom: _controls ? 58 : 18,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _skipDoneUntil = range.selesai;
          unawaited(
            _seekTo(
              Duration(milliseconds: (range.selesai * 1000).round()),
              sample: false,
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .68),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(KyoraIcons.skipNext, color: Colors.white, size: 17),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 76,
                    height: 2,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(50),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        backgroundColor: Colors.white24,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playerArea() {
    final player = _player;
    final value = player?.value;
    final duration = value?.duration ?? Duration.zero;
    final position = value?.position ?? Duration.zero;
    return Material(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (player != null && value!.isInitialized)
                Center(
                  child: _fill
                      ? SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.fill,
                            child: SizedBox(
                              width: value.size.width,
                              height: value.size.height,
                              child: VideoPlayer(player),
                            ),
                          ),
                        )
                      : AspectRatio(
                          aspectRatio: value.aspectRatio,
                          child: VideoPlayer(player),
                        ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_seekHud != null) return;
                  setState(() => _controls = !_controls);
                  if (_controls) _scheduleHide();
                },
                onDoubleTapDown: (details) {
                  if (_locked || !_app.gestures) return;
                  final left = details.localPosition.dx < width / 2;
                  _seekBy(left ? -10 : 10, forward: !left);
                },
                onDoubleTap: () {},
                onPanStart: (details) {
                  if (_locked || _loading || _error != null) return;
                  _startDrag(details, width, height);
                },
                onPanUpdate: (details) {
                  if (_locked || _loading || _error != null) return;
                  _updateDrag(details, height);
                },
                onPanEnd: (_) {
                  if (_hudLabel != null) {
                    _hudTimer?.cancel();
                    _hudTimer = Timer(const Duration(milliseconds: 500), () {
                      if (mounted) setState(() => _hudLabel = null);
                    });
                  }
                },
              ),
              if (_loading)
                Center(child: CircularProgressIndicator(color: K.accent)),
              if (_error != null)
                Center(
                  child: SingleChildScrollView(
                    child: StatusPanel(
                      title: _error!,
                      onRetry: _loadEpisode,
                      action: 'Muat ulang video',
                    ),
                  ),
                ),
              if (_locked && _controls)
                Positioned(
                  left: 16,
                  bottom: 18,
                  child: _Pil(
                    label: 'Buka kunci layar',
                    icon: KyoraIcons.lockOpen,
                    teks: 'Buka kunci',
                    onTap: () {
                      setState(() {
                        _locked = false;
                        _controls = true;
                      });
                      _scheduleHide();
                    },
                  ),
                ),
              if (_error == null)
                AnimatedOpacity(
                  opacity: (_controls && !_locked) ? 1 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : K.motion,
                  child: IgnorePointer(
                    ignoring: !_controls || _locked,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xB3000000),
                                    Colors.transparent,
                                    Color(0xC9000000),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: _fullscreen ? 12 : 8,
                          left: 12,
                          right: 12,
                          child: Row(
                            children: [
                              _Pil(
                                label: 'Kembali',
                                icon: KyoraIcons.arrowBack,
                                teks:
                                    'Ep ${_episode.label} · ${judul(widget.detail.anime)}',
                                maksLebar: 136,
                                onTap: () {
                                  if (_fullscreen) {
                                    _setFullscreen(false);
                                  } else {
                                    Navigator.pop(context);
                                  }
                                },
                              ),
                              const Spacer(),
                              if (_fullscreen) ...[
                                _Pil(
                                  label: _fill
                                      ? 'Tampilkan utuh'
                                      : 'Penuhi layar',
                                  icon: KyoraIcons.aspectRatio,
                                  teks: _fill ? 'FILL' : 'FIT',
                                  onTap: () => setState(() => _fill = !_fill),
                                ),
                                const SizedBox(width: 6),
                                _Bulat(
                                  label: 'Mode gambar-dalam-gambar',
                                  icon: KyoraIcons.pictureInPictureAlt,
                                  ukuran: 32,
                                  ikon: 18,
                                  onTap: () =>
                                      unawaited(SystemControls.enterPip()),
                                ),
                                const SizedBox(width: 6),
                              ],
                              _Pil(
                                label: 'Kecepatan',
                                icon: KyoraIcons.speed,
                                teks: '$_speed×',
                                aktif: _speed != 1,
                                onTap: _loading ? null : _settings,
                              ),
                              const SizedBox(width: 6),
                              _Bulat(
                                label: 'Pengaturan pemutar',
                                icon: KyoraIcons.settings,
                                ukuran: 32,
                                onTap: _loading ? null : _settings,
                              ),
                            ],
                          ),
                        ),
                        if (!_loading)
                          Positioned.fill(
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _Bulat(
                                    label: 'Episode sebelumnya',
                                    icon: KyoraIcons.skipPrevious,
                                    ukuran: 48,
                                    ikon: 28,
                                    onTap: _adjacent(-1) == null
                                        ? null
                                        : () => _switchEpisode(_adjacent(-1)!),
                                  ),
                                  const SizedBox(width: 30),
                                  _Bulat(
                                    label: value?.isPlaying == true
                                        ? 'Jeda'
                                        : 'Putar',
                                    icon: value?.isPlaying == true
                                        ? KyoraIcons.pause
                                        : KyoraIcons.playArrow,
                                    ukuran: 64,
                                    ikon: 27,
                                    onTap: _togglePlay,
                                  ),
                                  const SizedBox(width: 30),
                                  _Bulat(
                                    label: 'Episode berikutnya',
                                    icon: KyoraIcons.skipNext,
                                    ukuran: 48,
                                    ikon: 28,
                                    onTap: _adjacent(1) == null
                                        ? null
                                        : () => _switchEpisode(_adjacent(1)!),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Positioned(
                          bottom: 8,
                          left: 12,
                          right: 12,
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.only(left: 13, right: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .42),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  _time(position),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.white,
                                  ),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 4,
                                      activeTrackColor: K.accent,
                                      inactiveTrackColor: Colors.white24,
                                      thumbColor: Colors.white,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 5,
                                      ),
                                    ),
                                    child: Slider(
                                      value: duration.inMilliseconds > 0
                                          ? (position.inMilliseconds /
                                                    duration.inMilliseconds)
                                                .clamp(0, 1)
                                          : 0,
                                      semanticFormatterCallback: (v) => _time(
                                        Duration(
                                          milliseconds:
                                              (v * duration.inMilliseconds)
                                                  .round(),
                                        ),
                                      ),
                                      onChanged: duration.inMilliseconds > 0
                                          ? (v) {
                                              player?.seekTo(
                                                Duration(
                                                  milliseconds:
                                                      (duration.inMilliseconds *
                                                              v)
                                                          .round(),
                                                ),
                                              );
                                              _scheduleHide();
                                            }
                                          : null,
                                      onChangeEnd: duration.inMilliseconds > 0
                                          ? (v) {
                                              final target = Duration(
                                                milliseconds:
                                                    (duration.inMilliseconds *
                                                            v)
                                                        .round(),
                                              );
                                              _maybeSampleSeek(
                                                position.inSeconds.toDouble(),
                                                target.inSeconds.toDouble(),
                                              );
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                                Text(
                                  _time(duration),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _Bulat(
                                  label: 'Kunci layar',
                                  icon: KyoraIcons.lock,
                                  ukuran: 30,
                                  ikon: 18,
                                  latar: false,
                                  onTap: () => setState(() {
                                    _locked = true;
                                    _controls = true;
                                  }),
                                ),
                                const SizedBox(width: 6),
                                _Bulat(
                                  label: _fullscreen
                                      ? 'Keluar layar penuh'
                                      : 'Layar penuh',
                                  icon: _fullscreen
                                      ? KyoraIcons.fullscreenExit
                                      : KyoraIcons.fullscreen,
                                  ukuran: 30,
                                  ikon: 18,
                                  latar: false,
                                  onTap: () => _setFullscreen(!_fullscreen),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_cueText.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: _controls ? 58 : 18,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .62),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _cueText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 2),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (_error == null && !_loading) _skipButton(position),
              if (_hudLabel != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .62),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _hudIcon ?? KyoraIcons.brightness6,
                          color: Colors.white,
                          size: 24,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _hudLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 92,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(50),
                            child: LinearProgressIndicator(
                              value: _hudValue,
                              minHeight: 4,
                              backgroundColor: Colors.white24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_seekHud != null)
                Align(
                  alignment: _seekHudForward
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .55),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _seekHudForward
                                ? KyoraIcons.forward10
                                : KyoraIcons.replay10,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _seekHud!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (value?.isBuffering == true && !_loading && _error == null)
                IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: K.accent,
                      ),
                    ),
                  ),
                ),
              if (_error != null)
                Positioned(
                  left: 4,
                  top: 2,
                  child: BackButton(
                    onPressed: () {
                      if (_fullscreen) {
                        _setFullscreen(false);
                      } else {
                        Navigator.pop(context);
                      }
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _settings() {
    _hideTimer?.cancel();
    final streams = [...?_video?.streams]
      ..sort(
        (a, b) => (angkaKualitasStream(b) ?? 0).compareTo(
          angkaKualitasStream(a) ?? 0,
        ),
      );
    final servers = _video?.servers ?? const <VideoServer>[];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: K.sheetSurface,
      builder: (dialogContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (servers.length > 1) ...[
                const Text('Server', style: TextStyle(color: K.muted)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: servers
                      .where((s) => s.available && s.streams.isNotEmpty)
                      .map(
                        (server) => ChoiceChip(
                          label: Text(
                            server.name.isEmpty
                                ? 'Server ${server.nomor}'
                                : '${server.nomor}. ${server.name}',
                          ),
                          selected: server.nomor == _video?.selectedServer,
                          onSelected: (_) {
                            Navigator.pop(dialogContext);
                            _switchServer(server.nomor);
                          },
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 22),
              ],
              const Text('Kualitas video', style: TextStyle(color: K.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: streams
                    .map(
                      (stream) => ChoiceChip(
                        label: Text(stream.quality),
                        selected: stream.url == _stream?.url,
                        onSelected: (_) {
                          Navigator.pop(dialogContext);
                          _quality(stream);
                        },
                      ),
                    )
                    .toList(),
              ),
              if (_tracks.isNotEmpty) ...[
                const SizedBox(height: 22),
                const Text('Subtitle', style: TextStyle(color: K.muted)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Matikan'),
                      selected: _subtitle == null,
                      onSelected: (_) {
                        setState(() {
                          _subtitleOff = true;
                          _subtitle = null;
                          _subtitleGen++;
                          _cues = const [];
                          _cueText = '';
                        });
                        Navigator.pop(dialogContext);
                      },
                    ),
                    for (final track in _tracks)
                      ChoiceChip(
                        label: Text(track.label),
                        selected: _subtitle?.url == track.url,
                        onSelected: (_) {
                          setState(() {
                            _subtitleOff = false;
                            _subtitle = track;
                            _subtitleGen++;
                            final cached = _subCache[track.url];
                            if (cached != null) {
                              _cues = cached;
                            } else {
                              _cues = const [];
                              _cueText = '';
                              unawaited(_fetchSubtitle(track, _subtitleGen));
                            }
                          });
                          Navigator.pop(dialogContext);
                        },
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
              const Text('Kecepatan', style: TextStyle(color: K.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [.5, .75, 1.0, 1.25, 1.5, 1.75, 2.0]
                    .map(
                      (speed) => ChoiceChip(
                        label: Text('$speed×'),
                        selected: speed == _speed,
                        onSelected: (_) {
                          _player?.setPlaybackSpeed(speed);
                          unawaited(_app.setPlaybackSpeed(speed));
                          setState(() => _speed = speed);
                          Navigator.pop(dialogContext);
                        },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              StatefulBuilder(
                builder: (context, atur) => SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Lanjut otomatis',
                    style: TextStyle(fontSize: 14),
                  ),
                  value: _app.autoplay,
                  onChanged: (v) async {
                    await _app.setAutoplay(v);
                    if (context.mounted) atur(() {});
                  },
                ),
              ),
              if (_video != null) ...[
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      _unduhEpisode();
                    },
                    icon: const Icon(KyoraIcons.download, size: 18),
                    label: const Text('Unduh episode'),
                  ),
                ),
              ],
              if (AppConfig.isOwner(_app.user?.email ?? '') ||
                  (_app.user?.isDeveloper ?? false)) ...[
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      _aturSkipManual();
                    },
                    icon: const Icon(KyoraIcons.edit, size: 16),
                    label: const Text('Atur skip manual'),
                  ),
                ),
              ],
              const Text(
                'Geser kiri/kanan layar ke atas-bawah untuk kecerahan/volume. Subtitle Indonesia biasanya menyatu di video.',
                style: TextStyle(color: K.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    ).then((_) {
      if (mounted) _scheduleHide();
    });
  }

  /// Sumber unduhan per resolusi untuk satu episode.
  Map<String, List<DownloadSource>> _sumberUnduh(EpisodeVideo video) {
    final hasil = <String, List<DownloadSource>>{};
    for (final dq in video.downloads) {
      for (final link in dq.links) {
        final stream = VideoStream.fromJson({
          'url': link.url,
          'quality': dq.quality,
        });
        (hasil[dq.quality] ??= []).add(
          DownloadSource(
            quality: dq.quality,
            host: link.host,
            url: link.url,
            headers: video.headersFor(stream),
          ),
        );
      }
    }
    if (hasil.isNotEmpty) return hasil;
    final sorted = [...video.streams]
      ..sort(
        (a, b) => (angkaKualitasStream(b) ?? 0).compareTo(
          angkaKualitasStream(a) ?? 0,
        ),
      );
    for (final stream in sorted) {
      (hasil[stream.quality] ??= []).add(
        DownloadSource(
          quality: stream.quality,
          host: stream.provider.isEmpty ? 'Stream utama' : stream.provider,
          url: stream.url,
          headers: video.headersFor(stream),
        ),
      );
    }
    return hasil;
  }

  Future<void> _unduhEpisode() async {
    final video = _video;
    if (video == null) return;
    final aktif = _episode;
    final sumber = _sumberUnduh(video);
    if (sumber.isEmpty) {
      message(context, const AppFailure('Sumber unduhan belum tersedia.'));
      return;
    }
    final pilihan = await pilihUnduhan(
      context,
      judul: judul(widget.detail.anime),
      episodes: [
        for (final e in widget.detail.episodes)
          if (!(DownloadManager.instance.byEpisode(e.slug)?.done ?? false)) e,
      ],
      awal: aktif,
      kualitas: sumber.keys.toList(),
    );
    if (pilihan == null || !mounted) return;
    final api = context.read<AppState>().catalog;
    final anime = widget.detail.anime;
    final namaAnime = judul(anime);
    var gagal = 0;
    for (final e in pilihan.episodes) {
      try {
        final map = e.slug == aktif.slug
            ? sumber
            : _sumberUnduh(await api.episode(e.slug));
        final opsi = map[pilihan.kualitas] ?? map.values.firstOrNull ?? [];
        final task = await DownloadManager.instance.enqueue(
          episodeSlug: e.slug,
          animeSlug: anime.slug,
          animeTitle: namaAnime,
          episodeTitle: 'Episode ${e.label}',
          poster: anime.poster,
          sources: opsi,
        );
        if (task == null) gagal++;
      } catch (_) {
        gagal++;
      }
    }
    if (!mounted) return;
    message(
      context,
      AppFailure(
        gagal == 0
            ? '${pilihan.episodes.length} episode masuk antrean unduhan.'
            : '$gagal episode gagal dimasukkan ke antrean.',
      ),
    );
  }

  Future<void> _aturSkipManual() async {
    final video = _video;
    if (video == null) return;
    final anime = video.animeSlug.isNotEmpty
        ? video.animeSlug
        : widget.detail.anime.slug;
    String angka(RentangSkip? r, {required bool akhir}) =>
        r == null ? '' : (akhir ? r.selesai : r.mulai).toStringAsFixed(1);
    final opS = TextEditingController(text: angka(_skip.op, akhir: false));
    final opE = TextEditingController(text: angka(_skip.op, akhir: true));
    final edS = TextEditingController(text: angka(_skip.ed, akhir: false));
    final edE = TextEditingController(text: angka(_skip.ed, akhir: true));
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: K.sheetSurface,
        title: const Text('Atur skip manual'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: opS,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Intro mulai (detik)',
                ),
              ),
              TextField(
                controller: opE,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Intro selesai (detik)',
                ),
              ),
              TextField(
                controller: edS,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Outro mulai (detik)',
                ),
              ),
              TextField(
                controller: edE,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Outro selesai (detik)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              try {
                await _app.cloud.deleteSkipManual(anime, _episode.label);
                if (d.mounted) Navigator.pop(d, false);
                if (mounted) await _loadSkip();
              } catch (e) {
                if (mounted) message(context, e);
              }
            },
            child: const Text('Hapus tanda'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        await _app.cloud.skipManual(
          anime: anime,
          episode: _episode.label,
          opStart: double.tryParse(opS.text.trim()),
          opEnd: double.tryParse(opE.text.trim()),
          edStart: double.tryParse(edS.text.trim()),
          edEnd: double.tryParse(edE.text.trim()),
        );
        await _loadSkip();
      } catch (e) {
        if (mounted) message(context, e);
      }
    }
    opS.dispose();
    opE.dispose();
    edS.dispose();
    edE.dispose();
  }
}

/// Daftar episode sebagai baris ubin angka yang bisa digeser.
class _StripEpisode extends StatefulWidget {
  const _StripEpisode({
    required this.episodes,
    required this.aktif,
    required this.entryFor,
    required this.onPilih,
  });
  final List<Episode> episodes;
  final String aktif;
  final WatchEntry? Function(String slug) entryFor;
  final ValueChanged<Episode>? onPilih;

  @override
  State<_StripEpisode> createState() => _StripEpisodeState();
}

class _StripEpisodeState extends State<_StripEpisode> {
  late final ScrollController _gulir = ScrollController(
    initialScrollOffset: _posisi(),
  );

  double _posisi() {
    final i = widget.episodes.indexWhere((e) => e.slug == widget.aktif);
    return i < 2 ? 0 : (i - 2) * 57.0;
  }

  @override
  void didUpdateWidget(_StripEpisode old) {
    super.didUpdateWidget(old);
    if (old.aktif != widget.aktif && _gulir.hasClients) {
      _gulir.animateTo(
        _posisi().clamp(0.0, _gulir.position.maxScrollExtent),
        duration: K.motion,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _gulir.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: ListView.separated(
      controller: _gulir,
      scrollDirection: Axis.horizontal,
      itemCount: widget.episodes.length,
      separatorBuilder: (_, _) => const SizedBox(width: 9),
      itemBuilder: (context, i) {
        final ep = widget.episodes[i];
        final aktif = ep.slug == widget.aktif;
        final entry = widget.entryFor(ep.slug);
        final selesai = entry?.completed == true;
        final sisi = aktif ? 52.0 : 48.0;
        return Center(
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : K.motion,
            curve: Curves.easeOutBack,
            width: sisi,
            height: sisi,
            child: Stack(
              clipBehavior: Clip.none,
              fit: StackFit.expand,
              children: [
                Material(
                  color: aktif
                      ? K.accent.withValues(alpha: .38)
                      : selesai
                      ? K.accent.withValues(alpha: .26)
                      : K.surface,
                  borderRadius: BorderRadius.circular(15),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onPilih == null
                        ? null
                        : () => widget.onPilih!(ep),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (entry != null && !selesai && !aktif)
                          SizedBox(
                            width: 42,
                            height: 42,
                            child: CircularProgressIndicator(
                              value: entry.progress,
                              strokeWidth: 2.5,
                              strokeCap: StrokeCap.round,
                              color: K.accent,
                              backgroundColor: K.accent.withValues(alpha: .16),
                            ),
                          ),
                        Text(
                          ep.label,
                          style: TextStyle(
                            color: aktif ? Colors.white : K.text,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (selesai && !aktif)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        gradient: K.primaryBrush,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        KyoraIcons.checkCircle,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Tombol bulat gelap di atas video — port `CircleIconButton` & `SideButton`.
class _Bulat extends StatelessWidget {
  const _Bulat({
    required this.label,
    required this.icon,
    required this.ukuran,
    required this.onTap,
    this.ikon,
    this.latar = true,
  });
  final String label;
  final IconData icon;
  final double ukuran;
  final double? ikon;
  final bool latar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    padding: EdgeInsets.zero,
    style: IconButton.styleFrom(
      backgroundColor: latar
          ? Colors.black.withValues(alpha: .45)
          : Colors.transparent,
      disabledBackgroundColor: Colors.black26,
      foregroundColor: Colors.white,
      disabledForegroundColor: Colors.white24,
      minimumSize: Size.square(ukuran),
      fixedSize: Size.square(ukuran),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: ikon ?? ukuran * .48),
  );
}

/// Pil ikon + teks di atas video.
class _Pil extends StatelessWidget {
  const _Pil({
    required this.label,
    required this.icon,
    required this.teks,
    required this.onTap,
    this.aktif = false,
    this.maksLebar = 110,
  });
  final String label, teks;
  final IconData icon;
  final bool aktif;
  final double maksLebar;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: aktif
          ? K.accent.withValues(alpha: .88)
          : Colors.black.withValues(alpha: .45),
      borderRadius: BorderRadius.circular(50),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(maxWidth: maksLebar),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  teks,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
