import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../core/config.dart';
import '../data/extra_models.dart';
import '../data/models.dart';
import '../data/suara_native.dart';
import '../data/suara_pcm.dart';
import 'app_state.dart';
import 'mini_player.dart';

/// Ukuran popup chat Kyroom, persis `PopupChatKyroom` Kotlin.
const double lebarPopupChatKyroom = 340;
const double tinggiPopupChatKyroom = 292;

/// Lebar mini player nobar Kyroom, persis `MiniPlayerKyroom` Kotlin.
const double lebarMiniKyroom = 196;

/// Jepit geseran jendela mengambang supaya tidak keluar layar
/// (port `bisaDiseret`/`PosisiSeret` Kotlin): [dasar] posisi tanpa geser,
/// [ukuran] ukuran elemen, [layar] ukuran layar, [atas]/[bawah] inset aman.
Offset clampGeserDalamLayar(
  Offset geser, {
  required Offset dasar,
  required Size ukuran,
  required Size layar,
  double atas = 0,
  double bawah = 0,
}) {
  final minX = -dasar.dx;
  final maxX = layar.width - ukuran.width - dasar.dx;
  final minY = atas - dasar.dy;
  final maxY = layar.height - bawah - ukuran.height - dasar.dy;
  return Offset(
    geser.dx.clamp(math.min(minX, maxX), math.max(minX, maxX)),
    geser.dy.clamp(math.min(minY, maxY), math.max(minY, maxY)),
  );
}

/// Keputusan visibilitas aplikasi untuk sesi Kyroom (`onStop`/`onStart`
/// MainActivity). Meninggalkan aplikasi tidak menutup room: layanan latar
/// depan menjaga suara, dan keluar hanya lewat tombol Keluar (room atau
/// notifikasi) atau menggeser aplikasi dari daftar terbaru.
enum KeputusanVisibilitas {
  /// Aplikasi terlihat (atau PiP): sinkronkan video ke posisi room.
  terlihat,

  /// Tidak terlihat (layar mati, pindah aplikasi, halaman lain): jeda video
  /// lokal, suara room tetap jalan, sesi tidak ditutup.
  sembunyi,
}

KeputusanVisibilitas putuskanVisibilitas({
  required bool visible,
  required bool inPip,
  bool changingConfigurations = false,
}) => visible || inPip || changingConfigurations
    ? KeputusanVisibilitas.terlihat
    : KeputusanVisibilitas.sembunyi;

/// Gerbang data sesi Kyroom. Produksi memakai [KyroomGatewayApp];
/// test menyuntikkan palsu supaya perilaku sesi bisa diuji tanpa server.
abstract interface class KyroomGateway {
  Future<List<KyroomRoom>> rooms();
  Future<KyroomRoom> buat(String nama);
  Future<KyroomRoom> lihat(String id);
  Future<KyroomRoom> gabung(String id);
  Future<void> keluar(String id);
  Future<void> mic(String id, bool bisu);
  Future<KyroomRoom> aksi(String id, String target, String aksi);
  Future<KyroomRoom> layar(String id, bool aktif);
  Future<void> emote(String id, String ke, String kode);
  Future<KyroomMessage> chat(String id, String teks);
  Future<KyroomRoom> nobar(
    String id, {
    required String eps,
    required String judul,
    required int posisiMs,
    required bool main,
    required double speed,
    required String animeSlug,
  });
  Future<KyroomSuara> suara(
    String id, {
    required int sejak,
    int? nobarRev,
    int? emoteN,
    int? chatN,
  });
  Future<void> kirimSuara(String id, String data);
  Future<EpisodeVideo> episode(String slug, {int? server});
  Future<AnimeDetail> detail(String slug);
  String get quality;
  int get serverUtama;
  String get audioPilihan;
  Future<void> saveProgress(WatchEntry entry);
  void recordWatchSeconds(int seconds);
  Future<void> finishWatchSession({
    bool pindahEpisode = false,
    bool pemutarTertutup = false,
  });
}

/// Adapter produksi: cloud + katalog + XP/riwayat dari [AppState].
/// Route backend apa adanya, tidak diubah.
class KyroomGatewayApp implements KyroomGateway {
  KyroomGatewayApp(this.app);
  final AppState app;

  @override
  Future<List<KyroomRoom>> rooms() => app.cloud.kyroomRooms();
  @override
  Future<KyroomRoom> buat(String nama) => app.cloud.kyroomBuat(nama);
  @override
  Future<KyroomRoom> lihat(String id) => app.cloud.kyroomLihat(id);
  @override
  Future<KyroomRoom> gabung(String id) => app.cloud.kyroomGabung(id);
  @override
  Future<void> keluar(String id) => app.cloud.kyroomKeluar(id);
  @override
  Future<void> mic(String id, bool bisu) => app.cloud.kyroomMic(id, bisu);
  @override
  Future<KyroomRoom> aksi(String id, String target, String aksi) =>
      app.cloud.kyroomAksi(id, target, aksi);
  @override
  Future<KyroomRoom> layar(String id, bool aktif) =>
      app.cloud.kyroomLayar(id, aktif);
  @override
  Future<void> emote(String id, String ke, String kode) =>
      app.cloud.kyroomEmote(id, ke, kode);
  @override
  Future<KyroomMessage> chat(String id, String teks) =>
      app.cloud.kyroomChat(id, teks);
  @override
  Future<KyroomRoom> nobar(
    String id, {
    required String eps,
    required String judul,
    required int posisiMs,
    required bool main,
    required double speed,
    required String animeSlug,
  }) => app.cloud.kyroomNobar(
    id,
    eps: eps,
    judul: judul,
    posisiMs: posisiMs,
    main: main,
    speed: speed,
    animeSlug: animeSlug,
  );
  @override
  Future<KyroomSuara> suara(
    String id, {
    required int sejak,
    int? nobarRev,
    int? emoteN,
    int? chatN,
  }) => app.cloud.kyroomSuara(
    id,
    sejak: sejak,
    nobarRev: nobarRev,
    emoteN: emoteN,
    chatN: chatN,
  );
  @override
  Future<void> kirimSuara(String id, String data) =>
      app.cloud.kyroomKirimSuara(id, data);
  @override
  Future<EpisodeVideo> episode(String slug, {int? server}) =>
      app.catalog.episode(slug, server: server);
  @override
  Future<AnimeDetail> detail(String slug) => app.catalog.detail(slug);
  @override
  String get quality => app.quality;
  @override
  int get serverUtama => app.serverUtama;
  @override
  String get audioPilihan => app.audioPilihan;
  @override
  Future<void> saveProgress(WatchEntry entry) => app.saveProgress(entry);
  @override
  void recordWatchSeconds(int seconds) => app.recordWatchSeconds(seconds);
  @override
  Future<void> finishWatchSession({
    bool pindahEpisode = false,
    bool pemutarTertutup = false,
  }) => app.finishWatchSession(
    pindahEpisode: pindahEpisode,
    pemutarTertutup: pemutarTertutup,
  );
}

