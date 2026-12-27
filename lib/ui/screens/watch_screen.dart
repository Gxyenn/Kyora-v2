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

/// Pesan HLS terenkripsi, gaya Kotlin (`HlsUnduh.kt`: "Video ini
/// terenkripsi, tidak bisa diunduh") disesuaikan untuk pemutaran.
const String pesanHlsTerenkripsi =
    'Video ini terenkripsi dan tidak bisa diputar.';

/// Clamp posisi lanjut persis Kotlin: `coerceIn(0, duration - 1000)`, dan
/// seek hanya bila hasil > 1 detik (di bawah itu mulai dari awal).
Duration clampResumePlayer(Duration posisi, Duration durasi) {
  if (durasi <= Duration.zero) return posisi;
  final maks = durasi - const Duration(seconds: 1);
  var target = posisi;
  if (target > maks) target = maks;
  if (target <= const Duration(seconds: 1)) return Duration.zero;
  return target;
}

enum KelasErrorPlayer {
  jaringan,
  http,
  dekoder,
  parsing,
  posisiLuarRentang,
  lain,
}

class HasilKlasifikasiError {
  const HasilKlasifikasiError(this.kelas, this.pesan, {this.kodeHttp});
  final KelasErrorPlayer kelas;
  final String pesan;
  final int? kodeHttp;
}

/// Klasifikasi error tengah putar meniru `describePlayerError` Kotlin.
/// `video_player` hanya memberi `errorDescription` teks (bukan errorCode
/// ExoPlayer), jadi kelas ditebak dari kata kunci/nama kode di teks itu;
/// pesan yang ditampilkan persis teks Kotlin.
HasilKlasifikasiError klasifikasiErrorPlayer(String? deskripsi) {
  final d = (deskripsi ?? '').toLowerCase();
  bool ada(List<String> kunci) => kunci.any(d.contains);
  if (ada([
    'read position out of range',
    'positionoutofrange',
    'error_code_io_read_position_out_of_range',
  ])) {
    return const HasilKlasifikasiError(
      KelasErrorPlayer.posisiLuarRentang,
      'Koneksi ke server video terputus atau terlalu lambat.',
    );
  }
  final kode = RegExp(
    r'(?:response code|http)[: ]+(\d{3})',
  ).firstMatch(d)?.group(1);
  if (kode != null ||
      ada([
        'invalidresponsecode',
        'bad http status',
        'error_code_io_bad_http_status',
        'file not found',
        'filenotfound',
        'invalid http content type',
        'error_code_io_invalid_http_content_type',
        'error_code_io_file_not_found',
      ])) {
    return HasilKlasifikasiError(
      KelasErrorPlayer.http,
      'Server video menolak permintaan berkas ini'
      '${kode == null ? '.' : ' (HTTP $kode).'}',
      kodeHttp: kode == null ? null : int.tryParse(kode),
    );
  }
  if (ada([
    'decoder',
    'decoding',
    'mediacodec',
    'error_code_decoder',
    'error_code_decoding',
  ])) {
    return const HasilKlasifikasiError(
      KelasErrorPlayer.dekoder,
      'Format video ini tidak didukung oleh perangkat.',
    );
  }
  if (ada([
    'parser',
    'parsing',
    'malformed',
    'unrecognizedinputformat',
    'error_code_parsing',
  ])) {
    return const HasilKlasifikasiError(
      KelasErrorPlayer.parsing,
      'Berkas video rusak atau formatnya tidak dikenal.',
    );
  }
  if (ada([
    'network',
    'connection',
    'timeout',
    'timed out',
    'unknownhost',
    'unable to connect',
    'socket',
    'source error',
    'error_code_io',
  ])) {
    return const HasilKlasifikasiError(
      KelasErrorPlayer.jaringan,
      'Koneksi ke server video terputus atau terlalu lambat.',
    );
  }
  final ringkas = (deskripsi ?? '').trim().split('\n').first.trim();
  return HasilKlasifikasiError(
    KelasErrorPlayer.lain,
    ringkas.isEmpty
        ? 'Terjadi kesalahan saat memuat video.'
        : 'Terjadi kesalahan saat memuat video '
              '(${ringkas.length > 80 ? '${ringkas.substring(0, 80)}…' : ringkas}).',
  );
}

/// True bila playlist HLS menyatakan enkripsi: `#EXT-X-KEY` (atau
/// `#EXT-X-SESSION-KEY`) dengan METHOD selain NONE. Sama seperti penolakan
/// unduhan Kotlin; tidak ada dekripsi di sini.
bool playlistHlsTerenkripsi(String isi) {
  for (final baris in isi.split('\n')) {
    final b = baris.trim();
    if (!b.startsWith('#EXT-X-KEY') && !b.startsWith('#EXT-X-SESSION-KEY')) {
      continue;
    }
    final m = RegExp(
      r'METHOD="?([^",]+)"?',
      caseSensitive: false,
    ).firstMatch(b);
    if (m != null && m.group(1)!.trim().toUpperCase() != 'NONE') return true;
  }
  return false;
}

