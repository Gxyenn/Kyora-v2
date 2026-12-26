import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../core/title_pref.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../kyora_icons.dart';
import 'comments_sheet.dart';

class WatchScreen extends StatefulWidget {
  const WatchScreen({
    super.key,
    required this.detail,
    required this.initialEpisode,
  });
  final AnimeDetail detail;
  final Episode initialEpisode;
  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> with WidgetsBindingObserver {
  late Episode _episode;
  late AppState _app;
  VideoPlayerController? _player;
  EpisodeVideo? _video;
  VideoStream? _stream;
  Timer? _saveTimer, _hideTimer;
  String? _error;
  bool _loading = true, _fullscreen = false, _controls = true, _fill = false;
  bool _switching = false, _autoTriggered = false, _disposed = false;
  double _speed = 1;
  int _generation = 0;
  DateTime _lastPaint = DateTime.fromMillisecondsSinceEpoch(0);
  int? _lastSecond;
  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _episode = widget.initialEpisode;
    WidgetsBinding.instance.addObserver(this);
    _loadEpisode();
    _saveTimer = Timer.periodic(const Duration(seconds: 15), (_) => _persist());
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

  Future<void> _loadEpisode() async {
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
      _loading = true;
      _error = null;
      _video = null;
      _stream = null;
      _controls = true;
      _autoTriggered = false;
    });
    try {
      final data = await _app.catalog.episode(_episode.slug);
      if (!mounted || generation != _generation) return;
      if (data.streams.isEmpty) {
        throw const AppFailure(
          'Stream belum tersedia untuk episode ini. Coba lagi nanti.',
        );
      }
      _video = data;
      final streams = [...data.streams];
      final preferred = streams
          .where((s) => s.quality.contains(_app.quality.replaceAll('p', '')))
          .firstOrNull;
      if (preferred != null) {
        streams.remove(preferred);
        streams.insert(0, preferred);
      }
      final previous = _app.entryFor(_episode.slug);
      final resume = previous != null && !previous.completed
          ? Duration(milliseconds: previous.positionMs)
          : Duration.zero;
      var started = false;
      for (final stream in streams) {
        if (await _initializeStream(stream, resume, generation, play: true)) {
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
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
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
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(stream.url),
      httpHeaders: _video!.headersFor(stream),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
    );
    try {
      await controller.initialize().timeout(const Duration(seconds: 35));
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return false;
      }
      if (position > Duration.zero && position < controller.value.duration) {
        await controller.seekTo(position);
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

  Future<void> _quality(VideoStream stream) async {
    if (_loading || stream == _stream) return;
    final old = _player;
    final position = old?.value.position ?? Duration.zero;
    final playing = old?.value.isPlaying ?? true;
    unawaited(_persist());
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    old?.removeListener(_tick);
    _player = null;
    await old?.dispose();
    if (!mounted) return;
    if (!await _initializeStream(stream, position, generation, play: playing) &&
        mounted) {
      setState(() {
        _loading = false;
        _error = 'Kualitas ini belum bisa diputar. Coba muat ulang video.';
      });
    }
  }

  void _tick() {
    if (!mounted || _disposed) return;
    final value = _player?.value;
    if (value == null) return;
    if (value.hasError && _error == null) {
      setState(() {
        _error =
            'Koneksi video terputus. Muat ulang untuk mendapatkan tautan baru.';
      });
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
    // Capture the old episode before replacing its identity.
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

  void _seek(int seconds) {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    final milliseconds = (player.value.position.inMilliseconds + seconds * 1000)
        .clamp(0, player.value.duration.inMilliseconds);
    player.seekTo(Duration(milliseconds: milliseconds));
    setState(() => _controls = true);
    _scheduleHide();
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
    unawaited(_persist());
    unawaited(_app.finishWatchSession());
    _saveTimer?.cancel();
    _hideTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _player?.removeListener(_tick);
    _player?.dispose();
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
  Widget build(BuildContext context) => PopScope(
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
                        if (anime.score.isNotEmpty) _tag('★ ${anime.score}'),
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

  Widget _playerArea() {
    final player = _player;
    final value = player?.value;
    final duration = value?.duration ?? Duration.zero;
    final position = value?.position ?? Duration.zero;
    return Material(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (player != null && value!.isInitialized)
            Center(
              child: _fill
                  ? SizedBox.expand(
                      child: FittedBox(
                        fit: BoxFit.cover,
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
              setState(() => _controls = !_controls);
              if (_controls) _scheduleHide();
            },
            onDoubleTapDown: (details) {
              if (!_app.gestures) return;
              final width =
                  context.size?.width ?? MediaQuery.sizeOf(context).width;
              _seek(details.localPosition.dx < width / 2 ? -10 : 10);
            },
            onDoubleTap: () {},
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
          if (_error == null)
            AnimatedOpacity(
              opacity: _controls ? 1 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : K.motion,
              child: IgnorePointer(
                ignoring: !_controls,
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
                              label: _fill ? 'Tampilkan utuh' : 'Penuhi layar',
                              icon: KyoraIcons.aspectRatio,
                              teks: _fill ? 'FILL' : 'FIT',
                              onTap: () => setState(() => _fill = !_fill),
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
                                          (v * duration.inMilliseconds).round(),
                                    ),
                                  ),
                                  onChanged: duration.inMilliseconds > 0
                                      ? (v) {
                                          player?.seekTo(
                                            Duration(
                                              milliseconds:
                                                  (duration.inMilliseconds * v)
                                                      .round(),
                                            ),
                                          );
                                          _scheduleHide();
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
      ),
    );
  }

  void _settings() {
    _hideTimer?.cancel();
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
              const Text('Kualitas video', style: TextStyle(color: K.muted)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: (_video?.streams ?? [])
                    .map(
                      (stream) => ChoiceChip(
                        label: Text(stream.quality),
                        selected: stream == _stream,
                        onSelected: (_) {
                          Navigator.pop(dialogContext);
                          _quality(stream);
                        },
                      ),
                    )
                    .toList(),
              ),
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
              const Text(
                'Subtitle Indonesia biasanya menyatu di video.',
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