/// Pemutar nobar milik sesi. Dibungkus antarmuka supaya perilaku sesi
/// (resume, sinkron, ducking) bisa diuji dengan pemutar palsu.
abstract interface class NobarPlayer {
  VideoPlayerController? get controller;
  Listenable get listenable;
  bool get initialized;
  bool get playing;
  bool get buffering;
  bool get completed;
  Duration get position;
  Duration get duration;
  Size get size;
  double get volume;
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration target);
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> dispose();
}

class VideoNobarPlayer implements NobarPlayer {
  VideoNobarPlayer(this._controller);
  final VideoPlayerController _controller;

  @override
  VideoPlayerController? get controller => _controller;
  @override
  Listenable get listenable => _controller;
  @override
  bool get initialized => _controller.value.isInitialized;
  @override
  bool get playing => _controller.value.isPlaying;
  @override
  bool get buffering => _controller.value.isBuffering;
  @override
  bool get completed => _controller.value.isCompleted;
  @override
  Duration get position => _controller.value.position;
  @override
  Duration get duration => _controller.value.duration;
  @override
  Size get size => _controller.value.size;
  @override
  double get volume => _controller.value.volume;
  @override
  Future<void> play() => _controller.play();
  @override
  Future<void> pause() => _controller.pause();
  @override
  Future<void> seekTo(Duration target) => _controller.seekTo(target);
  @override
  Future<void> setSpeed(double speed) => _controller.setPlaybackSpeed(speed);
  @override
  Future<void> setVolume(double volume) => _controller.setVolume(volume);
  @override
  Future<void> dispose() => _controller.dispose();
}

typedef PembuatPemutarNobar = Future<NobarPlayer> Function(
  VideoStream stream,
  EpisodeVideo video,
);

Future<NobarPlayer> buatPemutarNobarBawaan(
  VideoStream stream,
  EpisodeVideo video,
) async {
  final c = VideoPlayerController.networkUrl(
    Uri.parse(stream.url),
    formatHint: stream.needsHlsHint ? VideoFormat.hls : null,
    httpHeaders: video.headersFor(stream),
  );
  try {
    await c.initialize().timeout(const Duration(seconds: 35));
  } catch (_) {
    await c.dispose();
    throw const AppFailure('Failed to load video.');
  }
  return VideoNobarPlayer(c);
}

/// Sinyal nobar beserta waktu diterima, supaya posisi kini bisa dihitung
/// (port `Nobar.posisiKiniMs` Kotlin).
class SinyalNobar {
  SinyalNobar(this.data, {DateTime? diterima})
    : diterima = diterima ?? DateTime.now();
  final KyroomNobar data;
  final DateTime diterima;

  int posisiKiniMs([DateTime? kini]) {
    final lewat = data.main
        ? (kini ?? DateTime.now()).difference(diterima).inMilliseconds *
              data.speed
        : 0;
    return (data.posisi * 1000 + lewat).round();
  }
}

/// Emote yang sedang beranimasi di layar room.
class EmoteAktifKyroom {
  const EmoteAktifKyroom(this.emote, this.diterimaMs);
  final KyroomEmote emote;
  final int diterimaMs;
}

// Ambang sinkron, sama dengan `KyroomNobar.kt`.
const int toleransiPerintahMs = 1500;
const int toleransiDriftMs = 3500;
const int lompatanMs = 3000;

/// Sesi Kyroom global — port `KyroomSesi` Kotlin.
///
/// Hidup di luar route: halaman room penuh adalah overlay, tombol kembali
/// hanya memperkecil ke bilah/mini player, dan sesi (poll, long-poll
/// suara/chat/emote, mic, pemutar nobar) tetap jalan sampai pengguna
/// benar-benar keluar, dikeluarkan host, atau keluar aplikasi.
class KyroomSession extends ChangeNotifier {
  KyroomSession({
    KyroomGateway? gateway,
    JembatanSuara? jembatanSuara,
    PembuatPemutarNobar? pembuatPemutar,
    DateTime Function()? sekarang,
    this.jedaPoll = const Duration(milliseconds: 2500),
  }) : _gateway = gateway,
       _jembatanSuara = jembatanSuara,
       _pembuatPemutar = pembuatPemutar ?? buatPemutarNobarBawaan,
       _sekarang = sekarang ?? DateTime.now;

  static final KyroomSession instance = KyroomSession();

  /// Pasang gateway produksi sekali dari shell (AppState siap).
  void pasangGateway(KyroomGateway gateway) => _gateway ??= gateway;

  KyroomGateway? _gateway;
  final JembatanSuara? _jembatanSuara;
  final PembuatPemutarNobar _pembuatPemutar;
  final DateTime Function() _sekarang;
  final Duration jedaPoll;

  KyroomGateway get gateway {
    final g = _gateway;
    if (g == null) throw StateError('KyroomSession gateway belum dipasang');
    return g;
  }

  bool get gatewaySiap => _gateway != null;

  KyroomRoom? room;
  bool penuh = false;
  bool menyambung = false;
  bool diAplikasi = true;
  bool modeSuaraSaja = false;
  bool chatTerbuka = false;
  bool diPip = false;
  int belumDibaca = 0;
  List<KyroomMessage> pesanChat = const [];
  List<EmoteAktifKyroom> emoteAktif = const [];
  SinyalNobar? sinyal;
  SesiSuara? suara;

  /// Geseran popup chat / bilah / mini player (diingat selama sesi).
  Offset geserChat = Offset.zero;
  Offset geserBilah = Offset.zero;
  Offset geserMini = Offset.zero;
  Size? _layarGeserChat;

  /// Pesan sesaat untuk ditampilkan overlay (toast Kotlin).
  String? pesanSesaat;
  int nomorPesanSesaat = 0;

  // Pemutar + sumber nobar milik sesi (bertahan saat diperkecil).
  NobarPlayer? pemutar;
  EpisodeVideo? videoNobar;
  VideoStream? streamNobar;
  AnimeDetail? detailNobar;
  int serverNobar = 0;
  bool memuatNobar = false;
  String? galatNobar;
  bool inginMain = false;