/// Fraksi ter-buffer (ujung rentang terjauh / durasi), untuk bilah buffered
/// seekbar seperti `bufferedFraction` Kotlin.
double fraksiBuffered(Iterable<DurationRange> buffered, Duration durasi) {
  if (durasi.inMilliseconds <= 0) return 0;
  var ujung = 0;
  for (final r in buffered) {
    if (r.end.inMilliseconds > ujung) ujung = r.end.inMilliseconds;
  }
  return (ujung / durasi.inMilliseconds).clamp(0.0, 1.0);
}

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
  bool _recovering = false;
  // Pemulihan error per episode, cermin flag Kotlin (remember(mediaId)):
  // muat ulang segar sekali saat HTTP ditolak, lalu coba resolusi lain.
  bool _sudahMuatUlangSegar = false, _pemulihanLanjutan = false;
  final Set<String> _urlDicoba = {};
  String? _catatanPemulihan;
  Timer? _catatanTimer;
  // Tahan lama: true = sisi kanan (maju 2x), false = kiri (mundur 2x).
  bool? _tahanMaju;
  Timer? _tahanTimer;
  bool _tahanDuluMain = false;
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

  // Lewati intro/outro dihapus dari UI, sama seperti Kotlin
  // (`skipTimes = SkipTimes()`, `skipAktif = false`): datanya kerap tidak
  // akurat. Sampel seek untuk belajar jendela intro tetap dikirim.

  // Picture-in-Picture: keadaan popup, coach sekali tampil
  // (`pip_coach_seen`, kunci yang sama dengan Kotlin), dan niat memutar
  // pengguna untuk persenjataan auto-enter saat Home ditekan.
  bool _inPip = false;
  bool _pipDidukung = false;
  bool _inginMain = true;
  bool _janganAutoEnter = false;
  DateTime? _pipAkanMasukAt;
  String? _tandaSinkronPlatform;

  // Gestur kecerahan / volume.
  double _brightness = 0.5, _volume = 1;
  bool _brightnessChanged = false;
  bool _dragLeft = false;
  double _dragBaseBrightness = 0.5, _dragBaseVolume = 1, _dragAccumY = 0;
  int _sesiDrag = 0;
  int _urutanVolume = 0;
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
      _inginMain = _player!.value.isPlaying;
      _player!.addListener(_tick);
      _scheduleHide();
    } else {
      if (session.controller != null) unawaited(session.clear());
      _loadEpisode();
    }
    // Simpan progres tiap 5 detik saat bermain, sama seperti ticker Kotlin.
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_player?.value.isPlaying == true) unawaited(_persist());
    });
    SystemControls.getBrightness().then((value) {
      if (mounted) _brightness = value;
    });
    SystemControls.getVolume().then((value) {
      if (mounted) _volume = value;
    });
    // Event PiP dari native: mode masuk/keluar, aksi panel popup, dan
    // isyarat akan masuk popup (Home ditekan selagi auto-enter bersenjata).
    SystemControls.pasangHandlerPip(
      onModeChanged: _tanganiModePip,
      onAction: _tanganiAksiPip,
      onWillEnter: () => _pipAkanMasukAt = DateTime.now(),
    );
    unawaited(
      SystemControls.isPipSupported().then((didukung) {
        if (mounted) _pipDidukung = didukung;
      }),
    );
    unawaited(
      SystemControls.isInPip().then((diPip) {
        if (mounted && diPip && !_inPip) _tanganiModePip(true);
      }),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sinkronPlatform();
    });
  }

  /// Masuk/keluar PiP dari native. Masuk popup TIDAK menjeda video:
  /// kontrol disembunyikan dan gestur dimatikan (persis Kotlin), keluar
  /// popup kontrol tampil lagi.
  void _tanganiModePip(bool diPip) {
    if (!mounted || _disposed) return;
    _pipAkanMasukAt = null;
    setState(() {
      _inPip = diPip;
      _controls = !diPip;
      if (diPip) _hudLabel = null;
    });
    if (diPip) {
      _hideTimer?.cancel();
    } else {
      _scheduleHide();
    }
    _sinkronPlatform(paksa: true);
  }

  /// Aksi panel PiP: putar/jeda dan episode sebelumnya/berikutnya.
  void _tanganiAksiPip(String aksi) {
    if (!mounted || _disposed) return;
    switch (aksi) {
      case 'playPause':
        _togglePlay(tampilkanKontrol: !_inPip);
      case 'next':
        final next = _adjacent(1);
        if (next != null) unawaited(_switchEpisode(next));
      case 'prev':
        final prev = _adjacent(-1);
        if (prev != null) unawaited(_switchEpisode(prev));
    }
    // Ikon putar/jeda di panel harus segera berganti.
    _sinkronPlatform(paksa: true);
  }

  bool get _sedangMasukPip {
    final at = _pipAkanMasukAt;
    return _inPip ||
        (at != null &&
            DateTime.now().difference(at) < const Duration(seconds: 3));
  }

  /// Sinkronkan wakelock + keadaan PiP (auto-enter, RemoteAction, rasio
  /// aspek video) ke native. Hanya mengirim saat ada yang berubah.
  void _sinkronPlatform({bool paksa = false}) {
    if (_disposed) return;
    final value = _player?.value;
    final terinisialisasi = value?.isInitialized ?? false;
    final adaError = _error != null || (value?.hasError ?? false);
    final selesai = value?.isCompleted ?? false;
    final main = value?.isPlaying ?? false;
    final ukuran = value?.size;
    final (rasioW, rasioH) = rasioPip(ukuran?.width ?? 16, ukuran?.height ?? 9);
    final autoEnter =
        !_janganAutoEnter &&
        bolehAutoEnterPip(
          inginMain: _inginMain,
          terinisialisasi: terinisialisasi,
          adaError: adaError,
          selesai: selesai,
        );
    final keepOn = perluKeepScreenOn(
      terinisialisasi: terinisialisasi,
      adaError: adaError,
    );
    final tanda =
        '$autoEnter|$main|${_adjacent(1) != null}|${_adjacent(-1) != null}'
        '|$rasioW:$rasioH|$keepOn';
    if (!paksa && tanda == _tandaSinkronPlatform) return;
    _tandaSinkronPlatform = tanda;
    unawaited(SystemControls.setKeepScreenOn(keepOn));
    unawaited(
      SystemControls.setPipState(
        autoEnter: autoEnter,
        isPlaying: main,
        hasNext: _adjacent(1) != null,
        hasPrev: _adjacent(-1) != null,
        aspectWidth: rasioW,
        aspectHeight: rasioH,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _janganAutoEnter = false;
      _pipAkanMasukAt = null;
      _sinkronPlatform(paksa: true);
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_persist());
      // Masuk PiP memicu inactive/paused juga, padahal jendela video
      // masih terlihat: jangan jeda. Urutan callback mode PiP vs
      // lifecycle tidak dijamin, jadi tanyakan langsung ke native.
      if (_sedangMasukPip) return;
      unawaited(
        SystemControls.isInPip().then((diPip) {
          if (diPip || _sedangMasukPip || _disposed) return;
          _inginMain = false;
          _player?.pause();
          _sinkronPlatform(paksa: true);
        }),
      );
    }
  }

  /// Tombol PiP ditekan: coach sekali tampil dulu, fallback bila
  /// perangkat tak mendukung, selain itu langsung masuk popup
  /// (meniru `onPipClick` Kotlin).
  Future<void> _ketukPip() async {
    // Keadaan dukungan bisa saja belum termuat dari initState.
    if (!_pipDidukung) {
      _pipDidukung = await SystemControls.isPipSupported();
      if (!mounted) return;
    }
    final coachSudahTampil =
        _app.preferences.getBool('pip_coach_seen') ?? false;
    switch (putuskanKetukPip(
      didukung: _pipDidukung,
      coachSudahTampil: coachSudahTampil,
    )) {
      case KeputusanPip.fallback:
        await _tampilFallbackPip();
      case KeputusanPip.coach:
        await _tampilCoachPip();
      case KeputusanPip.masuk:
        await _masukPip();
    }
  }

  Future<void> _masukPip() async {
    final value = _player?.value;
    final (rasioW, rasioH) = rasioPip(
      value?.size.width ?? 16,
      value?.size.height ?? 9,
    );
    // Tandai sebelum meminta: lifecycle inactive yang menyusul tidak
    // boleh menjeda video yang sedang masuk popup.
    _pipAkanMasukAt = DateTime.now();
    final masuk = await SystemControls.enterPip(
      isPlaying: value?.isPlaying ?? false,
      hasNext: _adjacent(1) != null,
      hasPrev: _adjacent(-1) != null,
      aspectWidth: rasioW,
      aspectHeight: rasioH,
    );
    if (!mounted) return;
    if (!masuk) {
      _pipAkanMasukAt = null;
      // Sistem menolak masuk: tawarkan jalan lain, jangan pesan buntu.
      await _tampilFallbackPip();
    }
  }

  /// Penjelasan sekali tampil sebelum pertama kali masuk mode popup.
  Future<void> _tampilCoachPip() async {
    final lanjut = await showKyoraDialog<bool>(
      context,
      judul: 'Mode popup (PiP)',
      isi:
          'Video akan mengecil jadi jendela melayang, jadi kamu tetap '
          'bisa menonton sambil membuka aplikasi lain. Ketuk jendelanya '
          'untuk putar/jeda atau pindah episode, dan ketuk lagi untuk '
          'kembali ke Kyora.',
      labelBatal: 'Nanti',
      labelKonfirmasi: 'Mulai popup',
    );
    if (lanjut != true || !mounted) return;
    await _app.preferences.setBool('pip_coach_seen', true);
    if (!mounted) return;
    // Tunda sebentar sampai dialog benar-benar tertutup; meminta PiP
    // dari dalam klik dialog gagal senyap (catatan Kotlin: 220ms).
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (mounted) await _masukPip();
  }

  /// Perangkat tak mendukung PiP / sistem menolak: tawarkan memutar di
  /// aplikasi lain, sama seperti fallback Kotlin.
  Future<void> _tampilFallbackPip() async {
    final bukaLain = await showKyoraDialog<bool>(
      context,
      judul: 'Popup tidak tersedia',
      isi:
          'Perangkat ini tidak bisa menampilkan video sebagai jendela '
          'melayang. Kamu bisa memutar episode ini di aplikasi pemutar '
          'lain sebagai gantinya.',
      labelBatal: 'Tutup',
      labelKonfirmasi: 'Putar di aplikasi lain',
    );
    if (bukaLain == true && mounted) await _bukaDiAplikasiLain();
  }

  Future<void> _bukaDiAplikasiLain() async {
    final url = _stream?.url ?? '';
    final messenger = ScaffoldMessenger.of(context);
    if (url.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Alamat video belum siap')),
      );
      return;
    }
    // Jangan sampai auto-enter menyergap saat pemilih aplikasi terbuka.
    _janganAutoEnter = true;
    _sinkronPlatform(paksa: true);
    final ok = await SystemControls.openVideoExternal(url);
    if (!ok && mounted) {
      _janganAutoEnter = false;
      _sinkronPlatform(paksa: true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Tidak ada aplikasi pemutar lain yang bisa membuka video ini',
          ),
        ),
      );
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

  /// Pasang controller yang SUDAH siap sebagai pemutar aktif, baru buang
  /// yang lama. Inti swap aman: kegagalan menyiapkan controller baru tidak
  /// pernah menyentuh playback yang sedang jalan.
  void _pasangController({
    required Episode ep,
    required VideoPlayerController controller,
    required EpisodeVideo? video,
    required VideoStream? stream,
    required bool play,
  }) {
    _hentikanTahan();
    final lama = _player;
    final gantiEpisode = ep.slug != _episode.slug;
    _episode = ep;
    _player = controller;
    _video = video;
    _stream = stream;
    _autoTriggered = false;
    if (gantiEpisode) {
      // Flag pemulihan + pilihan subtitle per episode (remember(mediaId)).
      _sudahMuatUlangSegar = false;
      _pemulihanLanjutan = false;
      _urlDicoba.clear();
      _subtitleOff = false;
      _subtitle = null;
    }
    controller.addListener(_tick);
    _tracks = video?.subtitlesFor(stream) ?? const [];
    _selectSubtitleForCurrent();
    if (lama != null && !identical(lama, controller)) {
      lama.removeListener(_tick);
      unawaited(lama.pause());
      unawaited(lama.dispose());
    }
    if (play) unawaited(controller.play());
    _inginMain = play;
    if (mounted) {
      setState(() {
        _loading = false;
        _error = null;
        // Di dalam PiP kontrol tetap sembunyi saat episode berganti.
        _controls = !_inPip;
      });
    }
    if (!_inPip) _scheduleHide();
    _sinkronPlatform(paksa: true);
  }

  Future<void> _loadEpisode({
    Episode? target,
    Duration? resumeOverride,
    bool silent = false,
  }) async {
    final generation = ++_generation;
    final ep = target ?? _episode;
    final lama = _player;
    final lamaHidup =
        lama != null && lama.value.isInitialized && !lama.value.hasError;
    if (mounted) {
      setState(() {
        _loading = true;
        if (!silent) _error = null;
        _controls = true;
      });
    }
    try {
      final offline = DownloadManager.instance.byEpisode(ep.slug);
      if (offline != null &&
          offline.done &&
          offline.filePath.isNotEmpty &&
          await File(offline.filePath).exists()) {
        final resume = resumeOverride ?? _resumeUntuk(ep);
        final hasil = await _siapkanBerkasLokal(
          offline.filePath,
          resume,
          generation,
        );
        if (hasil.controller != null) {
          _pasangController(
            ep: ep,
            controller: hasil.controller!,
            video: null,
            stream: null,
            play: true,
          );
          return;
        }
        if (!mounted || generation != _generation) return;
        // Berkas lokal gagal: lanjut coba stream jaringan seperti sebelumnya.
      }
      final data = await _app.catalog.episode(ep.slug);
      if (!mounted || generation != _generation) return;
      if (data.streams.isEmpty) {
        throw const AppFailure(
          'Stream belum tersedia untuk episode ini. Coba lagi nanti.',
        );
      }
      final picked = pilihEpisodeServer(data, _app.quality, _app.serverUtama);
      final videoBaru = picked.$1;
      final selected = picked.$2 ?? videoBaru.streams.first;
      final resume = resumeOverride ?? _resumeUntuk(ep);
      final ordered = <VideoStream>[
        selected,
        ...videoBaru.streams.where((s) => !identical(s, selected)),
      ];
      var semuaTerenkripsi = true;
      String? deskripsiTerakhir;
      for (final stream in ordered) {
        final hasil = await _siapkanStream(
          videoBaru,
          stream,
          resume,
          generation,
        );
        if (hasil.controller != null) {
          _pasangController(
            ep: ep,
            controller: hasil.controller!,
            video: videoBaru,
            stream: stream,
            play: true,
          );
          return;
        }
        if (!mounted || generation != _generation) return;
        if (!hasil.terenkripsi) semuaTerenkripsi = false;
        deskripsiTerakhir = hasil.deskripsiError ?? deskripsiTerakhir;
      }
      throw AppFailure(
        semuaTerenkripsi
            ? pesanHlsTerenkripsi
            : deskripsiTerakhir != null
            ? klasifikasiErrorPlayer(deskripsiTerakhir).pesan
            : 'Video belum bisa diputar. Ambil ulang tautan video dan coba lagi.',
      );
    } catch (e) {
      if (!mounted || generation != _generation) return;
      if (lamaHidup && ep.slug != _episode.slug) {
        // Gagal pindah episode: playback lama tidak disentuh sama sekali.
        setState(() => _loading = false);
        message(
          context,
          AppFailure('${friendlyError(e)} Tetap di episode ini.'),
        );
      } else {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
        });
      }
      // Error = lucuti auto-enter PiP + wakelock.
      _sinkronPlatform(paksa: true);
    }
  }

  Duration _resumeUntuk(Episode ep) {
    final previous = _app.entryFor(ep.slug);
    return previous != null && !previous.completed
        ? Duration(milliseconds: previous.positionMs)
        : Duration.zero;
  }

  /// Siapkan controller stream baru TANPA memasangnya. Pemanggil yang
  /// memutuskan swap setelah sukses; gagal = controller baru dibuang,
  /// yang lama tetap jalan.
  Future<_HasilSiap> _siapkanStream(
    EpisodeVideo video,
    VideoStream stream,
    Duration position,
    int generation,
  ) async {
    if (stream.isHls &&
        await _hlsTerenkripsi(stream.url, video.headersFor(stream))) {
      return const _HasilSiap.terenkripsi();
    }
    if (!mounted || generation != _generation) return const _HasilSiap.gagal();
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(stream.url),
      formatHint: stream.isHls ? VideoFormat.hls : null,
      httpHeaders: video.headersFor(stream),
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: false,
      ),
    );
    return _siapkanController(controller, position, generation);
  }

  Future<_HasilSiap> _siapkanBerkasLokal(
    String path,
    Duration position,
    int generation,
  ) => _siapkanController(
    VideoPlayerController.file(File(path)),
    position,
    generation,
  );

  Future<_HasilSiap> _siapkanController(
    VideoPlayerController controller,
    Duration position,
    int generation,
  ) async {
    try {
      await controller.initialize().timeout(const Duration(seconds: 35));
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return const _HasilSiap.gagal();
      }
      final target = clampResumePlayer(position, controller.value.duration);
      if (target > Duration.zero) await controller.seekTo(target);
      await controller.setPlaybackSpeed(_speed);
      if (!mounted || generation != _generation) {
        await controller.dispose();
        return const _HasilSiap.gagal();
      }
      return _HasilSiap.siap(controller);
    } catch (_) {
      final deskripsi = controller.value.errorDescription;
      await controller.dispose();
      return _HasilSiap.gagal(deskripsi);
    }
  }

  /// Periksa playlist HLS sebelum diputar: EXT-X-KEY non-NONE ditolak
  /// dengan pesan jelas, bukan dibiarkan gagal sebagai error dekoder.
  /// Playlist master diikuti satu tingkat ke varian pertamanya. Kegagalan
  /// mengambil playlist tidak memblokir pemutaran (biar ExoPlayer yang
  /// memutuskan), hanya enkripsi yang terbukti yang ditolak.
  Future<bool> _hlsTerenkripsi(String url, Map<String, String> headers) async {
    Future<String?> ambil(String u) async {
      try {
        final res = await http
            .get(Uri.parse(u), headers: headers)
            .timeout(const Duration(seconds: 12));
        if (res.statusCode < 200 || res.statusCode >= 300) return null;
        return res.body;
      } catch (_) {
        return null;
      }
    }

    final isi = await ambil(url);
    if (isi == null) return false;
    if (playlistHlsTerenkripsi(isi)) return true;
    if (!isi.contains('#EXT-X-STREAM-INF')) return false;
    for (final baris in isi.split('\n')) {
      final b = baris.trim();
      if (b.isEmpty || b.startsWith('#')) continue;
      final varian = await ambil(Uri.parse(url).resolve(b).toString());
      return varian != null && playlistHlsTerenkripsi(varian);
    }
    return false;
  }

  /// Tombol "Coba Lagi" overlay error: ambil data episode segar (token URL
  /// bisa kedaluwarsa), lanjut dari posisi terakhir, persis Kotlin.
  void _cobaLagi() {
    _urlDicoba.clear();
    _pemulihanLanjutan = false;
    final pos = _player?.value.position ?? Duration.zero;
    unawaited(_loadEpisode(resumeOverride: pos > Duration.zero ? pos : null));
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

  Future<void> _switchToStream(
    VideoStream stream, {
    EpisodeVideo? video,
    bool saveQuality = false,
    int? saveServer,
  }) async {
    if (_loading || _switching || stream.url == _stream?.url) return;
    final videoBaru = video ?? _video;
    if (videoBaru == null) return;
    final lama = _player;
    final position = lama?.value.position ?? Duration.zero;
    final playing = lama?.value.isPlaying ?? true;
    unawaited(_persist());
    final generation = ++_generation;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _controls = true;
      });
    }
    // Controller baru disiapkan di samping yang lama; yang lama tetap
    // memutar sampai yang baru terbukti siap.
    final hasil = await _siapkanStream(videoBaru, stream, position, generation);
    if (!mounted || generation != _generation) {
      await hasil.controller?.dispose();
      return;
    }
    if (hasil.controller == null) {
      // Gagal: playback + posisi lama utuh. Overlay error hanya bila yang
      // lama memang sudah error (tidak ada yang bisa dipertahankan).
      final pesan = hasil.terenkripsi
          ? pesanHlsTerenkripsi
          : 'Kualitas ini belum bisa diputar.';
      if (lama?.value.hasError == true) {
        setState(() {
          _loading = false;
          _error = pesan;
        });
      } else {
        setState(() => _loading = false);
        message(context, AppFailure('$pesan Tetap di kualitas sebelumnya.'));
      }
      return;
    }
    if (saveQuality) unawaited(_app.setQuality(stream.quality));
    if (saveServer != null) unawaited(_app.setServerUtama(saveServer));
    _pasangController(
      ep: _episode,
      controller: hasil.controller!,
      video: videoBaru,
      stream: stream,
      play: playing,
    );
  }

  Future<void> _quality(VideoStream stream) async {
    if (_loading || stream.url == _stream?.url) return;
    await _switchToStream(stream, saveQuality: true);
  }

  Future<void> _switchServer(int nomor) async {
    var video = _video;
    if (video == null || _loading) return;
    var server = video.servers.where((sv) => sv.nomor == nomor).firstOrNull;
    if (server == null || !server.available) return;
    if (server.streams.isEmpty) {
      // Stream server lain bisa baru dikirim upstream setelah dipilih
      // lewat `?server=` (VelyDocs v3): ambil ulang episode untuk
      // server itu, bukan menyembunyikan pilihannya.
      try {
        video = await _app.catalog.episode(_episode.slug, server: nomor);
      } catch (e) {
        if (mounted) message(context, e);
        return;
      }
      if (!mounted || _loading) return;
      server = video.servers.where((sv) => sv.nomor == nomor).firstOrNull;
      if (server == null || server.streams.isEmpty) {
        if (mounted) {
          message(
            context,
            const AppFailure('Stream server ini belum tersedia.'),
          );
        }
        return;
      }
    }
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

  /// Error tengah putar, urutan pemulihan persis Kotlin: posisi lanjutan
  /// di luar rentang → mulai dari awal sekali; HTTP ditolak → ambil episode
  /// segar sekali → coba resolusi lain yang belum dicoba → overlay error
  /// dengan "Coba Lagi" + "Ganti Resolusi".
  void _tanganiErrorPlayer(VideoPlayerValue value) {
    final hasil = klasifikasiErrorPlayer(value.errorDescription);
    final pos = value.position;
    if (hasil.kelas == KelasErrorPlayer.posisiLuarRentang &&
        pos > Duration.zero &&
        !_pemulihanLanjutan) {
      _pemulihanLanjutan = true;
      _catatanPemulihan =
          'Lanjutan tadi tidak cocok dengan berkas ini — mulai dari awal';
      _catatanTimer?.cancel();
      _tahanTimer?.cancel();
      _catatanTimer = Timer(const Duration(milliseconds: 4500), () {
        if (mounted) setState(() => _catatanPemulihan = null);
      });
      _recovering = true;
      unawaited(
        _loadEpisode(
          resumeOverride: Duration.zero,
          silent: true,
        ).whenComplete(() => _recovering = false),
      );
      return;
    }
    if (hasil.kelas == KelasErrorPlayer.http && !_sudahMuatUlangSegar) {
      _sudahMuatUlangSegar = true;
      _recovering = true;
      unawaited(
        _loadEpisode(
          resumeOverride: pos,
          silent: true,
        ).whenComplete(() => _recovering = false),
      );
      return;
    }
    if (hasil.kelas == KelasErrorPlayer.http) {
      final url = _stream?.url;
      if (url != null) _urlDicoba.add(url);
      final lain = _video?.streams
          .where((s) => !_urlDicoba.contains(s.url))
          .firstOrNull;
      if (lain != null) {
        _recovering = true;
        unawaited(
          _switchToStream(lain).whenComplete(() => _recovering = false),
        );
        return;
      }
    }
    setState(() {
      _error = hasil.pesan;
      _loading = false;
    });
  }

  void _tick() {
    if (!mounted || _disposed) return;
    final value = _player?.value;
    if (value == null) return;
    if (value.hasError) {
      _sinkronPlatform();
      if (!_recovering && _error == null) _tanganiErrorPlayer(value);
      return;
    }
    if (value.isPlaying) _inginMain = true;
    if (value.isCompleted) _inginMain = false;
    _sinkronPlatform();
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
    // Episode lama tetap memutar sampai episode baru siap; gagal = tetap
    // di episode ini (lihat _loadEpisode).
    await _loadEpisode(target: episode);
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

  void _togglePlay({bool tampilkanKontrol = true}) {
    final player = _player;
    if (player == null) return;
    _inginMain = !player.value.isPlaying;
    player.value.isPlaying ? player.pause() : player.play();
    if (tampilkanKontrol) {
      setState(() => _controls = true);
      _scheduleHide();
    }
    _sinkronPlatform(paksa: true);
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

  /// HUD gestur persis Kotlin (`HudPill`): tampil 800ms sejak perubahan
  /// terakhir, lalu hilang sendiri.
  void _showGestureHud(String label, double value, IconData icon) {
    if (mounted) {
      setState(() {
        _hudLabel = label;
        _hudValue = fraksiHud(value);
        _hudIcon = icon;
      });
    }
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _hudLabel = null);
    });
  }

  void _startDrag(DragStartDetails details, double width, double height) {
    _dragLeft = details.localPosition.dx < width / 2;
    _dragBaseBrightness = _brightness;
    _dragBaseVolume = _volume;
    _dragAccumY = 0;
    final sesi = ++_sesiDrag;
    if (!_dragLeft) {
      // Kotlin membaca volume sistem saat geser dimulai, jadi tombol
      // volume fisik yang baru ditekan ikut terhitung. Terapkan hanya
      // bila jari belum bergerak, supaya basis tidak melompat di tengah.
      unawaited(
        SystemControls.getVolume().then((value) {
          if (!mounted || sesi != _sesiDrag || _dragAccumY != 0) return;
          _volume = value;
          _dragBaseVolume = value;
        }),
      );
    }
  }

  void _updateDrag(DragUpdateDetails details, double height) {
    if (height <= 0 || _tahanMaju != null) return;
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
      // Volume sistem sungguhan (STREAM_MUSIC + HUD sistem, persis
      // Kotlin): HUD menampilkan fraksi sebenarnya setelah pembulatan
      // ke langkah volume perangkat, bukan nilai mentah gestur.
      final value = (_dragBaseVolume + delta).clamp(0.0, 1.0);
      _volume = value;
      _showGestureHud(
        'Volume',
        value,
        volumeBisu(value) ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
      );
      final urutan = ++_urutanVolume;
      unawaited(
        SystemControls.setVolume(value).then((aktual) {
          if (!mounted || urutan != _urutanVolume) return;
          _volume = aktual;
          if (_hudLabel == 'Volume') {
            _showGestureHud(
              'Volume',
              aktual,
              volumeBisu(aktual) ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
            );
          }
        }),
      );
    }
  }

  /// Tahan lama persis Kotlin: kanan = kecepatan 2x selama ditahan,
  /// kiri = mundur 2x lewat lompatan -500ms tiap 250ms (ExoPlayer tidak
  /// bisa memutar terbalik). Lepas = kembali ke kecepatan pilihan.
  void _mulaiTahan(bool maju) {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    _hideTimer?.cancel();
    setState(() {
      _tahanMaju = maju;
      _controls = false;
    });
    if (maju) {
      unawaited(player.setPlaybackSpeed(2));
    } else {
      _tahanDuluMain = player.value.isPlaying;
      unawaited(player.pause());
      _tahanTimer?.cancel();
      _tahanTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final p = _player;
        if (p == null) return;
        final tujuan = p.value.position - const Duration(milliseconds: 500);
        unawaited(p.seekTo(tujuan < Duration.zero ? Duration.zero : tujuan));
      });
    }
  }

  void _hentikanTahan() {
    final maju = _tahanMaju;
    if (maju == null) return;
    _tahanTimer?.cancel();
    _tahanTimer = null;
    if (mounted) setState(() => _tahanMaju = null);
    final player = _player;
    if (player == null) return;
    unawaited(player.setPlaybackSpeed(_speed));
    if (!maju && _tahanDuluMain) unawaited(player.play());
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
    // Keluar layar penuh kembali ke sensor, BUKAN dipaksa portrait
    // (Kotlin: SCREEN_ORIENTATION_UNSPECIFIED). Portrait aplikasi
    // dipulihkan saat meninggalkan Watch (dispose).
    await SystemChrome.setPreferredOrientations(
      value ? orientasiLayarPenuh : orientasiKeluarLayarPenuh,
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
    _catatanTimer?.cancel();
    _hudTimer?.cancel();
    _seekHudTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final player = _player;
    _player = null;
    if (player != null && _tahanMaju != null) {
      unawaited(player.setPlaybackSpeed(_speed));
    }
    if (player != null) {
      player.removeListener(_tick);
      // Mini player juga untuk tamu (Kotlin tidak mensyaratkan login).
      final keepMini =
          player.value.isInitialized &&
          !player.value.hasError &&
          _error == null;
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
    // Lepas wakelock + persenjataan auto-enter PiP dan penerima eventnya:
    // di luar Watch, Home tidak boleh menyergap masuk popup.
    SystemControls.lepasHandlerPip();
    unawaited(SystemControls.setKeepScreenOn(false));
    unawaited(
      SystemControls.setPipState(
        autoEnter: false,
        isPlaying: false,
        hasNext: false,
        hasPrev: false,
        aspectWidth: 16,
        aspectHeight: 9,
      ),
    );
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
    // Di dalam PiP hanya video yang tampil memenuhi jendela popup;
    // daftar episode/komentar disembunyikan (persis WatchScreen Kotlin).
    final hanyaVideo = _fullscreen || _inPip;
    final ukuranLayar = MediaQuery.sizeOf(context);
    final mendatar = ukuranLayar.width > ukuranLayar.height;
    final isi = PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _setFullscreen(false);
      },
      child: KyoraBackdrop(
        child: Scaffold(
          backgroundColor: hanyaVideo ? Colors.black : Colors.transparent,
          body: hanyaVideo
              ? SizedBox.expand(child: _playerArea())
              : SafeArea(
                  child: Column(
                    children: [
                      // Keluar layar penuh orientasinya sensor: di posisi
                      // mendatar kotak 16:9 selebar layar akan meluap,
                      // jadi tingginya dibatasi sebagian layar.
                      if (mendatar)
                        SizedBox(
                          height: ukuranLayar.height * 0.72,
                          child: _playerArea(),
                        )
                      else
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
      padding: EdgeInsets.fromLTRB(
        KyoraDimensScope.of(context).paddingLayar,
        16,
        KyoraDimensScope.of(context).paddingLayar,
        K.ruangBawahAman,
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              gradient: K.primaryBrush,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(KyoraIcons.playArrow, color: Colors.white, size: 14),
                const SizedBox(width: 6),
                Text(
                  'Episode ${_episode.label}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: K.kacaTipis,
            borderRadius: BorderRadius.circular(K.radiusKartu),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (anime.poster.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(K.radiusPoster),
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
              'Daftar episode (${episodes.length})',
              style: const TextStyle(
                color: K.text,
                fontSize: 16,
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

  /// Overlay error persis Kotlin: hitam 0.82, ikon CloudOff 30 putih 0.7,
  /// judul 13 bold, pesan 11 putih 0.65, saran ganti resolusi, lalu pil
  /// gradien "Coba Lagi" + "Ganti Resolusi" (bila ada pilihan lain).
  Widget _overlayError() {
    final banyakResolusi = (_video?.streams.length ?? 0) > 1;
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: .82),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  KyoraIcons.cloudOff,
                  color: Colors.white.withValues(alpha: .7),
                  size: 30,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Video tidak bisa diputar',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .65),
                    fontSize: 11,
                    height: 16 / 11,
                  ),
                ),
                if (banyakResolusi) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Kalau tetap gagal, coba ganti resolusi — biasanya '
                    'sumber pada resolusi lain masih sehat.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .55),
                      fontSize: 10.5,
                      height: 15 / 10.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PilError(label: 'Coba lagi', onTap: _cobaLagi),
                    if (banyakResolusi) ...[
                      const SizedBox(width: 10),
                      _PilError(label: 'Ganti resolusi', onTap: _settings),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Kapsul catatan pemulihan Kotlin: bawah pemutar, hilang 4,5 detik.
  Widget _kapsulCatatan() => Positioned(
    left: 0,
    right: 0,
    bottom: 96,
    child: Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .62),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              KyoraIcons.info,
              color: Colors.white.withValues(alpha: .85),
              size: 13,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                _catatanPemulihan!,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .9),
                  fontSize: 10.5,
                ),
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
              // Di dalam PiP lapisan gestur mati total (persis Kotlin):
              // kendali lewat panel popup sistem saja.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_inPip || _seekHud != null) return;
                  setState(() => _controls = !_controls);
                  if (_controls) _scheduleHide();
                },
                onDoubleTapDown: (details) {
                  if (_inPip || _locked || !_app.gestures) return;
                  final left = details.localPosition.dx < width / 2;
                  _seekBy(left ? -10 : 10, forward: !left);
                },
                onDoubleTap: () {},
                onLongPressStart: (details) {
                  if (_inPip || _locked || _loading || _error != null) return;
                  _mulaiTahan(details.localPosition.dx >= width / 2);
                },
                onLongPressEnd: (_) => _hentikanTahan(),
                onLongPressCancel: _hentikanTahan,
                onPanStart: (details) {
                  if (_inPip || _locked || _loading || _error != null) return;
                  _startDrag(details, width, height);
                },
                onPanUpdate: (details) {
                  if (_inPip || _locked || _loading || _error != null) return;
                  _updateDrag(details, height);
                },
                // HUD hilang 800ms sejak perubahan terakhir (timer di
                // _showGestureHud), bukan dipercepat saat jari lepas.
                onPanEnd: (_) {},
              ),
              if (_loading)
                Center(child: CircularProgressIndicator(color: K.accent)),
              if (_error != null && !_inPip) _overlayError(),
              if (_locked && _controls && !_inPip)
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
                  opacity: (_controls && !_locked && !_inPip) ? 1 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : K.motion,
                  child: IgnorePointer(
                    ignoring: !_controls || _locked || _inPip,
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
                                  teks: _fill ? 'Fill' : 'Fit',
                                  onTap: () => setState(() => _fill = !_fill),
                                ),
                                const SizedBox(width: 6),
                                _Bulat(
                                  label: 'Mode gambar-dalam-gambar',
                                  icon: KyoraIcons.pictureInPictureAlt,
                                  ukuran: 40,
                                  ikon: 18,
                                  onTap: () => unawaited(_ketukPip()),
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
                                ukuran: 40,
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
                            height: 48,
                            padding: const EdgeInsets.only(left: 16, right: 6),
                            decoration: BoxDecoration(
                              color: K.sheetSurface,
                              borderRadius: BorderRadius.circular(50),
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
                                  child: _SeekBarPlayer(
                                    position: position,
                                    duration: duration,
                                    bufferedFraction: fraksiBuffered(
                                      value?.buffered ?? const [],
                                      duration,
                                    ),
                                    onSeek: (target) =>
                                        unawaited(_seekTo(target)),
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
                                  ukuran: 40,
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
                                  ukuran: 40,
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
              if (_tahanMaju != null)
                Positioned(
                  top: 14,
                  left: 0,
                  right: 0,
                  child: Center(child: _PenandaTahan(maju: _tahanMaju!)),
                ),
              if (_catatanPemulihan != null) _kapsulCatatan(),
              // HUD gestur persis `HudPill` Kotlin: kapsul hitam 52%,
              // radius 16, ikon 18, label 10, bilah 80x4 radius 2.
              if (_hudLabel != null && !_inPip)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .52),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _hudIcon ?? KyoraIcons.brightness6,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          _hudLabel!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 80,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: _hudValue,
                              minHeight: 4,
                              backgroundColor: Colors.white.withValues(
                                alpha: .22,
                              ),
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
              if (_error != null && !_inPip)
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
    showKyoraSheet<void>(
      context,
      tinggiMaks: 0.92,
      builder: (dialogContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KyoraSheetHeader(
            judul: 'Pengaturan pemutar',
            ikon: KyoraIcons.settings,
            onClose: () => Navigator.pop(dialogContext),
          ),
          if (servers.length > 1) ...[
            Row(
              children: [
                Icon(KyoraIcons.liveTv, size: 18, color: K.accent),
                const SizedBox(width: 8),
                const Text(
                  'Server',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: servers
                  .where((s) => s.available)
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
          Row(
            children: [
              Icon(KyoraIcons.highQuality, size: 18, color: K.accent),
              const SizedBox(width: 8),
              const Text(
                'Kualitas video',
                style: TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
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
            Row(
              children: [
                Icon(KyoraIcons.subtitles, size: 18, color: K.accent),
                const SizedBox(width: 8),
                const Text(
                  'Subtitle',
                  style: TextStyle(
                    color: K.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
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
          Row(
            children: [
              Icon(KyoraIcons.speed, size: 18, color: K.accent),
              const SizedBox(width: 8),
              const Text(
                'Kecepatan',
                style: TextStyle(
                  color: K.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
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
              secondary: Icon(
                KyoraIcons.playlistPlay,
                size: 18,
                color: K.accent,
              ),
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
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: K.kacaSedang,
                  foregroundColor: K.text,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _unduhEpisode();
                },
                icon: const Icon(KyoraIcons.download, size: 18),
                label: const Text('Unduh episode'),
              ),
            ),
          ],
          const Text(
            'Geser kiri/kanan layar ke atas-bawah untuk kecerahan/volume. Subtitle Indonesia biasanya menyatu di video.',
            style: TextStyle(color: K.muted, fontSize: 11),
          ),
        ],
      ),
    ).then((_) {
      if (mounted) _scheduleHide();
    });
  }

  /// Sumber unduhan per resolusi untuk satu episode.
  Map<String, List<DownloadSource>> _sumberUnduh(EpisodeVideo video) {
    final hasil = <String, List<DownloadSource>>{};
    // Stream langsung dari semua server lebih dulu: `downloads[]` v3
    // berisi halaman host (mis. pixeldrain.com/u/…), bukan berkas,
    // jadi hanya cadangan bila tidak ada stream sama sekali.
    final sorted = semuaStreamUnduh(video, video.selectedServer)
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
    if (hasil.isNotEmpty) return hasil;
    for (final dq in video.downloads) {
      for (final link in dq.links) {
        final langsung = urlUnduhLangsung(link.url);
        final stream = VideoStream.fromJson({
          'url': langsung,
          'quality': dq.quality,
        });
        (hasil[dq.quality] ??= []).add(
          DownloadSource(
            quality: dq.quality,
            host: link.host,
            url: langsung,
            headers: video.headersFor(stream),
          ),
        );
      }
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
          episodeNumber: e.label == '—' ? '' : e.label,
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
          key: ValueKey(ep.slug),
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
                      : K.kacaTipis,
                  borderRadius: BorderRadius.circular(K.radiusPoster),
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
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

/// Hasil menyiapkan controller baru: siap dipasang, gagal biasa, atau
/// ditolak karena HLS terenkripsi.
class _HasilSiap {
  const _HasilSiap.siap(this.controller)
    : terenkripsi = false,
      deskripsiError = null;
  const _HasilSiap.gagal([this.deskripsiError])
    : controller = null,
      terenkripsi = false;
  const _HasilSiap.terenkripsi()
    : controller = null,
      terenkripsi = true,
      deskripsiError = null;
  final VideoPlayerController? controller;
  final bool terenkripsi;
  final String? deskripsiError;
}

/// Pil gradien overlay error — port `PillButton` Kotlin (radius 12,
/// padding 20x10, teks 11.5 bold).
class _PilError extends StatelessWidget {
  const _PilError({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          gradient: K.primaryBrush,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );
}

/// Seekbar port `SeekBar` Kotlin: tinggi 26, rel putih 0.20, buffered
/// putih 0.30, progres aksen, tebal 4 (6 saat digeser), radius 3, thumb
/// putih 13 (18 saat digeser) dengan pendar aksen 0.22.
class _SeekBarPlayer extends StatefulWidget {
  const _SeekBarPlayer({
    required this.position,
    required this.duration,
    required this.bufferedFraction,
    required this.onSeek,
  });
  final Duration position, duration;
  final double bufferedFraction;
  final ValueChanged<Duration> onSeek;

  @override
  State<_SeekBarPlayer> createState() => _SeekBarPlayerState();
}

class _SeekBarPlayerState extends State<_SeekBarPlayer> {
  double _dragFraction = -1;

  double get _progress => widget.duration.inMilliseconds > 0
      ? (widget.position.inMilliseconds / widget.duration.inMilliseconds).clamp(
          0.0,
          1.0,
        )
      : 0;

  void _seekFraction(double fraction) {
    if (widget.duration <= Duration.zero) return;
    widget.onSeek(
      Duration(
        milliseconds: (widget.duration.inMilliseconds * fraction.clamp(0, 1))
            .round(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _dragFraction >= 0 ? _dragFraction : _progress;
    final dragging = _dragFraction >= 0;
    final tebal = dragging ? 6.0 : 4.0;
    final thumb = dragging ? 18.0 : 13.0;
    return Semantics(
      slider: true,
      value: '${(shown * 100).round()}%',
      onIncrease: () => _seekFraction(shown + 0.05),
      onDecrease: () => _seekFraction(shown - 0.05),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          double fractionAt(double dx) =>
              width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _seekFraction(fractionAt(d.localPosition.dx)),
            onHorizontalDragStart: (d) =>
                setState(() => _dragFraction = fractionAt(d.localPosition.dx)),
            onHorizontalDragUpdate: (d) => setState(
              () => _dragFraction = (_dragFraction + d.delta.dx / width).clamp(
                0.0,
                1.0,
              ),
            ),
            onHorizontalDragEnd: (_) {
              if (_dragFraction >= 0) _seekFraction(_dragFraction);
              setState(() => _dragFraction = -1);
            },
            onHorizontalDragCancel: () => setState(() => _dragFraction = -1),
            child: SizedBox(
              height: 26,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: tebal,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .20),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: widget.bufferedFraction,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .30),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  FractionallySizedBox(
                    widthFactor: shown,
                    child: Container(
                      height: tebal,
                      decoration: BoxDecoration(
                        color: K.accent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Positioned(
                    left: (shown * width - (thumb + 10) / 2).clamp(
                      0.0,
                      width - thumb - 10 < 0 ? 0.0 : width - thumb - 10,
                    ),
                    child: Container(
                      width: thumb + 10,
                      height: thumb + 10,
                      decoration: BoxDecoration(
                        color: K.accent.withValues(alpha: .22),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: thumb,
                        height: thumb,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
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
}

/// Kapsul penanda tahan 2x — port `PenandaTahan` Kotlin: hitam 0.66,
/// radius 50, padding 16x9, tiga panah 33x12 berkedip 700ms, teks 12 bold.
class _PenandaTahan extends StatefulWidget {
  const _PenandaTahan({required this.maju});
  final bool maju;

  @override
  State<_PenandaTahan> createState() => _PenandaTahanState();
}

class _PenandaTahanState extends State<_PenandaTahan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _fase.stop();
    } else if (!_fase.isAnimating) {
      _fase.repeat();
    }
  }

  @override
  void dispose() {
    _fase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .66),
      borderRadius: BorderRadius.circular(50),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(widget.maju ? 1 : -1, 1, 1),
          child: AnimatedBuilder(
            animation: _fase,
            builder: (_, _) => CustomPaint(
              size: const Size(33, 12),
              painter: _PanahPainter(_fase.value * 3),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          widget.maju ? 'Maju 2×' : 'Mundur 2×',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

class _PanahPainter extends CustomPainter {
  const _PanahPainter(this.fase);
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final lebar = size.width / 3;
    for (var i = 0; i < 3; i++) {
      final panah = Path()
        ..moveTo(i * lebar, 0)
        ..lineTo((i + 1) * lebar, size.height / 2)
        ..lineTo(i * lebar, size.height)
        ..close();
      canvas.drawPath(
        panah,
        Paint()
          ..color = Colors.white.withValues(alpha: fase.toInt() == i ? 1 : .35),
      );
    }
  }

  @override
  bool shouldRepaint(_PanahPainter old) => old.fase != fase;
}
