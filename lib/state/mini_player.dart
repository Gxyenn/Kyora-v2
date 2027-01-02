import 'dart:async';
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:video_player/video_player.dart';

import '../data/models.dart';
import '../data/subtitle_parser.dart';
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

  /// Subtitle yang sedang dipakai saat layar Tonton ditinggalkan.
  List<SubtitleCue> cues = const [];
  bool visible = false;
  AppState? app;

  /// Geseran mini player dari posisi dasar; diingat selama aplikasi
  /// terbuka (cermin `PosisiMini` Kotlin), reset saat app dibuka ulang.
  Offset geser = Offset.zero;

  /// adopt() dipanggil dari dispose() layar Tonton, saat pohon widget sedang
  /// terkunci. Pemberitahuan di fase itu bisa hilang (mini player tidak
  /// tampil padahal suaranya jalan), jadi ditunda sampai frame selesai.
  @override
  void notifyListeners() {
    SchedulerBinding? jadwal;
    try {
      jadwal = SchedulerBinding.instance;
    } catch (_) {
      // Test murni tanpa binding.
    }
    if (jadwal == null ||
        jadwal.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      super.notifyListeners();
      return;
    }
    jadwal.addPostFrameCallback((_) => super.notifyListeners());
    jadwal.scheduleFrame();
  }

  void setGeser(Offset nilai, Size layar) {
    geser = clampGeserMini(nilai, layar);
    notifyListeners();
  }

  Timer? _saveTimer;

  // Penanda generasi sesi: clear() berjalan async (simpan progres
  // dulu), dan selama menunggu pengguna bisa membuka Watch lain lalu
  // back sehingga adopt() memasang sesi baru. Tanpa penanda ini,
  // clear() lama yang baru selesai akan men-null-kan controller sesi
  // baru dan menyembunyikan mini player padahal videonya tetap jalan
  // (suara terdengar, jendela hilang).
  int _generasi = 0;

  // Tutup total (ulang splash/ganti mode): Watch yang ikut ter-pop
  // tidak boleh menghidupkan mini player lagi lewat adopt() sesaat
  // sesudahnya.
  DateTime? _blokirAdoptSampai;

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
    List<SubtitleCue> cues = const [],
  }) {
    final blokir = _blokirAdoptSampai;
    if (blokir != null && DateTime.now().isBefore(blokir)) {
      unawaited(controller.dispose());
      return;
    }
    _generasi++;
    final lama = this.controller;
    this.controller = controller;
    this.video = video;
    this.stream = stream;
    this.detail = detail;
    this.episode = episode;
    this.speed = speed;
    this.app = app;
    this.cues = cues;
    visible = true;
    _startSaveTimer();
    notifyListeners();
    // Controller lama yang tergantikan harus benar-benar berhenti,
    // jangan sampai dua video jalan bersamaan.
    if (lama != null && !identical(lama, controller)) {
      unawaited(lama.dispose());
    }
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
    _generasi++;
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
    // Detik XP dihitung selama video benar-benar playing di mini
    // player; progres disimpan tiap 5 detik, sama seperti Kotlin.
    var detak = 0;
    _saveTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (controller?.value.isPlaying != true) return;
      app?.recordWatchSeconds(1);
      if (++detak % 5 == 0) unawaited(saveProgress());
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

  Future<void> clear({bool total = false}) async {
    final generasi = ++_generasi;
    if (total) {
      _blokirAdoptSampai = DateTime.now().add(const Duration(seconds: 2));
    }
    _saveTimer?.cancel();
    _saveTimer = null;
    final c = controller;
    final d = detail;
    final ep = episode;
    final a = app;
    // Jendela dilepas lebih dulu: simpan progres bisa lama atau gagal
    // (mis. saat logout) dan tidak boleh menahan mini player di layar.
    controller = null;
    visible = false;
    video = null;
    stream = null;
    detail = null;
    episode = null;
    notifyListeners();
    if (c != null) {
      try {
        unawaited(c.pause().catchError((_) {}));
        await saveProgressFor(c, detail: d, episode: ep, app: a);
      } catch (_) {
        // Progres gagal tersimpan: pemutar tetap harus dilepas.
      }
    }
    // Mini ditutup: kirim detik + popup gain yang menunggu tampil, kecuali
    // selagi menunggu sudah ada sesi baru.
    if (a != null && generasi == _generasi) {
      a.tandaiMiniTampil(false);
      unawaited(a.finishWatchSession(pemutarTertutup: true));
    }
    await c?.dispose();
  }

  Future<void> saveProgressFor(
    VideoPlayerController c, {
    AnimeDetail? detail,
    Episode? episode,
    AppState? app,
  }) async {
    final d = detail ?? this.detail;
    final ep = episode ?? this.episode;
    final a = app ?? this.app;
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