  bool get dibisukan => room?.dibisukan ?? false;

  /// Niat mic pengguna. Tetap hidup selagi dibisukan host, jadi siaran
  /// lanjut otomatis begitu host mengizinkan lagi (persis Kotlin:
  /// `mic` tidak dimatikan oleh `dibisukan`, hanya `micHidup`).
  bool micDiminta = false;
  bool get micHidup => micDiminta && !dibisukan && (suara?.mic ?? false);
  bool get sayaHost => room?.sayaHost ?? false;
  bool get sayaPengendali => room?.sayaPengendali ?? false;

  /// Host sedang memutar nobar aktif — tidak boleh membuka pemutar solo.
  bool get hostSedangNobar => room != null && sayaHost && room!.nobar != null;
  bool get nobarAktif => room?.nobar != null && !modeSuaraSaja;
  bool get nobarSedangPutar =>
      nobarAktif && diAplikasi && (pemutar?.playing ?? false);

  /// Mini player nobar aktif saat room diperkecil dan bukan mode suara saja.
  bool get miniNobarAktif =>
      room != null &&
      !penuh &&
      room!.nobar != null &&
      !modeSuaraSaja &&
      pemutar != null;

  /// Banner pengendali sementara (host pergi dari layar room).
  bool get pengendaliSementara =>
      room != null && room!.nobar != null && sayaPengendali && !sayaHost;
  String get namaPengendali =>
      room?.anggota.where((a) => a.id == room!.pengendali).firstOrNull?.nama ??
      '';

  int _generasi = 0;
  int _revisiNobarTerakhir = 0;
  int _nomorEmoteTerakhir = 0;
  int _nomorChatTerakhir = 0;
  int _idLokalEmote = -1;
  bool _diLayar = true;
  DateTime? _putusSejak;
  Timer? _timerPoll;
  Timer? _timerPrune;
  Timer? _timerTick;
  int _tick = 0;
  DateTime _koreksiTerakhir = DateTime.fromMillisecondsSinceEpoch(0);
  bool _selesaiDitangani = false;
  String? _epsPemutar;
  int _generasiMuat = 0;
  Future<void> _antreLayar = Future<void>.value();
  Future<void> _antreMic = Future<void>.value();
  String? _judulLayanan;
  bool _pollBerjalan = false;
  bool _disposed = false;
  Future<void>? _muatBerjalan;
  String? _epsDimuat;

