import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../core/title_pref.dart';
import '../../data/download_service.dart';
import '../../data/hls_unduh.dart';
import '../../data/models.dart';
import '../../data/playlist_hls.dart';
import '../../data/subtitle_loader.dart';
import '../../data/subtitle_parser.dart';
import '../../state/app_state.dart';
import '../../state/kyroom_session.dart';
import '../../state/mini_player.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/reaksi_episode.dart';
import '../widgets/broadcast_offline.dart';
import '../widgets/chat_ticker.dart';
import '../widgets/pemutar_ui.dart';
import '../widgets/tombol_skip.dart';
import '../widgets/unduh_sheet.dart';
import '../kyora_icons.dart';
import 'comments_sheet.dart';
import 'global_chat_screen.dart';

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
bool playlistHlsTerenkripsi(String isi) => hlsTerenkripsi(isi);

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

/// Format waktu persis `formatTime` Kotlin: `00:00`, `05:03`, `1:02:03`.
String formatWaktuPlayer(Duration d) {
  if (d <= Duration.zero) return '00:00';
  String pad(int v) => v.toString().padLeft(2, '0');
  final total = d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final sec = total % 60;
  return h > 0 ? '$h:${pad(m)}:${pad(sec)}' : '${pad(m)}:${pad(sec)}';
}

/// Format kecepatan persis `formatSpeed` Kotlin: `1`, `0.5`, `1.25`.
String formatKecepatanPlayer(double speed) {
  if (speed == speed.truncateToDouble()) return '${speed.toInt()}';
  var teks = speed.toStringAsFixed(2);
  while (teks.endsWith('0')) {
    teks = teks.substring(0, teks.length - 1);
  }
  if (teks.endsWith('.')) teks = teks.substring(0, teks.length - 1);
  return teks;
}

/// Keterangan kualitas di sheet resolusi Kotlin (`angkaKualitas`).
String keteranganKualitasPlayer(String quality) {
  final q = quality.toLowerCase();
  final angka = q.contains('2160') || q.contains('4k')
      ? 2160
      : q.contains('1440')
      ? 1440
      : q.contains('1080')
      ? 1080
      : q.contains('720')
      ? 720
      : q.contains('480')
      ? 480
      : q.contains('360')
      ? 360
      : 0;
  if (angka >= 1080) return 'Full HD';
  if (angka >= 720) return 'HD';
  if (angka > 0) return 'Hemat data';
  return '';
}

/// Rasio kotak pemutar mode biasa Kotlin: mengikuti bentuk video
/// (dijepit 0,75..2,6); Fill membesarkan kotak 9,5% lebih tinggi
/// (rasio dibagi 1,095, minimal 1) dan gambar diregangkan mengisinya.
double rasioKotakPlayer({required double aspekVideo, required bool fill}) {
  final kotak = aspekVideo.clamp(0.75, 2.6);
  if (!fill) return kotak;
  final target = kotak / 1.095;
  return target < 1 ? 1 : target;
}

