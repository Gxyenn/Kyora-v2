import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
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
    child: Scaffold(
      backgroundColor: _fullscreen ? Colors.black : K.background,
      body: _fullscreen
          ? SizedBox.expand(child: _playerArea())
          : SafeArea(
              child: Column(
                children: [
                  AspectRatio(aspectRatio: 16 / 9, child: _playerArea()),
                  Expanded(
                    child: ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sedang diputar',
                                style: TextStyle(
                                  color: K.accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.detail.anime.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                'Episode ${_episode.label} · Subtitle Indonesia',
                                style: const TextStyle(
                                  color: K.muted,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _video == null || _loading
                                        ? null
                                        : _settings,
                                    icon: const Icon(
                                      Icons.tune_rounded,
                                      size: 18,
                                    ),
                                    label: Text(_stream?.quality ?? 'Kualitas'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _video == null || _loading
                                        ? null
                                        : _settings,
                                    icon: const Icon(
                                      Icons.speed_rounded,
                                      size: 18,
                                    ),
                                    label: Text('$_speed×'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: K.sheetSurface,
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: BorderRadius.vertical(
                                          top: Radius.circular(30),
                                        ),
                                      ),
                                      builder: (_) => CommentsSheet(
                                        episodeSlug: _episode.slug,
                                        animeSlug: widget.detail.anime.slug,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Komentar'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed:
                                          _adjacent(-1) == null || _loading
                                          ? null
                                          : () =>
                                                _switchEpisode(_adjacent(-1)!),
                                      icon: const Icon(
                                        Icons.skip_previous_rounded,
                                        size: 19,
                                      ),
                                      label: const Text('Sebelumnya'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed:
                                          _adjacent(1) == null || _loading
                                          ? null
                                          : () => _switchEpisode(_adjacent(1)!),
                                      icon: const Icon(
                                        Icons.skip_next_rounded,
                                        size: 19,
                                      ),
                                      label: const Text('Berikutnya'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Lanjut otomatis',
                                  style: TextStyle(fontSize: 14),
                                ),
                                subtitle: const Text(
                                  'Putar episode berikutnya',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: K.muted,
                                  ),
                                ),
                                value: context.watch<AppState>().autoplay,
                                onChanged: _app.setAutoplay,
                              ),
                            ],
                          ),
                        ),
                        const SectionTitle('Episode lainnya'),
                        ...widget.detail.episodes.map(
                          (ep) => ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 4,
                            ),
                            selected: ep.slug == _episode.slug,
                            selectedTileColor: K.accent.withValues(alpha: .08),
                            leading: CircleAvatar(
                              backgroundColor: K.surface,
                              child: Text(
                                ep.label,
                                style: TextStyle(
                                  color: K.accent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              'Episode ${ep.label}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              ep.slug == _episode.slug
                                  ? 'Sedang diputar'
                                  : 'Subtitle Indonesia',
                              style: const TextStyle(
                                color: K.muted,
                                fontSize: 11,
                              ),
                            ),
                            trailing: Icon(
                              ep.slug == _episode.slug
                                  ? Icons.equalizer_rounded
                                  : Icons.play_arrow_rounded,
                              color: K.accent,
                            ),
                            onTap: _loading ? null : () => _switchEpisode(ep),
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ],
              ),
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
                      top: _fullscreen ? 12 : 2,
                      left: 4,
                      right: 8,
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Kembali',
                            onPressed: () {
                              if (_fullscreen) {
                                _setFullscreen(false);
                              } else {
                                Navigator.pop(context);
                              }
                            },
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                          Expanded(
                            child: Text(
                              'Episode ${_episode.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (_fullscreen)
                            IconButton(
                              tooltip: _fill
                                  ? 'Tampilkan utuh'
                                  : 'Penuhi layar',
                              onPressed: () => setState(() => _fill = !_fill),
                              icon: const Icon(Icons.aspect_ratio_rounded),
                            ),
                          IconButton(
                            tooltip: 'Pengaturan pemutar',
                            onPressed: _loading ? null : _settings,
                            icon: const Icon(Icons.settings_outlined, size: 21),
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
                              IconButton(
                                tooltip: 'Mundur 10 detik',
                                onPressed: () => _seek(-10),
                                icon: const Icon(
                                  Icons.replay_10_rounded,
                                  size: 30,
                                ),
                              ),
                              const SizedBox(width: 24),
                              IconButton.filled(
                                tooltip: value?.isPlaying == true
                                    ? 'Jeda'
                                    : 'Putar',
                                onPressed: _togglePlay,
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.white.withValues(
                                    alpha: .2,
                                  ),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(58, 58),
                                ),
                                icon: Icon(
                                  value?.isPlaying == true
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 34,
                                ),
                              ),
                              const SizedBox(width: 24),
                              IconButton(
                                tooltip: 'Maju 10 detik',
                                onPressed: () => _seek(10),
                                icon: const Icon(
                                  Icons.forward_10_rounded,
                                  size: 30,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      bottom: 0,
                      left: 12,
                      right: 4,
                      child: Row(
                        children: [
                          Text(
                            '${_time(position)} / ${_time(duration)}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 2,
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
                                    milliseconds: (v * duration.inMilliseconds)
                                        .round(),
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
                          IconButton(
                            tooltip: _fullscreen
                                ? 'Keluar layar penuh'
                                : 'Layar penuh',
                            onPressed: () => _setFullscreen(!_fullscreen),
                            icon: Icon(
                              _fullscreen
                                  ? Icons.fullscreen_exit_rounded
                                  : Icons.fullscreen_rounded,
                            ),
                          ),
                        ],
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
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pengaturan pemutar'),
        content: SizedBox(
          width: 340,
          child: SingleChildScrollView(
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
                const SizedBox(height: 18),
                const Text(
                  'Subtitle Indonesia biasanya menyatu di video.',
                  style: TextStyle(color: K.muted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Selesai'),
          ),
        ],
      ),
    ).then((_) {
      if (mounted) _scheduleHide();
    });
  }
}