  void _beriTahu() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timerPoll?.cancel();
    _timerPrune?.cancel();
    _timerTick?.cancel();
    super.dispose();
  }

  /// Geseran bilah/mini/popup berubah dari UI.
  void geserBerubah() => _beriTahu();

  /// Masuk/keluar Picture-in-Picture nobar (dari panel pemutar).
  void aturDiPip(bool nilai) {
    if (diPip == nilai) return;
    diPip = nilai;
    _beriTahu();
  }

  void _toast(String pesan) {
    if (pesan.isEmpty) return;
    pesanSesaat = pesan;
    nomorPesanSesaat++;
  }

  /* ---------------------------------------------------------- mulai/keluar */

  /// Mulai sesi untuk [awal] (hasil buat/gabung). Room yang sama cukup
  /// dibuka penuh; room lain ditinggalkan dulu sampai server melepas
  /// membership supaya gabung berikutnya tidak kena 409.
  Future<void> mulai(KyroomRoom awal) async {
    if (room?.id == awal.id) {
      bukaPenuh();
      return;
    }
    if (room != null) await keluarDanTunggu();
    final generasi = ++_generasi;
    room = awal;
    _revisiNobarTerakhir = awal.nobarRev;
    _nomorEmoteTerakhir = awal.emoteN;
    _nomorChatTerakhir = awal.chatN;
    pesanChat = List.of(awal.chat);
    belumDibaca = 0;
    chatTerbuka = false;
    emoteAktif = const [];
    modeSuaraSaja = false;
    geserChat = Offset.zero;
    geserBilah = Offset.zero;
    geserMini = Offset.zero;
    _layarGeserChat = null;
    penuh = true;
    diAplikasi = true;
    _diLayar = true;
    menyambung = false;
    _putusSejak = null;
    micDiminta = false;
    sinyal = _sinyalDari(awal.nobar);
    _judulLayanan = null;
    suara = SesiSuara(
      kirimSuara: (data) => gateway.kirimSuara(awal.id, data),
      jembatan: _jembatanSuara,
      potongMs: SuaraPcm.potongKyroomMs,
      penguat: 1.6,
      onKeluarLayanan: () {
        if (generasi == _generasi) keluar();
      },
    )..addListener(_beriTahu);
    _perbaruiLayanan();
    _timerPoll = Timer.periodic(jedaPoll, (_) => unawaited(pollSekali()));
    _timerPrune = Timer.periodic(
      const Duration(milliseconds: 180),
      (_) => _prune(),
    );
    _timerTick = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _detak(),
    );
    unawaited(_dengar(generasi, awal.id));
    laporLayar(true);
    _sinkronPemutarSolo();
    unawaited(_pastikanPemutar());
    _beriTahu();
  }

  SinyalNobar? _sinyalDari(KyroomNobar? n) =>
      n == null || n.eps.isEmpty ? null : SinyalNobar(n, diterima: _sekarang());

  /// Keluar sesi. Membership dilepas ke server (fire-and-forget, persis
  /// Kotlin); pakai [keluarDanTunggu] bila langsung gabung room lain.
  void keluar([String pesan = '']) => unawaited(keluarDanTunggu(pesan));

  Future<void> keluarDanTunggu([String pesan = '']) async {
    final id = room?.id;
    if (id == null) return;
    _generasi++;
    _generasiMuat++;
    _timerPoll?.cancel();
    _timerPrune?.cancel();
    _timerTick?.cancel();
    _timerPoll = _timerPrune = _timerTick = null;
    _simpanRiwayat();
    unawaited(gateway.finishWatchSession(pemutarTertutup: true));
    final p = pemutar;
    pemutar = null;
    _epsPemutar = null;
    videoNobar = null;
    streamNobar = null;
    detailNobar = null;
    galatNobar = null;
    memuatNobar = false;
    inginMain = false;
    if (p != null) unawaited(p.dispose());
    final s = suara;
    suara = null;
    if (s != null) {
      s.removeListener(_beriTahu);
      unawaited(s.berhentiLayanan());
      s.dispose();
    }
    room = null;
    sinyal = null;
    penuh = false;
    menyambung = false;
    modeSuaraSaja = false;
    chatTerbuka = false;
    diPip = false;
    belumDibaca = 0;
    pesanChat = const [];
    emoteAktif = const [];
    micDiminta = false;
    _revisiNobarTerakhir = 0;
    _nomorEmoteTerakhir = 0;
    _nomorChatTerakhir = 0;
    _putusSejak = null;
    _judulLayanan = null;
    _toast(pesan);
    _beriTahu();
    try {
      await gateway.keluar(id);
    } catch (_) {
      // Server melepas membership basi sendiri; UI sudah bersih.
    }
  }

  /* ------------------------------------------------------------- tampilan */

  /// Perkecil halaman room (tombol kembali): sesi tetap jalan.
  void perkecil() {
    if (room == null || !penuh) return;
    penuh = false;
    aturChatTerbuka(false);
    // Mini player nobar tetap "di layar" (pengendali tidak berpindah);
    // bilah suara berarti pergi dari layar room.
    laporLayar(miniNobarAktif);
    _beriTahu();
  }

  /// Buka kembali halaman penuh (otomatis keluar mode suara saja).
  void bukaPenuh() {
    if (room == null) return;
    modeSuaraSaja = false;
    penuh = true;
    laporLayar(diAplikasi);
    unawaited(_pastikanPemutar());
    _beriTahu();
  }

  /// Non-host beralih ke mode suara saja (mini player jadi bilah suara).
  void masukModeSuaraSaja() {
    if (room == null || sayaHost || modeSuaraSaja) return;
    modeSuaraSaja = true;
    unawaited(pemutar?.pause());
    _simpanRiwayat();
    unawaited(gateway.finishWatchSession(pemutarTertutup: true));
    if (!penuh) laporLayar(false);
    _beriTahu();
  }

  /// Guard pemutar solo: host nobar ditolak, non-host nobar jadi suara saja.
  /// Mengembalikan false bila pemutar solo tidak boleh dibuka.
  bool saatMasukPemutarSolo() {
    if (hostSedangNobar) return false;
    if (room?.nobar != null && !sayaHost) masukModeSuaraSaja();
    return true;
  }

  void aturChatTerbuka(bool terbuka) {
    if (chatTerbuka == terbuka && !terbuka) return;
    chatTerbuka = terbuka;
    if (terbuka) belumDibaca = 0;
    _beriTahu();
  }

  /// Layar berubah ukuran (rotasi/lipat): popup chat kembali ke bawah.
  void catatUkuranLayarChat(Size ukuran) {
    if (_layarGeserChat != null && _layarGeserChat != ukuran) {
      geserChat = Offset.zero;
    }
    _layarGeserChat = ukuran;
  }

  /* ----------------------------------------------------------- visibilitas */

  /// Terapkan keputusan visibilitas native (onStop/onStart Android).
  void tanganiVisibilitas({
    required bool visible,
    required bool inPip,
    bool changingConfigurations = false,
  }) => aturAplikasiTerlihat(
    putuskanVisibilitas(
          visible: visible,
          inPip: inPip,
          changingConfigurations: changingConfigurations,
        ) ==
        KeputusanVisibilitas.terlihat,
  );

  /// Aplikasi tidak terlihat sementara (layar mati/pindah aplikasi):
  /// video lokal dijeda dan kendali diserahkan server, suara tetap jalan.
  /// Kembali: lompat ke posisi room dan putar lagi sesuai sinyal host.
  void aturAplikasiTerlihat(bool terlihat) {
    if (diAplikasi == terlihat) return;
    diAplikasi = terlihat;
    if (room == null) return;
    if (!terlihat) {
      unawaited(pemutar?.pause());
      _simpanRiwayat();
      unawaited(gateway.finishWatchSession());
      laporLayar(false);
      _beriTahu();
      return;
    }
    final s = sinyal;
    final p = pemutar;
    if (s != null && p != null && !modeSuaraSaja) {
      unawaited(p.seekTo(Duration(milliseconds: s.posisiKiniMs(_sekarang()))));
      inginMain = s.data.main;
      if (s.data.main) {
        unawaited(p.play());
      } else {
        unawaited(p.pause());
      }
    } else {
      unawaited(_pastikanPemutar());
    }
    if (penuh || miniNobarAktif) laporLayar(true);
    _beriTahu();
  }

  /* ----------------------------------------------------------------- poll */

  /// Satu putaran poll room (2,5 detik, persis Kotlin). 403 berarti
  /// membership dilepas server: coba gabung lagi; bila gabung ikut ditolak
  /// (dikeluarkan host/penuh/ditutup) sesi ditutup dengan pesan server —
  /// tidak ada lagi ghost room.
  Future<void> pollSekali() async {
    final awal = room;
    if (awal == null || _pollBerjalan) return;
    _pollBerjalan = true;
    final generasi = _generasi;
    try {
      KyroomRoom baru;
      var masukLagi = false;
      try {
        baru = await gateway.lihat(awal.id);
      } catch (e) {
        if (e is AppFailure && e.status == 403) {
          baru = await gateway.gabung(awal.id);
          masukLagi = true;
        } else {
          rethrow;
        }
      }
      if (generasi != _generasi || room?.id != awal.id) return;
      final duluDibisukan = dibisukan;
      final pulih = menyambung || masukLagi;
      _terapkanRoom(baru);
      menyambung = false;
      _putusSejak = null;
      if (pulih || duluDibisukan != dibisukan) _terapkanMic();
      if (pulih) laporLayar(_diLayar);
      _beriTahu();
    } catch (e) {
      if (generasi != _generasi || room?.id != awal.id) return;
      final status = e is AppFailure ? e.status : null;
      if (status == 403 || status == 404 || status == 409) {
        keluar(e is AppFailure ? e.message : 'Room closed.');
      } else {
        _putusSejak ??= _sekarang();
        menyambung = true;
        if (_sekarang().difference(_putusSejak!) > const Duration(minutes: 5)) {
          keluar('Connection lost.');
        } else {
          _beriTahu();
        }
      }
    } finally {
      _pollBerjalan = false;
    }
  }

  /// Long-poll gabungan suara/nobar/emote/chat.
  Future<void> _dengar(int generasi, String id) async {
    var sejak = -1;
    while (generasi == _generasi && room?.id == id) {
      try {
        final d = await gateway.suara(
          id,
          sejak: sejak,
          nobarRev: _revisiNobarTerakhir,
          emoteN: _nomorEmoteTerakhir,
          chatN: _nomorChatTerakhir,
        );
        if (generasi != _generasi || room?.id != id) return;
        sejak = d.n;
        if (d.emoteN > _nomorEmoteTerakhir) _nomorEmoteTerakhir = d.emoteN;
        if (d.chatN > _nomorChatTerakhir) _nomorChatTerakhir = d.chatN;
        for (final potongan in d.suara) {
          suara?.terimaPotongan(potongan);
        }
        final nobarBerubah = d.adaNobarRev && d.nobarRev > _revisiNobarTerakhir;
        if (nobarBerubah) {
          _perbaruiNobarInstan(d.nobar, d.nobarRev);
        }
        if (d.emote.isNotEmpty) _tambahkanEmote(d.emote);
        if (d.chat.isNotEmpty) {
          _gabungkanChat(d.chat, hitungBelumDibaca: true);
        }
        // Hanya beri tahu bila ada perubahan; balasan kosong long-poll
        // tidak boleh membangun ulang UI terus-menerus.
        if (d.suara.isNotEmpty ||
            d.emote.isNotEmpty ||
            d.chat.isNotEmpty ||
            nobarBerubah) {
          _beriTahu();
        }
      } catch (e) {
        if (generasi != _generasi || room?.id != id) return;
        final status = e is AppFailure ? e.status : null;
        if (status == 403 || status == 404 || status == 409) {
          // Diputuskan poll (gabung lagi / keluar), jangan ghost room.
          unawaited(pollSekali());
        }
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }
  }

  void _prune() {
    if (emoteAktif.isEmpty) return;
    final kini = _sekarang().millisecondsSinceEpoch;
    final sisa = emoteAktif.where((e) => kini - e.diterimaMs < 1650).toList();
    if (sisa.length != emoteAktif.length) {
      emoteAktif = sisa;
      _beriTahu();
    }
  }

  /* ------------------------------------------------------------ terapkan */

  void _terapkanRoom(KyroomRoom baru) {
    final lama = room;
    if (lama == null || lama.id != baru.id) return;
    final KyroomRoom hasil;
    if (baru.nobarRev < _revisiNobarTerakhir) {
      // Abaikan state nobar basi dari poll lama; anggota/host tetap segar.
      hasil = baru.copyWith(
        nobar: lama.nobar,
        hapusNobar: lama.nobar == null,
        nobarRev: lama.nobarRev,
      );
    } else {
      _revisiNobarTerakhir = baru.nobarRev;
      hasil = baru;
    }
    final pegangLama = lama.sayaPengendali;
    room = hasil;
    if (baru.emoteN > _nomorEmoteTerakhir) _nomorEmoteTerakhir = baru.emoteN;
    if (baru.chatN > _nomorChatTerakhir) _nomorChatTerakhir = baru.chatN;
    if (baru.chat.isNotEmpty) {
      _gabungkanChat(baru.chat, hitungBelumDibaca: true);
    }
    // Host berpindah ke saya: mode suara saja (khusus penonton) dilepas.
    if (!lama.sayaHost && hasil.sayaHost) {
      modeSuaraSaja = false;
      _toast('You are now the host.');
    }
    _terapkanSinyal(
      hasil.nobar,
      pegangBaru: !pegangLama && hasil.sayaPengendali,
    );
    _perbaruiLayanan();
  }

  /// Pembaruan dari aksi sendiri (aksi host/layar/nobar/chat).
  void perbarui(KyroomRoom baru) {
    if (room?.id == baru.id) {
      _terapkanRoom(baru);
      _beriTahu();
    }
  }

  void _perbaruiNobarInstan(KyroomNobar? nobar, int rev) {
    final kini = room;
    if (kini == null || rev <= _revisiNobarTerakhir) return;
    _revisiNobarTerakhir = rev;
    room = kini.copyWith(
      nobar: nobar,
      hapusNobar: nobar == null,
      nobarRev: rev,
    );
    _terapkanSinyal(nobar);
  }

  /// Terapkan sinyal nobar terbaru ke pemutar lokal.
  void _terapkanSinyal(KyroomNobar? nobar, {bool pegangBaru = false}) {
    final lama = sinyal;
    // Sinyal identik dari poll/lapor layar: pertahankan waktu terima lama,
    // kalau tidak posisi basi (heartbeat 8 dtk) terlihat seperti drift dan
    // penonton dilompatkan mundur.
    final sama =
        lama != null &&
        nobar != null &&
        lama.data.eps == nobar.eps &&
        lama.data.posisi == nobar.posisi &&
        lama.data.main == nobar.main &&
        lama.data.speed == nobar.speed;
    sinyal = sama ? lama : _sinyalDari(nobar);
    if (nobar == null || nobar.eps.isEmpty) {
      _lepasPemutar();
      return;
    }
    _sinkronPemutarSolo();
    if (lama?.data.eps != nobar.eps) {
      _selesaiDitangani = false;
      unawaited(gateway.finishWatchSession(pindahEpisode: true));
      unawaited(_pastikanPemutar());
      return;
    }
    final p = pemutar;
    if (p == null) {
      unawaited(_pastikanPemutar());
      return;
    }
    if (sayaPengendali && !pegangBaru) return;
    final target = sinyal!.posisiKiniMs(_sekarang());
    final perintah =
        pegangBaru ||
        lama == null ||
        lama.data.main != nobar.main ||
        lama.data.speed != nobar.speed ||
        (target - lama.posisiKiniMs(_sekarang())).abs() > lompatanMs;
    unawaited(p.setSpeed(nobar.speed));
    if (diAplikasi && !modeSuaraSaja) {
      inginMain = nobar.main;
      unawaited(nobar.main ? p.play() : p.pause());
    }
    if (perintah &&
        p.initialized &&
        (p.position.inMilliseconds - target).abs() > toleransiPerintahMs) {
      unawaited(p.seekTo(Duration(milliseconds: target)));
      _koreksiTerakhir = _sekarang();
    }
  }

  void _tambahkanEmote(List<KyroomEmote> baru) {
    final sudah = emoteAktif.map((e) => e.emote.n).toSet();
    final kini = _sekarang().millisecondsSinceEpoch;
    final tambah = baru
        .where((e) => !sudah.contains(e.n))
        .map((e) => EmoteAktifKyroom(e, kini));
    final gabung = [...emoteAktif, ...tambah];
    emoteAktif = gabung.length > 20
        ? gabung.sublist(gabung.length - 20)
        : gabung;
  }

  void _gabungkanChat(
    List<KyroomMessage> baru, {
    required bool hitungBelumDibaca,
  }) {
    final sudah = pesanChat.map((p) => p.n).toSet();
    final unik = baru.where((p) => !sudah.contains(p.n)).toList();
    if (unik.isEmpty) return;
    final gabung = [...pesanChat, ...unik]..sort((a, b) => a.n.compareTo(b.n));
    pesanChat = gabung.length > 80
        ? gabung.sublist(gabung.length - 80)
        : gabung;
    if (hitungBelumDibaca && !chatTerbuka) {
      final dariOrang = unik.where((p) => !p.saya).length;
      if (dariOrang > 0) {
        belumDibaca = math.min(99, belumDibaca + dariOrang);
      }
    }
  }

  /* --------------------------------------------------------------- layanan */

  void _perbaruiLayanan() {
    final judul = room?.nama ?? 'Kyroom';
    if (_judulLayanan == judul) return;
    _judulLayanan = judul;
    unawaited(suara?.mulaiLayanan(judul));
  }

  /// Halaman room dibuka/ditinggalkan; dikirim berurutan supaya status
  /// terakhir yang menang (pengendali nobar bergantung ini).
  void laporLayar(bool aktif) {
    _diLayar = aktif;
    final id = room?.id;
    if (id == null) return;
    _antreLayar = _antreLayar.then((_) async {
      if (room?.id != id) return;
      try {
        perbarui(await gateway.layar(id, aktif));
      } catch (_) {}
    });
  }

  /* ------------------------------------------------------------------ mic */

  /// Tombol Mic: dibisukan host = tidak bereaksi. Niat mic disimpan
  /// terpisah dari siaran aktual supaya unmute host melanjutkan siaran.
  Future<void> aturMic(bool hidup) async {
    if (dibisukan) return;
    micDiminta = hidup;
    _perbaruiLayanan();
    _terapkanMic();
    _beriTahu();
  }

  void _terapkanMic() {
    final id = room?.id;
    final s = suara;
    if (id == null || s == null) return;
    final hidup = micDiminta && !dibisukan;
    _antreMic = _antreMic.then((_) async {
      if (room?.id != id) return;
      if (hidup) {
        final ok = await s.aturMic(true);
        if (!ok) {
          micDiminta = false;
          _beriTahu();
          return;
        }
        // Jenis layanan microphone dinyalakan ulang selagi terlihat.
        _judulLayanan = null;
        _perbaruiLayanan();
      } else {
        await s.aturMic(false);
      }
      try {
        await gateway.mic(id, !hidup);
      } catch (_) {}
      _beriTahu();
    });
  }

  Future<void> aturPengeras(bool keras) async {
    await suara?.aturPengeras(keras);
    _beriTahu();
  }

  void aturTuli(bool tuli) {
    suara?.aturTuli(tuli);
    _beriTahu();
  }

  void aturSenyap(String id, bool senyap) {
    suara?.aturSenyap(id, senyap);
    _beriTahu();
  }

  /* ------------------------------------------------------------ interaksi */

  Future<void> lemparEmote(String ke, String kode) async {
    final r = room;
    final sayaId = r?.sayaId;
    if (r == null || sayaId == null) return;
    _tambahkanEmote([
      KyroomEmote(n: _idLokalEmote--, dari: sayaId, ke: ke, kode: kode),
    ]);
    _beriTahu();
    await gateway.emote(r.id, ke, kode);
  }

  Future<void> kirimChat(String teks) async {
    final id = room?.id;
    if (id == null) return;
    final p = await gateway.chat(id, teks);
    if (p.n > _nomorChatTerakhir) _nomorChatTerakhir = p.n;
    _gabungkanChat([p], hitungBelumDibaca: false);
    _beriTahu();
  }

  Future<void> aksiHost(String target, String aksi) async {
    final id = room?.id;
    if (id == null) return;
    perbarui(await gateway.aksi(id, target, aksi));
  }

  /* ---------------------------------------------------------------- nobar */

  /// Pemutar solo tidak boleh bersuara selagi nobar: host menutupnya,
  /// penonton menjedanya (port `DisposableEffect` PanelNobar Kotlin).
  void _sinkronPemutarSolo() {
    if (room?.nobar == null) return;
    final solo = MiniPlayerSession.instance;
    if (sayaHost) {
      if (solo.controller != null) unawaited(solo.clear());
    } else {
      solo.controller?.pause();
    }
  }

  void _lepasPemutar() {
    final p = pemutar;
    if (p == null && videoNobar == null) return;
    _simpanRiwayat();
    pemutar = null;
    _epsPemutar = null;
    videoNobar = null;
    streamNobar = null;
    detailNobar = null;
    galatNobar = null;
    memuatNobar = false;
    inginMain = false;
    modeSuaraSaja = false;
    if (p != null) unawaited(p.dispose());
    unawaited(gateway.finishWatchSession(pemutarTertutup: true));
  }

  /// Pastikan pemutar sesi memutar episode nobar terkini. Sumber yang
  /// sudah diambil dipakai ulang supaya membuka lagi tidak memuat awal.
  Future<void> _pastikanPemutar() {
    final nobar = room?.nobar;
    if (nobar == null || nobar.eps.isEmpty || modeSuaraSaja) {
      return Future<void>.value();
    }
    if (pemutar != null && _epsPemutar == nobar.eps) {
      return Future<void>.value();
    }
    // Satu muatan per episode: panggilan bersamaan (mulai + lapor layar
    // + poll) tidak boleh membuat dua pemutar lalu membuang yang hidup.
    final berjalan = _muatBerjalan;
    if (berjalan != null && _epsDimuat == nobar.eps) return berjalan;
    _epsDimuat = nobar.eps;
    final muat = _muatPemutar(nobar.eps);
    _muatBerjalan = muat;
    return muat.whenComplete(() {
      if (identical(_muatBerjalan, muat)) {
        _muatBerjalan = null;
        _epsDimuat = null;
      }
    });
  }

  Future<void> _muatPemutar(String epsDiminta) async {
    final nobar = room?.nobar;
    if (nobar == null || nobar.eps != epsDiminta) return;
    final generasi = ++_generasiMuat;
    final eps = nobar.eps;
    memuatNobar = true;
    galatNobar = null;
    _beriTahu();
    try {
      EpisodeVideo video;
      VideoStream? stream;
      if (videoNobar != null && _epsPemutar == eps && streamNobar != null) {
        video = videoNobar!;
        stream = streamNobar;
      } else {
        var data = await gateway.episode(eps);
        // Audio pilihan host (Sub/Dub) diterapkan sejak nobar dibuka;
        // stream server audio itu diambil lewat `?server=` bila belum
        // ikut di response awal.
        final audio = gateway.audioPilihan;
        if (data.availableAudio.contains(audio)) {
          final serverAudio = data.serverUntukAudio(audio);
          if (serverAudio == null || serverAudio.streams.isEmpty) {
            try {
              final segar = await gateway.episode(
                eps,
                server: serverAudio?.nomor ?? (audio == 'dub' ? offsetDub + 1 : 1),
              );
              if (segar.streams.isNotEmpty) {
                data = segar.denganServerDari(data);
              }
            } catch (_) {
              // Jatuh ke audio yang tersedia.
            }
          }
        }
        if (generasi != _generasiMuat || room?.nobar?.eps != eps) return;
        final hasil = pilihEpisodeServer(
          data,
          gateway.quality,
          gateway.serverUtama,
          audio: audio,
        );
        video = hasil.$1;
        stream = hasil.$2 ?? video.streams.firstOrNull;
        serverNobar = video.selectedServer;
      }
      if (generasi != _generasiMuat || room?.nobar?.eps != eps) return;
      if (stream == null) {
        throw const AppFailure('No video for this episode.');
      }
      final baru = await _pembuatPemutar(stream, video);
      if (generasi != _generasiMuat || room?.nobar?.eps != eps) {
        await baru.dispose();
        return;
      }
      final lama = pemutar;
      pemutar = baru;
      _epsPemutar = eps;
      videoNobar = video;
      streamNobar = stream;
      memuatNobar = false;
      if (lama != null) unawaited(lama.dispose());
      final s = sinyal;
      if (s != null) {
        await baru.setSpeed(s.data.speed);
        await baru.seekTo(Duration(milliseconds: s.posisiKiniMs(_sekarang())));
        inginMain = s.data.main && diAplikasi && !modeSuaraSaja;
        if (inginMain) {
          await baru.play();
        } else {
          await baru.pause();
        }
      }
      unawaited(_muatDetail(eps, nobar.animeSlug));
      _beriTahu();
    } catch (e) {
      if (generasi == _generasiMuat && room?.nobar?.eps == eps) {
        memuatNobar = false;
        galatNobar = friendlyError(e);
        _beriTahu();
      }
    }
  }

  Future<void> _muatDetail(String eps, String animeSlug) async {
    final slug = animeSlug.isNotEmpty
        ? animeSlug
        : (videoNobar?.animeSlug ?? '');
    if (slug.isEmpty || detailNobar?.anime.slug == slug) return;
    try {
      final d = await gateway.detail(slug);
      if (room?.nobar?.eps == eps) {
        detailNobar = d;
        _beriTahu();
      }
    } catch (_) {
      // Daftar episode saja yang tidak tampil.
    }
  }

  /// Ganti server/kualitas lokal (tidak mengubah sinyal room).
  /// Pemutar lama tetap jalan sampai sumber baru siap; bila gagal, tidak ada
  /// yang berubah dan hasilnya false.
  Future<bool> gantiSumber({int? server, VideoStream? stream}) async {
    final video = videoNobar;
    final eps = room?.nobar?.eps;
    if (video == null || eps == null || memuatNobar) return true;
    if (server == null && stream == null && streamNobar == null) return true;
    final generasi = ++_generasiMuat;
    bool basi() => generasi != _generasiMuat || room?.nobar?.eps != eps;
    memuatNobar = true;
    _beriTahu();
    NobarPlayer? baru;
    try {
      var videoBaru = video;
      var st = stream;
      if (server != null) {
        var entri = video.servers
            .where((sv) => sv.nomor == server)
            .firstOrNull;
        if (entri == null || entri.streams.isEmpty) {
          // Stream server itu (mis. dub server 3) baru dikirim setelah
          // dipilih lewat `?server=`; daftar server lama tetap digabung.
          final segar = await gateway.episode(eps, server: server);
          if (basi()) return true;
          videoBaru = segar.denganServerDari(video);
          entri = videoBaru.servers
              .where((sv) => sv.nomor == server)
              .firstOrNull;
          if (entri == null || entri.streams.isEmpty) {
            throw const AppFailure('Stream server ini belum tersedia.');
          }
        }
        videoBaru = videoBaru.withServer(server);
        st ??=
            pilihStreamUntukKualitas(videoBaru.streams, gateway.quality) ??
            videoBaru.streams.firstOrNull;
      }
      st ??= streamNobar;
      if (st == null) throw const AppFailure('No video for this episode.');
      baru = await _pembuatPemutar(st, videoBaru);
      if (basi()) {
        await baru.dispose();
        return true;
      }
      final lama = pemutar;
      await baru.setSpeed(room?.nobar?.speed ?? 1);
      await baru.seekTo(lama?.position ?? Duration.zero);
      if (basi()) {
        await baru.dispose();
        return true;
      }
      if (server != null) serverNobar = server;
      videoNobar = videoBaru;
      streamNobar = st;
      pemutar = baru;
      memuatNobar = false;
      if (lama != null) unawaited(lama.dispose());
      if (inginMain && diAplikasi) await baru.play();
      _beriTahu();
      return true;
    } catch (_) {
      if (baru != null && !identical(baru, pemutar)) {
        unawaited(baru.dispose());
      }
      if (!basi()) {
        memuatNobar = false;
        _beriTahu();
      }
      return false;
    }
  }

  void cobaLagiNobar() {
    galatNobar = null;
    final lama = pemutar;
    pemutar = null;
    _epsPemutar = null;
    videoNobar = null;
    streamNobar = null;
    if (lama != null) unawaited(lama.dispose());
    unawaited(_pastikanPemutar());
  }

  /// Kirim sinyal nobar (hanya pengendali; server yang menegakkan).
  Future<void> kirimNobar({
    required String eps,
    required String judul,
    required String animeSlug,
    required int posisiMs,
    required bool main,
    required double speed,
  }) async {
    final r = room;
    if (r == null) return;
    // Optimistik lokal supaya kontrol terasa instan (persis Kotlin).
    final lama = r.nobar;
    room = r.copyWith(
      nobar: eps.isEmpty
          ? null
          : (lama ??
                    KyroomNobar(
                      eps: eps,
                      judul: judul,
                      animeSlug: animeSlug,
                      posisi: posisiMs / 1000,
                      main: main,
                      speed: speed,
                      rev: r.nobarRev,
                    ))
                .copyWith(
                  eps: eps,
                  judul: judul,
                  animeSlug: animeSlug,
                  posisi: posisiMs / 1000,
                  main: main,
                  speed: speed,
                ),
      hapusNobar: eps.isEmpty,
    );
    _terapkanSinyal(room!.nobar);
    _beriTahu();
    try {
      perbarui(
        await gateway.nobar(
          r.id,
          eps: eps,
          judul: judul,
          posisiMs: posisiMs,
          main: main,
          speed: speed,
          animeSlug: animeSlug,
        ),
      );
    } catch (e) {
      _toast(friendlyError(e));
      _beriTahu();
      unawaited(pollSekali());
    }
  }

  void _kirimDariPemutar({int? posisiMs, bool? main, double? speed}) {
    final nobar = room?.nobar;
    final p = pemutar;
    if (nobar == null || p == null || !sayaPengendali) return;
    unawaited(
      kirimNobar(
        eps: nobar.eps,
        judul: nobar.judul,
        animeSlug: nobar.animeSlug,
        posisiMs: posisiMs ?? p.position.inMilliseconds,
        main: main ?? inginMain,
        speed: speed ?? nobar.speed,
      ),
    );
  }

  /// Putar/jeda dari panel/mini/PiP (hanya pemegang kendali).
  void togglePutarNobar() {
    final p = pemutar;
    if (p == null || !sayaPengendali) return;
    final main = !inginMain;
    inginMain = main;
    if (main) _selesaiDitangani = false;
    unawaited(main ? p.play() : p.pause());
    if (!main) _simpanRiwayat();
    _kirimDariPemutar(main: main);
    _beriTahu();
  }

  void cariNobar(int posisiMs) {
    final p = pemutar;
    if (p == null || !sayaPengendali) return;
    final target = posisiMs.clamp(0, p.duration.inMilliseconds);
    unawaited(p.seekTo(Duration(milliseconds: target)));
    _selesaiDitangani = false;
    _kirimDariPemutar(posisiMs: target);
  }

  void aturKecepatanNobar(double speed) {
    if (!sayaPengendali) return;
    unawaited(pemutar?.setSpeed(speed));
    _kirimDariPemutar(speed: speed);
  }

  List<Episode> get daftarEpisode => detailNobar?.episodes ?? const [];

  Episode? episodeTetangga(int arah) {
    final eps = room?.nobar?.eps;
    final daftar = daftarEpisode;
    final i = daftar.indexWhere((e) => e.slug == eps);
    final n = i + arah;
    return i < 0 || n < 0 || n >= daftar.length ? null : daftar[n];
  }

  void pindahEpisode(Episode e) {
    final nobar = room?.nobar;
    if (nobar == null || !sayaPengendali) return;
    final seri = detailNobar?.anime.title ?? nobar.judul.split(' - Ep ').first;
    unawaited(
      kirimNobar(
        eps: e.slug,
        judul: '$seri - Ep ${e.label}',
        animeSlug: detailNobar?.anime.slug ?? nobar.animeSlug,
        posisiMs: 0,
        main: true,
        speed: nobar.speed,
      ),
    );
  }

  void hentikanNobar() {
    if (!sayaHost) return;
    unawaited(
      kirimNobar(
        eps: '',
        judul: '',
        animeSlug: '',
        posisiMs: 0,
        main: false,
        speed: 1,
      ),
    );
  }

  /* ------------------------------------------------------------ detak sesi */

  /// Detak 250 ms: ducking volume saat teman bicara, sinkron drift/
  /// heartbeat, XP per detik putar nyata, riwayat tiap 5 detik, selesai.
  void _detak() {
    final p = pemutar;
    final r = room;
    final nobar = r?.nobar;
    if (p == null || r == null || nobar == null || modeSuaraSaja) return;
    _tick++;

    // Ducking: video mengecil saat teman bicara, kembali pelan-pelan.
    final adaSuara = (suara?.adaYangBicara ?? false) && !(suara?.tuli ?? false);
    if (adaSuara) {
      if (p.volume > 0.31) unawaited(p.setVolume(0.3));
    } else if (p.volume < 1) {
      unawaited(p.setVolume(math.min(1, p.volume + 0.12)));
    }

    if (!diAplikasi || !p.initialized) return;

    // XP: 1 detik per detik video benar-benar diputar.
    if (p.playing && _tick % 4 == 0) gateway.recordWatchSeconds(1);
    // Riwayat lanjut-tonton tiap 5 detik selagi diputar.
    if (p.playing && _tick % 20 == 0) _simpanRiwayat();

    // Selesai: pengendali lanjut episode berikut / jeda di akhir.
    final habis =
        p.duration > Duration.zero &&
        p.position >= p.duration - const Duration(milliseconds: 500);
    if (habis && !_selesaiDitangani) {
      _selesaiDitangani = true;
      _simpanRiwayat();
      unawaited(gateway.finishWatchSession(pindahEpisode: true));
      if (sayaPengendali) {
        final lanjut = episodeTetangga(1);
        if (lanjut != null) {
          pindahEpisode(lanjut);
        } else {
          inginMain = false;
          _kirimDariPemutar(main: false);
        }
      }
      return;
    }

    if (_tick % 4 != 0) return; // sinkron ~1 detik
    if (sayaPengendali) {
      if (p.playing && (_tick ~/ 4) % 8 == 0) {
        _kirimDariPemutar(main: true);
      }
    } else {
      final s = sinyal;
      if (s == null) return;
      unawaited(p.setSpeed(nobar.speed));
      if (inginMain != nobar.main) {
        inginMain = nobar.main;
        unawaited(nobar.main ? p.play() : p.pause());
      }
      final target = s.posisiKiniMs(_sekarang());
      if ((p.position.inMilliseconds - target).abs() > toleransiDriftMs &&
          _sekarang().difference(_koreksiTerakhir) >
              const Duration(seconds: 10)) {
        unawaited(p.seekTo(Duration(milliseconds: target)));
        _koreksiTerakhir = _sekarang();
      }
    }
  }

  void _simpanRiwayat() {
    final p = pemutar;
    final nobar = room?.nobar;
    if (p == null || nobar == null || !p.initialized) return;
    if (p.duration.inMilliseconds <= 0) return;
    final detail = detailNobar;
    final video = videoNobar;
    final seri = nobar.judul.split(' - Ep ').first;
    unawaited(
      gateway.saveProgress(
        WatchEntry(
          animeSlug: detail?.anime.slug ?? nobar.animeSlug,
          animeTitle: detail?.anime.title ?? video?.animeTitle ?? seri,
          poster: detail?.anime.poster ?? '',
          episodeSlug: nobar.eps,
          episodeTitle:
              'Episode ${video?.episode ?? nobar.judul.split(' - Ep ').last}',
          positionMs: p.position.inMilliseconds,
          durationMs: p.duration.inMilliseconds,
          updatedAt: _sekarang().millisecondsSinceEpoch,
        ),
      ),
    );
  }
}