/// Auto-hide kontrol Kotlin `AUTO_HIDE_MS`.
const Duration durasiAutoHideKontrol = Duration(milliseconds: 4200);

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
  final ScrollController _gulirHalaman = ScrollController();
  bool _modeBalasan = false;
  double _posisiSebelumBalasan = 0;

  late Episode _episode;
  late AppState _app;
  VideoPlayerController? _player;
  EpisodeVideo? _video;
  VideoStream? _stream;
  Timer? _saveTimer, _hideTimer, _hudTimer, _seekHudTimer, _badgeTimer;
  String? _aspectBadge;
  String? _switchingLabel;
  bool _noStream = false;
  bool _ditolakKyroom = false;
  DateTime? _dragSelesaiAt;
  double? _volumeAwal;
  String? _error;
  bool _loading = true,
      _fullscreen = false,
      _controls = true,
      _fill = false,
      _locked = false;
  bool _switching = false, _autoTriggered = false, _disposed = false;
  bool _mengambilServer = false;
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

  /// null: pakai sub Indo tersimpan bila ada. true: minta diterjemahkan.
  /// false: pengguna memilih track aslinya.
  bool? _indo;

  /// Teks yang tampil sekarang adalah terjemahan AI.
  bool _indoAktif = false;
  final Map<String, List<SubtitleCue>> _subCache = {};

  // Playlist HLS per stream (cek enkripsi + varian kualitas asli),
  // diambil sekali lalu di-cache selama layar watch ini hidup.
  final CachePlaylistHls _playlist = CachePlaylistHls();

  // Tombol Lewati Intro/Outro hanya dari timestamp resmi VelyDocs
  // (`intro`/`outro` episode); tanpa data itu tombol tidak tampil.

  // Picture-in-Picture: keadaan popup, coach sekali tampil
  // (`pip_coach_seen`, kunci yang sama dengan Kotlin), dan niat memutar
  // pengguna untuk persenjataan auto-enter saat Home ditekan.
  bool _inPip = false;
  bool _inginMain = true;
  // Video sedang jalan saat aplikasi ditinggalkan (Home/app lain):
  // dijeda di latar, lalu dilanjutkan otomatis saat kembali.
  bool _lanjutSaatBalik = false;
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
    _app.tandaiWatchAktif(true);
    // Guard Kyroom: host yang sedang nobar tidak boleh nonton solo;
    // penonton nobar otomatis jadi mode suara saja (persis Kotlin).
    if (!KyroomSession.instance.saatMasukPemutarSolo()) {
      _ditolakKyroom = true;
      _loading = false;
      _error = 'Stop the watch party first to watch solo.';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Stop the watch party first to watch solo.'),
          ),
        );
        Navigator.of(context).maybePop();
      });
    }
    _episode = widget.initialEpisode;
    _speed = _app.playbackSpeed;
    WidgetsBinding.instance.addObserver(this);
    final session = MiniPlayerSession.instance;
    final reused = _ditolakKyroom
        ? null
        : session.takeFor(widget.initialEpisode.slug);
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
      // Stream dari mini player belum tentu variannya terbaca di state
      // ini; baca sekali di latar supaya menu kualitas jujur.
      final v = _video;
      final s = _stream;
      if (v != null && s != null && s.isHls) {
        unawaited(
          _playlist.pastikan(v, [s]).then((_) {
            if (mounted) setState(() {});
          }),
        );
      }
    } else if (!_ditolakKyroom) {
      if (session.controller != null) unawaited(session.clear());
      _loadEpisode();
    } else if (session.controller != null) {
      unawaited(session.clear());
    }
    // Simpan progres tiap 5 detik saat bermain, sama seperti ticker Kotlin.
    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_player?.value.isPlaying == true) unawaited(_persist());
    });
    SystemControls.getBrightness().then((value) {
      if (mounted) _brightness = value;
    });
    SystemControls.getVolume().then((value) {
      _volumeAwal = value;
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
    final autoEnter = bolehAutoEnterPip(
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
      if (_brightnessChanged) {
        unawaited(SystemControls.setBrightness(_brightness));
      }
      _pipAkanMasukAt = null;
      // Balik ke aplikasi: lanjutkan hanya bila sebelum keluar video
      // memang sedang jalan. Yang sengaja dijeda pengguna tetap jeda,
      // posisi tidak diubah sama sekali.
      final player = _player;
      if (_lanjutSaatBalik &&
          player != null &&
          player.value.isInitialized &&
          !player.value.isCompleted &&
          _error == null) {
        _inginMain = true;
        unawaited(player.play());
        if (_controls) _scheduleHide();
      }
      _lanjutSaatBalik = false;
      _sinkronPlatform(paksa: true);
      return;
    }
    // inactive = panel notifikasi/quick settings (hotspot dll)
    // ditarik, notif masuk, atau dialog sistem: aplikasi masih di
    // depan, video harus tetap berjalan. Jangan jeda di sini.
    if (state == AppLifecycleState.inactive) return;
    // hidden/paused = benar-benar keluar aplikasi (Home/app lain):
    // jeda video, ingat apakah tadi sedang jalan untuk dilanjutkan.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (_brightnessChanged) unawaited(SystemControls.resetBrightness());
      unawaited(_persist());
      // Masuk PiP memicu hidden/paused juga, padahal jendela video
      // masih terlihat: jangan jeda. Urutan callback mode PiP vs
      // lifecycle tidak dijamin, jadi tanyakan langsung ke native.
      if (_sedangMasukPip) return;
      unawaited(
        SystemControls.isInPip().then((diPip) {
          if (diPip || _sedangMasukPip || _disposed) return;
          _lanjutSaatBalik = _inginMain && (_player?.value.isPlaying ?? false);
          _inginMain = false;
          _player?.pause();
          _sinkronPlatform(paksa: true);
        }),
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
      _indo = null;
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
        _noStream = false;
        _switchingLabel = null;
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
    bool paksaSegar = false,
  }) async {
    final generation = ++_generation;
    final ep = target ?? _episode;
    final lama = _player;
    final lamaHidup =
        lama != null && lama.value.isInitialized && !lama.value.hasError;
    final pindahEpisode = ep.slug != _episode.slug;
    if (pindahEpisode && lamaHidup) {
      unawaited(lama.pause());
      _inginMain = false;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        if (!silent) _error = null;
        _noStream = false;
        _controls = true;
        _switchingLabel = pindahEpisode ? 'Episode ${ep.label}' : null;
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
      var data = pindahEpisode
          ? await _app.catalog
                .episode(ep.slug, paksaSegar: paksaSegar)
                .timeout(
                  const Duration(seconds: 30),
                  onTimeout: () => throw const AppFailure(
                    'Episode terlalu lama dimuat. Coba lagi.',
                  ),
                )
          : await _app.catalog.episode(ep.slug, paksaSegar: paksaSegar);
      if (!mounted || generation != _generation) return;
      data = await _dataUntukAudioPilihan(data, ep.slug, paksaSegar);
      if (!mounted || generation != _generation) return;
      if (data.streams.isEmpty) {
        if (mounted) {
          setState(() {
            _loading = false;
            _switchingLabel = null;
            _noStream = true;
            _video = data;
          });
        }
        if (lamaHidup && pindahEpisode) unawaited(lama.play());
        return;
      }
      final picked = pilihEpisodeServer(
        data,
        _app.quality,
        _app.serverUtama,
        audio: _app.audioPilihan,
      );
      final videoBaru = picked.$1;
      final selected = picked.$2 ?? videoBaru.streams.first;
      final resume = resumeOverride ?? _resumeUntuk(ep);
      // Server terpilih dulu, lalu server cadangan dari API.
      final ordered = <(EpisodeVideo, VideoStream)>[
        (videoBaru, selected),
        for (final s in videoBaru.streams)
          if (!identical(s, selected)) (videoBaru, s),
        ...cadanganServer(videoBaru),
      ];
      var semuaTerenkripsi = true;
      String? deskripsiTerakhir;
      for (final (video, stream) in ordered) {
        final hasil = await _siapkanStream(video, stream, resume, generation);
        if (hasil.controller != null) {
          _pasangController(
            ep: ep,
            controller: hasil.controller!,
            video: video,
            stream: stream,
            play: true,
          );
          if (!silent) _kabariAudioLain(video);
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
        setState(() {
          _loading = false;
          _switchingLabel = null;
        });
        _inginMain = true;
        unawaited(lama.play());
        message(
          context,
          AppFailure('${friendlyError(e)} Tetap di episode ini.'),
        );
      } else {
        setState(() {
          _error = friendlyError(e);
          _loading = false;
          _switchingLabel = null;
        });
      }
      // Error = lucuti auto-enter PiP + wakelock.
      _sinkronPlatform(paksa: true);
    }
  }

  /// Audio pilihan yang diingat (Sub/Dub) diterapkan sejak episode
  /// dibuka: bila server audio itu stream-nya belum ikut di response
  /// awal, ambil ulang episode untuk server tersebut
  /// (`?audio=dub&server=1` untuk dub VelyDocs). Gagal/tidak tersedia = data awal apa adanya
  /// (jatuh ke audio yang ada, tidak error).
  Future<EpisodeVideo> _dataUntukAudioPilihan(
    EpisodeVideo data,
    String slug,
    bool paksaSegar,
  ) async {
    final audio = _app.audioPilihan;
    if (!data.availableAudio.contains(audio)) return data;
    final sudahAda = data.servers.any(
      (sv) => sv.audio == audio && sv.available && sv.streams.isNotEmpty,
    );
    if (sudahAda) return data;
    for (final nomor in _nomorServerAudio(data, audio)) {
      try {
        final segar = await _app.catalog.episode(
          slug,
          server: nomor,
          paksaSegar: paksaSegar,
        );
        final gabung = segar.denganServerDari(data);
        if (gabung.serverUntukAudio(audio)?.streams.isNotEmpty ?? false) {
          return gabung;
        }
      } catch (_) {
        // Coba server berikutnya; kalau habis, pakai data awal.
      }
    }
    return data;
  }

  /// Nomor server untuk [audio], urut nomor. Bila API tidak melabeli
  /// server mana pun, pakai server 1 audio tersebut.
  List<int> _nomorServerAudio(EpisodeVideo video, String audio) {
    final milik = video.servers.where((sv) => sv.audio == audio);
    if (milik.isEmpty) return [audio == 'dub' ? offsetDub + 1 : 1];
    return [
      for (final sv in milik)
        if (sv.available) sv.nomor,
    ]..sort();
  }

  /// Beri tahu bila audio pilihan tidak bisa dipakai di episode ini.
  void _kabariAudioLain(EpisodeVideo video) {
    final pilihan = _app.audioPilihan;
    final aktif = video.audioAktif;
    if (!mounted || aktif.isEmpty || aktif == pilihan) return;
    message(
      context,
      AppFailure(
        '${_namaAudio(pilihan)} belum tersedia untuk episode ini, '
        'memutar ${_namaAudio(aktif)}.',
      ),
    );
  }

  String _namaAudio(String audio) => audio == 'dub' ? 'Dub' : 'Sub';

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
    if (stream.isHls) {
      // Playlist diambil sekali per stream (cache state watch): cek
      // enkripsi sekaligus membaca varian kualitas aslinya.
      final info = await _playlist.info(stream.url, video.headersFor(stream));
      if (info.terenkripsi) return const _HasilSiap.terenkripsi();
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

  /// Tombol "Coba Lagi" overlay error: ambil data episode segar (token URL
  /// bisa kedaluwarsa), lanjut dari posisi terakhir, persis Kotlin.
  void _cobaLagi() {
    _urlDicoba.clear();
    _pemulihanLanjutan = false;
    final pos = _player?.value.position ?? Duration.zero;
    unawaited(
      _loadEpisode(
        resumeOverride: pos > Duration.zero ? pos : null,
        paksaSegar: true,
      ),
    );
  }

  void _prepareSubtitleSelection() {
    _indoAktif = false;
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
        _tracks.where(_subIndo).firstOrNull ??
        _tracks.where(_subInggris).firstOrNull ??
        _tracks.where((t) => t.isDefault).firstOrNull ??
        _tracks.first;
    _cues = const [];
    _cueText = '';
  }

  void _selectSubtitleForCurrent() {
    _prepareSubtitleSelection();
    unawaited(_cekKyora());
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
      unawaited(_terjemahkan(track, cached, _subtitleGen));
      return;
    }
    _cues = const [];
    unawaited(_fetchSubtitle(track, _subtitleGen));
  }

  bool _subInggris(SubtitleTrack t) =>
      t.lang.startsWith('en') ||
      RegExp(r'english|\beng?\b').hasMatch(t.label.toLowerCase());

  void _pilihSubtitle(SubtitleTrack track, {required bool indo}) {
    setState(() {
      _subtitleOff = false;
      _subtitle = track;
      _indo = indo;
      _indoAktif = false;
      _subtitleGen++;
      final cached = _subCache[track.url];
      if (cached != null) {
        _cues = cached;
        _cueText = cueAt(cached, _player?.value.position ?? Duration.zero);
        unawaited(_terjemahkan(track, cached, _subtitleGen));
      } else {
        _cues = const [];
        _cueText = '';
        unawaited(_fetchSubtitle(track, _subtitleGen));
      }
    });
  }

  bool _subIndo(SubtitleTrack t) {
    final label = t.label.toLowerCase();
    if (RegExp(r'english|\beng?\b|japan|jepang').hasMatch(label)) return false;
    return label.contains('indo') || t.lang.startsWith('id') || t.lang == 'in';
  }

  /// Tampilkan subtitle asli dulu, lalu ganti dengan versi Indonesia.
  Future<void> _terjemahkan(
    SubtitleTrack track,
    List<SubtitleCue> asli,
    int generation,
  ) async {
    if (_indo == false || _subIndo(track) || _app.user == null) return;
    final minta = _indo == true;
    // Sumber sudah punya sub Indo: versi Kyora hanya bila dipilih.
    if (!minta && _tracks.any(_subIndo)) return;
    final kunci = 'indo|${track.url}';
    var jadi = _subCache[kunci];
    if (jadi == null) {
      if (minta) _pesanSub('Menerjemahkan subtitle ke Indonesia…');
      try {
        final teks = await _app.cloud.subtitleIndo([
          for (final c in asli) c.text,
        ], cekSaja: !minta);
        // Kosong saat cekSaja: belum ada yang menerjemahkan.
        if (teks.length != asli.length) return;
        jadi = _subCache[kunci] = _beriKredit([
          for (var i = 0; i < asli.length; i++)
            SubtitleCue(asli[i].start, asli[i].end, teks[i]),
        ]);
      } catch (e) {
        if (minta && mounted && generation == _subtitleGen) {
          // Tampilkan alasan dari server supaya penyebabnya kelihatan.
          _pesanSub('Terjemahan gagal: $e');
        }
        return;
      }
    }
    if (!mounted || generation != _subtitleGen) return;
    final hasil = jadi;
    setState(() {
      _indoAktif = true;
      _cues = hasil;
      _cueText = cueAt(hasil, _player?.value.position ?? Duration.zero);
    });
  }

  /// Kredit di awal video. Bila dialog mulai terlalu cepat, ditempel di
  /// baris pertama supaya dialognya tidak tertutup.
  List<SubtitleCue> _beriKredit(List<SubtitleCue> cues) {
    const kredit = 'Subtitle by Kyora';
    if (cues.isEmpty) return cues;
    final awal = cues.first;
    if (awal.start < const Duration(seconds: 2)) {
      return [
        SubtitleCue(awal.start, awal.end, '$kredit\n${awal.text}'),
        ...cues.skip(1),
      ];
    }
    const batas = Duration(seconds: 6);
    return [
      SubtitleCue(
        Duration.zero,
        awal.start < batas ? awal.start : batas,
        kredit,
      ),
      ...cues,
    ];
  }

  /// Sumber sudah punya sub Indo: cek apakah versi Kyora juga tersimpan,
  /// supaya keduanya muncul di menu.
  Future<void> _cekKyora() async {
    final sumber = _tracks.where(_subInggris).firstOrNull;
    if (sumber == null || !_tracks.any(_subIndo) || _app.user == null) return;
    final kunci = 'indo|${sumber.url}';
    if (_subCache.containsKey(kunci)) return;
    try {
      final asli =
          _subCache[sumber.url] ??
          await muatCuesSubtitle(
            sumber,
            _video?.headersForSubtitle(sumber) ?? const <String, String>{},
          );
      if (asli.isEmpty) return;
      _subCache[sumber.url] = asli;
      final teks = await _app.cloud.subtitleIndo([
        for (final c in asli) c.text,
      ], cekSaja: true);
      if (teks.length != asli.length) return;
      _subCache[kunci] = _beriKredit([
        for (var i = 0; i < asli.length; i++)
          SubtitleCue(asli[i].start, asli[i].end, teks[i]),
      ]);
    } catch (_) {
      // Tidak ada versi tersimpan yang bisa dibaca; sub sumber tetap dipakai.
    }
  }

  /// Track yang diterjemahkan: English, cadangannya default.
  SubtitleTrack? get _sumberKyora =>
      _tracks.where(_subInggris).firstOrNull ??
      _tracks.where((t) => t.isDefault).firstOrNull ??
      _tracks.firstOrNull;

  bool get _adaPilihanKyora {
    final sumber = _sumberKyora;
    if (sumber == null) return false;
    return !_tracks.any(_subIndo) || _subCache.containsKey('indo|${sumber.url}');
  }

  void _pesanSub(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(pesan), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _fetchSubtitle(SubtitleTrack track, int generation) async {
    // URL utama gagal -> alts VelyDocs berurutan (termasuk playlist .m3u8).
    final headers =
        _video?.headersForSubtitle(track) ?? const <String, String>{};
    final cues = await muatCuesSubtitle(track, headers);
    if (cues.isEmpty) return;
    _subCache[track.url] = cues;
    if (mounted && generation == _subtitleGen) {
      setState(() {
        _cues = cues;
        _cueText = cueAt(cues, _player?.value.position ?? Duration.zero);
      });
      await _terjemahkan(track, cues, generation);
    }
  }

  /// True bila stream baru benar-benar terpasang.
  Future<bool> _switchToStream(
    VideoStream stream, {
    EpisodeVideo? video,
    bool saveQuality = false,
    int? saveServer,
    bool diam = false,
  }) async {
    if (_loading || _switching || stream.url == _stream?.url) return false;
    final videoBaru = video ?? _video;
    if (videoBaru == null) return false;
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
      return false;
    }
    if (hasil.controller == null) {
      // Gagal: playback + posisi lama utuh. Overlay error hanya bila yang
      // lama memang sudah error (tidak ada yang bisa dipertahankan).
      final pesan = hasil.terenkripsi
          ? pesanHlsTerenkripsi
          : 'Pilihan ini belum bisa diputar.';
      if (lama?.value.hasError == true) {
        setState(() {
          _loading = false;
          _error = pesan;
        });
      } else {
        setState(() => _loading = false);
        if (!diam) {
          message(context, AppFailure('$pesan Tetap di pilihan sebelumnya.'));
        }
      }
      return false;
    }
    // Hanya kualitas angka terbukti yang diingat; `Auto` (HLS master)
    // tidak menimpa preferensi kualitas pengguna.
    if (saveQuality && peringkatKualitas(stream.quality) > 0) {
      unawaited(_app.setQuality(stream.quality));
    }
    if (saveServer != null) {
      unawaited(_app.setServerUtama(nomorServerApi(saveServer)));
      // Ganti server manual ke server Sub/Dub ikut diingat sebagai
      // pilihan audio episode berikutnya.
      final audio = videoBaru.audioAktif;
      if (audio.isNotEmpty) unawaited(_app.setAudioPilihan(audio));
    }
    _pasangController(
      ep: _episode,
      controller: hasil.controller!,
      video: videoBaru,
      stream: stream,
      play: playing,
    );
    return true;
  }

  Future<void> _quality(VideoStream stream) async {
    if (_loading || stream.url == _stream?.url) return;
    await _switchToStream(stream, saveQuality: true);
  }

  Future<bool> _switchServer(int nomor, {bool diam = false}) async {
    var video = _video;
    if (video == null || _loading || _mengambilServer) return false;
    var server = video.servers.where((sv) => sv.nomor == nomor).firstOrNull;
    if (server != null && !server.available) return false;
    if (server == null || server.streams.isEmpty) {
      // Stream server lain bisa baru dikirim upstream setelah dipilih
      // lewat `?server=` (VelyDocs v3): ambil ulang episode untuk
      // server itu, bukan menyembunyikan pilihannya.
      final generation = _generation;
      final slug = _episode.slug;
      _mengambilServer = true;
      setState(() => _switchingLabel = 'Server ${nomorServerApi(nomor)}');
      try {
        final segar = await _app.catalog.episode(slug, server: nomor);
        video = segar.denganServerDari(video);
      } catch (e) {
        if (mounted && !diam) message(context, e);
        return false;
      } finally {
        _mengambilServer = false;
        if (mounted && generation == _generation) {
          setState(() => _switchingLabel = null);
        }
      }
      // Episode sudah berganti selagi menunggu: hasilnya dibuang.
      if (!mounted || generation != _generation || slug != _episode.slug) {
        return false;
      }
      server = video.servers.where((sv) => sv.nomor == nomor).firstOrNull;
      if (server == null || server.streams.isEmpty) {
        if (!diam) {
          message(
            context,
            const AppFailure('Stream server ini belum tersedia.'),
          );
        }
        return false;
      }
    }
    final next = video.withServer(nomor);
    final stream =
        pilihStreamUntukKualitas(next.streams, _app.quality) ??
        next.streams.first;
    // Ganti server/audio tidak menimpa preferensi kualitas.
    return _switchToStream(stream, video: next, saveServer: nomor, diam: diam);
  }

  /// Pilihan Sub/Dub: coba tiap server ber-audio itu sampai ada yang
  /// jalan. Pilihan diingat hanya bila berhasil; subtitle mengikuti
  /// server baru (dub tanpa subtitle tampil tanpa overlay).
  Future<void> _switchAudio(String audio) async {
    final video = _video;
    if (video == null || _loading || _mengambilServer) return;
    if (video.audioAktif == audio) return;
    final slug = _episode.slug;
    if (video.availableAudio.contains(audio)) {
      for (final nomor in _nomorServerAudio(video, audio)) {
        if (await _switchServer(nomor, diam: true)) {
          unawaited(_app.setAudioPilihan(audio));
          return;
        }
        if (!mounted || slug != _episode.slug) return;
      }
    }
    if (!mounted) return;
    message(
      context,
      AppFailure('${_namaAudio(audio)} belum bisa diputar untuk episode ini.'),
    );
  }

  /// Opsi kualitas jujur server aktif: HLS master = Auto, varian
  /// playlist yang terbaca = pilihan angka sendiri.
  List<VideoStream> _opsiKualitas() =>
      opsiKualitasPlayer(_video?.streams ?? const [], _playlist.varianPerUrl);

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
          paksaSegar: true,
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
      final video = _video;
      final cadangan = video == null
          ? null
          : cadanganServer(
              video,
            ).where((c) => !_urlDicoba.contains(c.$2.url)).firstOrNull;
      if (cadangan != null) {
        _recovering = true;
        unawaited(
          _switchToStream(
            cadangan.$2,
            video: cadangan.$1,
          ).whenComplete(() => _recovering = false),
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
    // Pindah episode: kirim detik + rayakan gain yang menunggu.
    unawaited(_app.finishWatchSession(pindahEpisode: true));
    unawaited(_persist());
    // Episode lama tetap memutar sampai episode baru siap; gagal = tetap
    // di episode ini (lihat _loadEpisode).
    await _loadEpisode(target: episode);
    _switching = false;
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!mounted) return;
    _hideTimer = Timer(durasiAutoHideKontrol, () {
      if (mounted &&
          _controls &&
          !_locked &&
          _player?.value.isPlaying == true) {
        setState(() => _controls = false);
      }
    });
  }

  void _togglePlay({bool tampilkanKontrol = true}) {
    final player = _player;
    if (player == null) return;
    _inginMain = !player.value.isPlaying;
    _lanjutSaatBalik = false;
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
        _seekHud = '${seconds.abs()}s';
      });
      _seekHudTimer?.cancel();
      _seekHudTimer = Timer(const Duration(milliseconds: 560), () {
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
    _gulirHalaman.dispose();
    _disposed = true;
    _generation++;
    _subtitleGen++;
    unawaited(_persist());
    _saveTimer?.cancel();
    _hideTimer?.cancel();
    _catatanTimer?.cancel();
    _hudTimer?.cancel();
    _seekHudTimer?.cancel();
    _badgeTimer?.cancel();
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
          cues: _cues,
        );
      } else {
        unawaited(player.dispose());
      }
      // Keluar Watch: detik dikirim, tetapi popup hanya tampil bila
      // mini player tidak jalan (tertutup total).
      _app.tandaiWatchAktif(false);
      unawaited(_app.finishWatchSession(pemutarTertutup: !keepMini));
    } else {
      _app.tandaiWatchAktif(false);
      unawaited(_app.finishWatchSession(pemutarTertutup: true));
    }
    if (_brightnessChanged) unawaited(SystemControls.resetBrightness());
    final volumeAwal = _volumeAwal;
    if (volumeAwal != null && volumeAwal > 0) {
      unawaited(
        SystemControls.getVolume().then((sekarang) {
          if (sekarang == 0) unawaited(SystemControls.setVolume(volumeAwal));
        }),
      );
    }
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

  double _aspekVideo() {
    final v = _player?.value;
    if (v == null || !v.isInitialized || v.size.height <= 0) return 16 / 9;
    return v.size.width / v.size.height;
  }

  void _cycleAspect() {
    setState(() {
      _fill = !_fill;
      _aspectBadge = _fill
          ? 'Fill · Penuhi layar, tanpa memotong gambar'
          : 'Fit · Gambar utuh, mengikuti bentuk video';
    });
    _badgeTimer?.cancel();
    _badgeTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _aspectBadge = null);
    });
  }

  /// Durasi transisi fill/fit: smooth dan calm, mati di PiP dan
  /// bila animasi sistem dimatikan.
  Duration get _durasiSkala => _inPip || MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 420);

  /// Kotak pemutar yang rasionya beranimasi halus saat ganti
  /// fill/fit, bukan lompat ke ukuran baru.
  Widget _kotakPlayerAnimasi() => TweenAnimationBuilder<double>(
    tween: Tween(
      end: rasioKotakPlayer(aspekVideo: _aspekVideo(), fill: _fill),
    ),
    duration: _durasiSkala,
    curve: Curves.easeOutCubic,
    builder: (_, rasio, child) => AspectRatio(aspectRatio: rasio, child: child),
    child: _playerArea(),
  );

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
        menutupLayar: true,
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
                      if (mendatar && _fill)
                        SizedBox(
                          height: ukuranLayar.height * 0.72,
                          child: _playerArea(),
                        )
                      else if (mendatar)
                        SizedBox(
                          height: ukuranLayar.height * 0.72,
                          child: Center(child: _kotakPlayerAnimasi()),
                        )
                      else
                        _kotakPlayerAnimasi(),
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
    final episodes = widget.detail.episodes;
    final adaStream = _video?.streams.isNotEmpty ?? false;
    final kualitas = _stream?.quality ?? '';
    final terunduh =
        DownloadManager.instance.byEpisode(_episode.slug)?.done ?? false;
    return ListView(
      controller: _gulirHalaman,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // Disembunyikan (bukan dilepas) saat halaman Balasan terbuka supaya
        // posisi komentar di daftar dan keadaannya tidak hilang.
        Visibility(
          visible: !_modeBalasan,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                judul(anime),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: K.text,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Episode ${_episode.label}',
                style: const TextStyle(color: K.text, fontSize: 17),
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ReaksiEpisode(
                      key: ValueKey(_episode.slug),
                      episodeSlug: _episode.slug,
                    ),
                    if (adaStream) ...[
                      const SizedBox(width: 10),
                      _pilGanti(
                        kualitas.isNotEmpty ? kualitas : 'Auto',
                        'Ganti',
                        (tombol) => _menuPil(tombol, jenis: 'kualitas'),
                      ),
                      if (_video?.adaPilihanAudio ?? false) ...[
                        const SizedBox(width: 10),
                        _pilGanti(
                          _video!.audioAktif.isEmpty
                              ? 'Audio'
                              : _namaAudio(_video!.audioAktif),
                          'Audio',
                          (tombol) => _menuPil(tombol, jenis: 'audio'),
                        ),
                      ],
                      if ((_video?.serverSeaudio.length ?? 0) > 1) ...[
                        const SizedBox(width: 10),
                        _pilGanti(
                          'S${nomorServerApi(_video!.selectedServer)}',
                          'Ganti Server',
                          (tombol) => _menuPil(tombol, jenis: 'server'),
                        ),
                      ],
                      if (_tracks.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        _aksi(
                          KyoraIcons.subtitles,
                          'Subtitle',
                          () => unawaited(_settings(bagian: 'subtitle')),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              ChatTicker(onOpen: () => unawaited(_bukaChatGlobal())),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (adaStream) ...[
                    _aksi(
                      terunduh ? Icons.check_rounded : Icons.arrow_downward,
                      'Download',
                      () => unawaited(_unduhEpisode()),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: _StripEpisode(
                      episodes: episodes,
                      aktif: _episode.slug,
                      entryFor: app.entryFor,
                      onPilih: _switchEpisode,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),
            ],
          ),
        ),
        CommentsSheet(
          key: ValueKey(_episode.slug),
          episodeSlug: _episode.slug,
          animeSlug: widget.detail.anime.slug,
          inline: true,
          sorotAwal: widget.komentarAwal,
          onModeBalasan: _aturModeBalasan,
        ),
      ],
    );
  }

  /// Video dijeda selama chat terbuka, lalu dilanjutkan bila tadi main.
  Future<void> _bukaChatGlobal() async {
    final player = _player;
    final tadiMain = player?.value.isPlaying ?? false;
    if (tadiMain) await player?.pause();
    if (!mounted) return;
    await openPage(context, const GlobalChatScreen(), ringan: true);
    if (mounted && tadiMain && identical(player, _player)) {
      await player?.play();
    }
  }

  void _aturModeBalasan(bool buka) {
    if (!mounted || buka == _modeBalasan) return;
    if (buka && _gulirHalaman.hasClients) {
      _posisiSebelumBalasan = _gulirHalaman.offset;
    }
    setState(() => _modeBalasan = buka);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_gulirHalaman.hasClients) return;
      _gulirHalaman.jumpTo(
        buka
            ? 0
            : _posisiSebelumBalasan.clamp(
                0.0,
                _gulirHalaman.position.maxScrollExtent,
              ),
      );
    });
  }

  /// Pil aksi di bawah judul: bentuk dan warnanya seragam.
  Widget _aksi(IconData ikon, String label, VoidCallback onTap) =>
      FilledButton.tonalIcon(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: K.kartuTipis,
          foregroundColor: K.text,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          textStyle: const TextStyle(fontSize: 12.5),
        ),
        icon: Icon(ikon, size: 17),
        label: Text(label),
      );

  /// Pil dengan bulatan nilai aktif di kiri (kualitas / audio / server).
  /// Popup kecil yang muncul tepat di bawah tombol pil-nya.
  Future<void> _menuPil(BuildContext tombol, {required String jenis}) async {
    final video = _video;
    if (jenis == 'kualitas' && video != null) {
      // Varian master dibaca sekali (cache); sesudah itu menu langsung
      // tampil dengan kualitas asli, bukan label karangan API.
      await _playlist.pastikan(video, video.streams);
      if (!tombol.mounted) return;
    }
    final opsi = <OpsiPemutar>[
      if (jenis == 'server')
        for (final sv in video?.serverSeaudio ?? const <VideoServer>[])
          (
            label: sv.label,
            terpilih: sv.nomor == video?.selectedServer,
            onTap: sv.available ? () => _switchServer(sv.nomor) : null,
          )
      else if (jenis == 'audio')
        for (final audio in const ['sub', 'dub'])
          (
            label: audio == 'dub' ? 'Dub' : 'Sub',
            terpilih: video?.audioAktif == audio,
            onTap:
                (video?.availableAudio.contains(audio) ?? false) ||
                    video?.serverUntukAudio(audio) != null
                ? () => _switchAudio(audio)
                : null,
          )
      else
        for (final stream in _opsiKualitas())
          (
            label: stream.quality,
            terpilih:
                stream.url == _stream?.url &&
                stream.quality == _stream?.quality,
            onTap: () => _quality(stream),
          ),
    ];
    await tampilMenuPilihan(tombol, opsi);
  }

  Widget _pilGanti(
    String nilai,
    String label,
    ValueChanged<BuildContext> onTap,
  ) => Builder(
    builder: (tombol) => _isiPilGanti(nilai, label, () => onTap(tombol)),
  );

  Widget _isiPilGanti(String nilai, String label, VoidCallback onTap) =>
      Material(
        color: K.kartuTipis,
        borderRadius: BorderRadius.circular(50),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .08),
                    shape: BoxShape.circle,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      nilai,
                      style: const TextStyle(
                        color: K.text,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(color: K.text, fontSize: 12.5),
                ),
              ],
            ),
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
                    _PilError(label: 'Coba Lagi', onTap: _cobaLagi),
                    if (banyakResolusi) ...[
                      const SizedBox(width: 10),
                      _PilError(
                        label: 'Ganti Resolusi',
                        onTap: () => unawaited(_settings()),
                      ),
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
    final buffering =
        _loading || (value?.isBuffering == true && _error == null);
    if (_noStream && !_fullscreen && !_inPip) {
      // NoStreamPanel Kotlin: 220dp hitam, bukan overlay error.
      return Container(
        height: 220,
        color: Colors.black,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              KyoraIcons.brokenImage,
              color: Colors.white.withValues(alpha: .45),
              size: 28,
            ),
            const SizedBox(height: 10),
            Text(
              'The video file for this episode is not available',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .8),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Reload, or pick another episode below.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .5),
                fontSize: 10.5,
              ),
            ),
            const SizedBox(height: 14),
            Material(
              color: Colors.white.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _cobaLagi,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(
                    'Muat Ulang',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Material(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final persenBuffer = duration.inMilliseconds > 0
              ? (fraksiBuffered(value?.buffered ?? const [], duration) * 100)
                    .toInt()
                    .clamp(0, 100)
              : -1;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (player != null && value!.isInitialized)
                Center(
                  child: Builder(
                    builder: (_) {
                      // Fit: gambar utuh sebesar mungkin di kotak.
                      // Fill: diregangkan memenuhi kotak. Ukurannya
                      // beranimasi di antara keduanya saat diganti.
                      final aspek = value.aspectRatio;
                      var fitW = width;
                      var fitH = width / aspek;
                      if (fitH > height) {
                        fitH = height;
                        fitW = height * aspek;
                      }
                      return AnimatedContainer(
                        duration: _durasiSkala,
                        curve: Curves.easeOutCubic,
                        width: _fill ? width : fitW,
                        height: _fill ? height : fitH,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            width: value.size.width,
                            height: value.size.height,
                            child: VideoPlayer(player),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (_inPip || _locked) return;
                  final dragAt = _dragSelesaiAt;
                  if (dragAt != null &&
                      DateTime.now().difference(dragAt).inMilliseconds <= 250) {
                    return;
                  }
                  setState(() => _controls = !_controls);
                  if (_controls) _scheduleHide();
                },
                onDoubleTapDown: (details) {
                  if (_inPip || _locked) return;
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
                onPanEnd: (_) => _dragSelesaiAt = DateTime.now(),
                onPanCancel: () => _dragSelesaiAt = DateTime.now(),
              ),
              // Memuat besar hanya saat kontrol sembunyi/terkunci; bila
              // kontrol tampil indikator menyatu di tombol putar (Kotlin).
              if (buffering &&
                  _error == null &&
                  (!_controls || _locked) &&
                  _switchingLabel == null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LoadingVideo(size: 68),
                      const SizedBox(height: 12),
                      Text(
                        persenBuffer > 0
                            ? 'Memuat $persenBuffer%'
                            : 'Memuat video…',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .75),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_error != null && !_inPip) _overlayError(),
              if (_error == null)
                IgnorePointer(
                  ignoring: !_controls || _locked || _inPip,
                  child: AnimatedOpacity(
                    opacity: (_controls && !_locked && !_inPip) ? 1 : 0,
                    duration: _inPip || MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Stack(
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 104,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.black.withValues(alpha: .55),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 104,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black.withValues(alpha: .6),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          left: 12,
                          right: 12,
                          child: Row(
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: PilJudul(
                                    teks:
                                        'Ep ${_episode.label} - ${judul(widget.detail.anime)}',
                                    ikon: KyoraIcons.playArrow,
                                    lebarMaks: 280,
                                    onTap: () {
                                      if (_fullscreen) {
                                        _setFullscreen(false);
                                      } else {
                                        Navigator.pop(context);
                                      }
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (_fullscreen) ...[
                                TombolPemutar(
                                  label: 'Kunci layar',
                                  icon: KyoraIcons.lock,
                                  ukuran: 36,
                                  onTap: () => setState(() => _locked = true),
                                ),
                                const SizedBox(width: 6),
                                if (widget.detail.episodes.isNotEmpty) ...[
                                  TombolPemutar(
                                    label: 'Daftar episode',
                                    icon: KyoraIcons.playlistPlay,
                                    ukuran: 36,
                                    onTap: _episodeSheet,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                              ],
                              TombolPemutar(
                                label: 'Pengaturan player',
                                icon: KyoraIcons.highQuality,
                                ukuran: 36,
                                onTap: () => unawaited(_settings()),
                              ),
                              const SizedBox(width: 6),
                              PilPemutar(
                                label: 'Kecepatan tetap',
                                icon: KyoraIcons.speed,
                                teks: '${formatKecepatanPlayer(_speed)}×',
                                aktif: (_speed - 1).abs() > 0.01,
                                onTap: _kecepatanSheet,
                              ),
                              const SizedBox(width: 6),
                              TombolPemutar(
                                label: 'Ukuran layar',
                                icon: KyoraIcons.aspectRatio,
                                ukuran: 36,
                                onTap: _cycleAspect,
                              ),
                              const SizedBox(width: 6),
                              TombolPemutar(
                                label: 'Layar penuh',
                                icon: _fullscreen
                                    ? KyoraIcons.fullscreenExit
                                    : KyoraIcons.fullscreen,
                                ukuran: 36,
                                onTap: () => _setFullscreen(!_fullscreen),
                              ),
                            ],
                          ),
                        ),
                        Positioned.fill(
                          child: Center(
                            child: AnimatedScale(
                              scale: _controls ? 1 : .86,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 260),
                              curve: Curves.easeOutBack,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TombolPemutar(
                                    label: 'Episode sebelumnya',
                                    icon: KyoraIcons.skipPrevious,
                                    ukuran: 48,
                                    ikon: 28,
                                    onTap: _adjacent(-1) == null
                                        ? null
                                        : () => _switchEpisode(_adjacent(-1)!),
                                  ),
                                  const SizedBox(width: 30),
                                  Tooltip(
                                    message: value?.isPlaying == true
                                        ? 'Jeda'
                                        : 'Putar',
                                    child: Material(
                                      color: Colors.transparent,
                                      shape: const CircleBorder(),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: _togglePlay,
                                        child: Container(
                                          width: 64,
                                          height: 64,
                                          decoration: const BoxDecoration(
                                            color: Colors.white,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Center(
                                            child: buffering
                                                ? const LoadingVideo(size: 40)
                                                : IkonBerganti(
                                                    icon:
                                                        value?.isPlaying == true
                                                        ? KyoraIcons.pause
                                                        : KyoraIcons.playArrow,
                                                    color: Colors.black,
                                                    size: 27,
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 30),
                                  TombolPemutar(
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
                        ),
                        Positioned(
                          bottom: 8,
                          left: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: K.sheetSurface.withValues(alpha: .78),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  formatWaktuPlayer(position),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: .9),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: SeekBarPemutar(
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
                                const SizedBox(width: 11),
                                Text(
                                  duration > Duration.zero
                                      ? formatWaktuPlayer(duration)
                                      : '--:--',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: .9),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_error == null && !_inPip && !_locked)
                Positioned(
                  right: 16,
                  bottom: _controls ? 104 : 56,
                  child: Builder(
                    builder: (context) {
                      final aktif = _video?.skip.aktifPada(
                        _player?.value.position ?? Duration.zero,
                      );
                      return TombolSkip(
                        label: aktif == null
                            ? null
                            : aktif.$1 == 'intro'
                            ? 'Lewati Intro'
                            : 'Lewati Outro',
                        onTap: () {
                          if (aktif == null) return;
                          unawaited(
                            _seekTo(
                              Duration(
                                milliseconds: (aktif.$2.selesai * 1000).round(),
                              ),
                              sample: false,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              SubtitlePemutar(
                teks: _cueText,
                skala: _app.preferences.getDouble('sub_ukuran') ?? 1,
                gaya: _app.preferences.getString('sub_tampilan') ?? 'bayangan',
              ),
              Positioned(
                top: 60,
                left: 0,
                right: 0,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: _durasiSkala,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, -.35),
                          end: Offset.zero,
                        ).animate(anim),
                        child: ScaleTransition(
                          scale: Tween(begin: .92, end: 1.0).animate(anim),
                          child: child,
                        ),
                      ),
                    ),
                    child: _aspectBadge == null
                        ? const SizedBox.shrink()
                        : Container(
                            key: ValueKey(_aspectBadge),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: K.sheetSurface.withValues(alpha: .92),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 8,
                              children: [
                                const Icon(
                                  KyoraIcons.aspectRatio,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                Flexible(
                                  child: Text(
                                    _aspectBadge!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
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
                    padding: const EdgeInsets.symmetric(horizontal: 30),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .5),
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
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (_locked && !_inPip)
                Positioned(
                  left: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: TombolPemutar(
                      label: 'Buka kunci',
                      icon: KyoraIcons.lockOpen,
                      ukuran: 40,
                      onTap: () {
                        setState(() {
                          _locked = false;
                          _controls = true;
                        });
                        _scheduleHide();
                      },
                    ),
                  ),
                ),
              if (_switchingLabel != null && !_inPip)
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: .74),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const LoadingVideo(size: 64),
                          const SizedBox(height: 12),
                          Text(
                            'Memuat $_switchingLabel',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sebentar ya, episode barunya sedang disiapkan…',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .72),
                              fontSize: 11,
                            ),
                          ),
                        ],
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

  /// Sheet pengaturan player: Quality (Auto/varian asli), Audio
  /// Sub/Dub bila tersedia, Server (termasuk yang tidak tersedia,
  /// nonaktif), Subtitle.
  Future<void> _settings({String? bagian}) async {
    _hideTimer?.cancel();
    final video = _video;
    if (video != null) {
      await _playlist.pastikan(video, video.streams);
      if (!mounted) return;
    }
    final streams = _opsiKualitas();
    final servers = video?.serverSeaudio ?? const <VideoServer>[];
    tampilPengaturanPemutar(
      pratinjau: (judul, label) {
        if (judul != 'Gaya sub') return null;
        final kode = gayaSubtitle.firstWhere((g) => g.$2 == label).$1;
        return TeksSubtitle('Halo, Kyora!', huruf: 15, gaya: kode);
      },
      context,
      awal: bagian == 'subtitle'
          ? 'Subtitle'
          : bagian == 'server'
          ? 'Server'
          : bagian == 'audio'
          ? 'Audio'
          : 'Quality',
      onTutup: () {
        if (mounted) _scheduleHide();
      },
      tab: [
        (
          judul: 'Quality',
          opsi: [
            for (final stream in streams)
              (
                label: stream.quality,
                terpilih:
                    stream.url == _stream?.url &&
                    stream.quality == _stream?.quality,
                onTap: () => _quality(stream),
              ),
          ],
        ),
        if (video?.adaPilihanAudio ?? false)
          (
            judul: 'Audio',
            opsi: [
              for (final audio in const ['sub', 'dub'])
                (
                  label: audio == 'dub' ? 'Dub' : 'Sub',
                  terpilih: video?.audioAktif == audio,
                  onTap:
                      (video?.availableAudio.contains(audio) ?? false) ||
                          video?.serverUntukAudio(audio) != null
                      ? () => _switchAudio(audio)
                      : null,
                ),
            ],
          ),
        if (servers.length > 1)
          (
            judul: 'Server',
            opsi: [
              for (final sv in servers)
                (
                  label: sv.label,
                  terpilih: sv.nomor == video?.selectedServer,
                  onTap: sv.available ? () => _switchServer(sv.nomor) : null,
                ),
            ],
          ),
        if (_tracks.isNotEmpty)
          (
            judul: 'Subtitle',
            opsi: [
              (
                label: 'Off',
                terpilih: _subtitle == null,
                onTap: () => setState(() {
                  _subtitleOff = true;
                  _indoAktif = false;
                  _subtitle = null;
                  _subtitleGen++;
                  _cues = const [];
                  _cueText = '';
                }),
              ),
              for (final track in _tracks)
                (
                  label: track.label,
                  terpilih: _subtitle?.url == track.url && !_indoAktif,
                  onTap: () => _pilihSubtitle(track, indo: false),
                ),
              if (_adaPilihanKyora)
                (
                  label: 'Indonesia (Kyora)',
                  terpilih: _indoAktif,
                  onTap: () {
                    if (_app.user == null) {
                      _pesanSub('Login dulu untuk memakai subtitle Kyora.');
                      return;
                    }
                    final sumber = _sumberKyora!;
                    _pilihSubtitle(sumber, indo: true);
                  },
                ),
            ],
          ),
        if (_tracks.isNotEmpty) ...[
          (
            judul: 'Ukuran sub',
            opsi: [
              for (final u in const [
                (0.8, 'Kecil'),
                (1.0, 'Sedang'),
                (1.25, 'Besar'),
                (1.5, 'Sangat besar'),
              ])
                (
                  label: u.$2,
                  terpilih:
                      (_app.preferences.getDouble('sub_ukuran') ?? 1) == u.$1,
                  onTap: () async {
                    await _app.preferences.setDouble('sub_ukuran', u.$1);
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
          (
            judul: 'Gaya sub',
            opsi: [
              for (final g in gayaSubtitle)
                (
                  label: g.$2,
                  terpilih:
                      (_app.preferences.getString('sub_tampilan') ??
                          'bayangan') ==
                      g.$1,
                  onTap: () async {
                    await _app.preferences.setString('sub_tampilan', g.$1);
                    if (mounted) setState(() {});
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// Popup kecepatan: bentuk pil yang sama dengan popup Server.
  void _kecepatanSheet() {
    _hideTimer?.cancel();
    tampilPengaturanPemutar(
      context,
      onTutup: () {
        if (mounted) _scheduleHide();
      },
      tab: [
        (
          judul: 'Kecepatan',
          opsi: [
            for (final nilai in const [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0])
              (
                label: '${formatKecepatanPlayer(nilai)}×',
                terpilih: (nilai - _speed).abs() < 0.01,
                onTap: () {
                  _player?.setPlaybackSpeed(nilai);
                  unawaited(_app.setPlaybackSpeed(nilai));
                  setState(() => _speed = nilai);
                },
              ),
          ],
        ),
      ],
    );
  }

  /// Sheet daftar episode: kepala berikon + satu kartu per episode.
  void _episodeSheet() {
    _hideTimer?.cancel();
    final episodes = widget.detail.episodes;
    showKyoraSheet<void>(
      context,
      builder: (sheet) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            KepalaSheetPemutar(
              ikon: Icons.playlist_play_rounded,
              judul: 'Pilih episode',
              subjudul: '${episodes.length} episode',
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: episodes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final ep = episodes[i];
                  return BarisPilihanPemutar(
                    label: 'Episode ${ep.label}',
                    terpilih: ep.slug == _episode.slug,
                    onTap: () {
                      Navigator.pop(sheet);
                      _switchEpisode(ep);
                    },
                  );
                },
              ),
            ),
          ],
        ),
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
    final sorted =
        semuaStreamUnduh(video, video.selectedServer, audio: video.audioAktif)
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
      poster: widget.detail.anime.poster,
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
    final masuk = pilihan.episodes.length - gagal;
    message(
      context,
      AppFailure(
        masuk > 0
            ? 'Downloading $masuk episodes · ${pilihan.kualitas}'
            : 'That episode is already on this phone',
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
    return i < 2 ? 0 : (i - 2) * 60.0;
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
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, i) {
        final ep = widget.episodes[i];
        final aktif = ep.slug == widget.aktif;
        final entry = widget.entryFor(ep.slug);
        // Semua ubin seukuran; bedanya hanya isi dan cincin progres.
        final progres = entry == null
            ? 0.0
            : entry.completed
            ? 1.0
            : entry.progress;
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(50),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            width: 52,
            decoration: BoxDecoration(
              color: aktif ? K.accent.withValues(alpha: .24) : K.kartuTipis,
            ),
            child: InkWell(
              onTap: widget.onPilih == null ? null : () => widget.onPilih!(ep),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    ep.label,
                    style: TextStyle(
                      color: aktif ? Colors.white : K.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  // Progres tonton: cincin di dalam ubin bulat.
                  if (!aktif && progres > 0)
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: CircularProgressIndicator(
                          value: progres,
                          strokeWidth: 3,
                          strokeCap: StrokeCap.round,
                          color: K.accent,
                          backgroundColor: K.accent.withValues(alpha: .18),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Pil judul + kembali persis TopControls Kotlin.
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

/// Pil putih overlay error — port `PillButton` Kotlin (radius 12,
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
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.black,
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ),
  );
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
