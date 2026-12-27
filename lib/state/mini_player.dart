import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../data/models.dart';
import 'app_state.dart';

/// Batas geseran mini player supaya jendela 176dp tidak keluar layar:
/// posisi dasar menempel kanan bawah (padding 12/8), jadi geser kanan
/// maksimal 12, kiri sampai tepi kiri, atas hampir setinggi layar,
/// bawah maksimal 8. Cermin clamp `PosisiMini` Kotlin.
Offset clampGeserMini(Offset geser, Size layar) {
  final minX = -(layar.width - 200);
  final minY = -(layar.height - 220);
  return Offset(
    geser.dx.clamp(minX > 0 ? 0.0 : minX, 12.0),
    geser.dy.clamp(minY > 0 ? 0.0 : minY, 8.0),
  );
}

/// Sesi pemutar yang bertahan saat pengguna meninggalkan layar Tonton.
/// Port ringan `PlayerHub.nowPlaying` Kotlin: video tetap berjalan di mini player
/// sampai ditutup atau dibuka kembali ke layar Tonton.
class MiniPlayerSession extends ChangeNotifier {
  MiniPlayerSession._();
  static final MiniPlayerSession instance = MiniPlayerSession._();

  VideoPlayerController? controller;
  EpisodeVideo? video;
  VideoStream? stream;
  AnimeDetail? detail;
  Episode? episode;
  double speed = 1;
  bool visible = false;
  AppState? app;

  /// Geseran mini player dari posisi dasar; diingat selama aplikasi
  /// terbuka (cermin `PosisiMini` Kotlin), reset saat app dibuka ulang.
  Offset geser = Offset.zero;

  void setGeser(Offset nilai, Size layar) {
    geser = clampGeserMini(nilai, layar);
    notifyListeners();
  }

  Timer? _saveTimer;

  bool matches(String slug) =>
      episode?.slug == slug && controller?.value.isInitialized == true;

  void adopt({
    required VideoPlayerController controller,
    required EpisodeVideo? video,
    required VideoStream? stream,
    required AnimeDetail detail,
    required Episode episode,
    required double speed,
    required AppState app,
  }) {
    this.controller = controller;
    this.video = video;
    this.stream = stream;
    this.detail = detail;
    this.episode = episode;
    this.speed = speed;
    this.app = app;
    visible = true;
    _startSaveTimer();
    notifyListeners();
  }

  void hideForWatch() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!visible) return;
    visible = false;
    notifyListeners();
  }

  ({
    VideoPlayerController controller,
    EpisodeVideo? video,
    VideoStream? stream,
    double speed,
  })?
  takeFor(String slug) {
    if (!matches(slug)) return null;
    final c = controller;
    if (c == null) return null;
    _saveTimer?.cancel();
    _saveTimer = null;
    final result = (controller: c, video: video, stream: stream, speed: speed);
    controller = null;
    video = null;
    stream = null;
    detail = null;
    episode = null;
    visible = false;
    notifyListeners();
    return result;
  }

  void _startSaveTimer() {
    _saveTimer?.cancel();
    // Simpan progres tiap 5 detik saat bermain, sama seperti Kotlin.
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (controller?.value.isPlaying == true) unawaited(saveProgress());
    });
  }

  Future<void> saveProgress() async {
    final c = controller;
    final d = detail;
    final ep = episode;
    final a = app;
    if (c == null || d == null || ep == null || a == null) return;
    final value = c.value;
    if (!value.isInitialized || value.duration.inMilliseconds <= 0) return;
    await a.saveProgress(
      WatchEntry(
        animeSlug: d.anime.slug,
        animeTitle: d.anime.title,
        poster: d.anime.poster,
        episodeSlug: ep.slug,
        episodeTitle: 'Episode ${ep.label}',
        positionMs: value.position.inMilliseconds,
        durationMs: value.duration.inMilliseconds,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> clear() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final c = controller;
    if (c != null) await saveProgressFor(c);
    controller = null;
    visible = false;
    video = null;
    stream = null;
    detail = null;
    episode = null;
    notifyListeners();
    if (c != null) await c.dispose();
  }

  Future<void> saveProgressFor(VideoPlayerController c) async {
    final d = detail;
    final ep = episode;
    final a = app;
    if (d == null || ep == null || a == null) return;
    final value = c.value;
    if (!value.isInitialized || value.duration.inMilliseconds <= 0) return;
    await a.saveProgress(
      WatchEntry(
        animeSlug: d.anime.slug,
        animeTitle: d.anime.title,
        poster: d.anime.poster,
        episodeSlug: ep.slug,
        episodeTitle: 'Episode ${ep.label}',
        positionMs: value.position.inMilliseconds,
        durationMs: value.duration.inMilliseconds,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
