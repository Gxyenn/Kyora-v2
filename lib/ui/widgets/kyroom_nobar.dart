import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/config.dart';
import '../../core/system_controls.dart';
import '../../data/models.dart';
import '../../data/subtitle_parser.dart';
import '../../state/app_state.dart';
import '../../state/kyroom_session.dart';
import '../kyora_icons.dart';
import '../theme.dart';
import 'common.dart';
import 'pemutar_ui.dart';

/// Panel video nobar di Kyroom. Pemutar milik [KyroomSession] (bertahan
/// saat halaman diperkecil ke mini player); panel ini hanya permukaan
/// kontrolnya: subtitle, daftar episode, gestur, PiP, kualitas/server,
/// kecepatan, kunci layar, layar penuh — sama seperti pemutar solo,
/// tetapi kendali putar hanya untuk pemegang kendali room.
class PanelNobar extends StatefulWidget {
  const PanelNobar({
    super.key,
    required this.sesi,
    required this.besar,
    required this.onBesar,
  });

  final KyroomSession sesi;
  final bool besar;
  final ValueChanged<bool> onBesar;

  @override
  State<PanelNobar> createState() => _PanelNobarState();
}

class _PanelNobarState extends State<PanelNobar> {
  bool _kontrol = true;
  bool _kunci = false;
  bool _fill = false;
  bool _diPip = false;
  bool _janganAutoEnter = false;
  DateTime? _pipAkanMasukAt;
  Timer? _timerSembunyi;
  Timer? _timerHud;
  Timer? _timerSeekHud;
  Timer? _timerTahan;
  String? _hudLabel;
  double _hudNilai = 0;
  IconData? _hudIkon;
  String? _seekHud;
  bool _seekHudMaju = true;
  bool? _tahanMaju;
  bool _tahanDuluMain = false;
  double _kecerahan = 0.5;
  double _volume = 1;
  bool _kecerahanBerubah = false;
  bool _seretKiri = false;
  double _basisKecerahan = 0.5, _basisVolume = 1, _akumY = 0;
  String? _tandaPlatform;

  // Subtitle eksternal (VTT/SRT), pilihan per episode seperti Watch.
  List<SubtitleTrack> _tracks = const [];
  SubtitleTrack? _subtitle;
  bool _subtitleOff = false;
  List<SubtitleCue> _cues = const [];
  int _subtitleGen = 0;
  final Map<String, List<SubtitleCue>> _subCache = {};
  String? _kunciSubtitle;

  KyroomSession get sesi => widget.sesi;
  bool get pegang => sesi.sayaPengendali;

  @override
  void initState() {
    super.initState();
    sesi.addListener(_sesiBerubah);
    SystemControls.pasangHandlerPip(
      onModeChanged: _tanganiModePip,
      onAction: _tanganiAksiPip,
      onWillEnter: () => _pipAkanMasukAt = DateTime.now(),
    );
    unawaited(
      SystemControls.isInPip().then((diPip) {
        if (mounted && diPip) _tanganiModePip(true);
      }),
    );
    unawaited(SystemControls.getBrightness().then((v) => _kecerahan = v));
    unawaited(SystemControls.getVolume().then((v) => _volume = v));
    _segarkanSubtitle();
    _jadwalSembunyi();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sinkronPlatform());
  }

  @override
  void dispose() {
    sesi.removeListener(_sesiBerubah);
    _timerSembunyi?.cancel();
    _timerHud?.cancel();
    _timerSeekHud?.cancel();
    _timerTahan?.cancel();
    if (_kecerahanBerubah) {
      unawaited(SystemControls.resetBrightness());
    }
    // Lepas persenjataan PiP nobar; pemutar solo (bila dibuka sesudah
    // ini) memasang keadaannya sendiri. Saat masuk PiP panel memang
    // dipasang ulang oleh ruang, jadi jangan lucuti panel popup-nya.
    if (!sesi.diPip) {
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
    }
    super.dispose();
  }

  void _sesiBerubah() {
    if (!mounted) return;
    _segarkanSubtitle();
    _sinkronPlatform();
    setState(() {});
  }

  /* -------------------------------------------------------------- subtitle */

  void _segarkanSubtitle() {
    final video = sesi.videoNobar;
    final stream = sesi.streamNobar;
    final kunci = '${sesi.room?.nobar?.eps}|${stream?.url}';
    if (kunci == _kunciSubtitle) return;
    _kunciSubtitle = kunci;
    _tracks = video?.subtitlesFor(stream) ?? const [];
    _subtitleOff = false;
    _pilihSubtitle();
  }

  void _pilihSubtitle() {
    _subtitleGen++;
    if (_tracks.isEmpty || _subtitleOff) {
      _subtitle = null;
      _cues = const [];
      return;
    }
    final prev = _subtitle?.url;
    _subtitle =
        _tracks.where((t) => t.url == prev).firstOrNull ??
        _tracks.where((t) => t.lang == 'id').firstOrNull ??
        _tracks.where((t) => t.isDefault).firstOrNull ??
        _tracks.first;
    final track = _subtitle!;
    final cached = _subCache[track.url];
    if (cached != null) {
      _cues = cached;
      return;
    }
    _cues = const [];
    unawaited(_ambilSubtitle(track, _subtitleGen));
  }

  Future<void> _ambilSubtitle(SubtitleTrack track, int generasi) async {
    try {
      final headers =
          sesi.videoNobar?.headersForSubtitle(track) ??
          const <String, String>{};
      final res = await http
          .get(Uri.parse(track.url), headers: headers)
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300) return;
      final cues = parseSubtitle(res.body);
      _subCache[track.url] = cues;
      if (mounted && generasi == _subtitleGen) {
        setState(() => _cues = cues);
      }
    } catch (_) {
      // Subtitle gagal dimuat: video tetap berjalan tanpa overlay.
    }
  }

  /* ------------------------------------------------------------------- PiP */

  bool get _sedangMasukPip =>
      _diPip ||
      (_pipAkanMasukAt != null &&
          DateTime.now().difference(_pipAkanMasukAt!) <
              const Duration(seconds: 3));

  void _tanganiModePip(bool diPip) {
    if (!mounted) return;
    _pipAkanMasukAt = null;
    setState(() {
      _diPip = diPip;
      _kontrol = !diPip;
      if (diPip) _hudLabel = null;
    });
    sesi.aturDiPip(diPip);
    if (diPip) {
      _timerSembunyi?.cancel();
      // Di dalam PiP video tetap terlihat: sesi tidak dianggap sembunyi.
      sesi.aturAplikasiTerlihat(true);
    } else {
      _jadwalSembunyi();
    }
    _sinkronPlatform(paksa: true);
  }

  void _tanganiAksiPip(String aksi) {
    if (!mounted || !pegang) return;
    switch (aksi) {
      case 'playPause':
        sesi.togglePutarNobar();
      case 'next':
        final next = sesi.episodeTetangga(1);
        if (next != null) sesi.pindahEpisode(next);
      case 'prev':
        final prev = sesi.episodeTetangga(-1);
        if (prev != null) sesi.pindahEpisode(prev);
    }
    _sinkronPlatform(paksa: true);
  }

  /// Sinkronkan keep-screen + persenjataan PiP ke native.
  void _sinkronPlatform({bool paksa = false}) {
    final p = sesi.pemutar;
    final siap = p?.initialized ?? false;
    final main = p?.playing ?? false;
    final (rasioW, rasioH) = rasioPip(p?.size.width ?? 16, p?.size.height ?? 9);
    final autoEnter =
        !_janganAutoEnter &&
        sesi.penuh &&
        bolehAutoEnterPip(
          inginMain: sesi.inginMain,
          terinisialisasi: siap,
          adaError: sesi.galatNobar != null,
          selesai: p?.completed ?? false,
        );
    final tanda =
        '$autoEnter|$main|${pegang && sesi.episodeTetangga(1) != null}'
        '|${pegang && sesi.episodeTetangga(-1) != null}|$rasioW:$rasioH';
    if (!paksa && tanda == _tandaPlatform) return;
    _tandaPlatform = tanda;
    // Halaman room penuh menahan layar (FLAG_KEEP_SCREEN_ON RuangKyroom
    // Kotlin); overlay yang melepasnya saat diperkecil/keluar.
    unawaited(
      SystemControls.setPipState(
        autoEnter: autoEnter,
        isPlaying: main,
        hasNext: pegang && sesi.episodeTetangga(1) != null,
        hasPrev: pegang && sesi.episodeTetangga(-1) != null,
        aspectWidth: rasioW,
        aspectHeight: rasioH,
      ),
    );
  }

  Future<void> _masukPip() async {
    final p = sesi.pemutar;
    if (p == null || _sedangMasukPip) return;
    final didukung = await SystemControls.isPipSupported();
    if (!mounted) return;
    if (!didukung) {
      message(context, 'Picture-in-Picture tidak didukung di perangkat ini.');
      return;
    }
    _pipAkanMasukAt = DateTime.now();
    final (rasioW, rasioH) = rasioPip(p.size.width, p.size.height);
    final ok = await SystemControls.enterPip(
      isPlaying: p.playing,
      hasNext: pegang && sesi.episodeTetangga(1) != null,
      hasPrev: pegang && sesi.episodeTetangga(-1) != null,
      aspectWidth: rasioW,
      aspectHeight: rasioH,
    );
    if (!ok) {
      _pipAkanMasukAt = null;
      _janganAutoEnter = true;
      if (mounted) message(context, 'Gagal masuk Picture-in-Picture.');
    }
  }

  /* --------------------------------------------------------------- gestur */

  void _jadwalSembunyi() {
    _timerSembunyi?.cancel();
    _timerSembunyi = Timer(const Duration(milliseconds: 4200), () {
      if (mounted && _kontrol && !_kunci && (sesi.pemutar?.playing ?? false)) {
        setState(() => _kontrol = false);
      }
    });
  }

  void _tampilKontrol() {
    if (!_kontrol) setState(() => _kontrol = true);
    _jadwalSembunyi();
  }

  void _seekBy(int detik) {
    final p = sesi.pemutar;
    if (p == null || !pegang) return;
    sesi.cariNobar(p.position.inMilliseconds + detik * 1000);
    setState(() {
      _seekHudMaju = detik > 0;
      _seekHud = '${detik.abs()}s';
    });
    _timerSeekHud?.cancel();
    _timerSeekHud = Timer(const Duration(milliseconds: 560), () {
      if (mounted) setState(() => _seekHud = null);
    });
    _tampilKontrol();
  }

  void _hud(String label, double nilai, IconData ikon) {
    setState(() {
      _hudLabel = label;
      _hudNilai = fraksiHud(nilai);
      _hudIkon = ikon;
    });
    _timerHud?.cancel();
    _timerHud = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _hudLabel = null);
    });
  }

  void _mulaiSeret(DragStartDetails d, double lebar) {
    _seretKiri = d.localPosition.dx < lebar / 2;
    _basisKecerahan = _kecerahan;
    _basisVolume = _volume;
    _akumY = 0;
  }

  void _ubahSeret(DragUpdateDetails d, double tinggi) {
    if (tinggi <= 0 || _tahanMaju != null) return;
    if (d.delta.dy.abs() < d.delta.dx.abs()) return;
    _akumY += d.delta.dy;
    final delta = -_akumY / tinggi * 0.55;
    if (_seretKiri) {
      final nilai = (_basisKecerahan + delta).clamp(0.02, 1.0);
      _kecerahan = nilai;
      _kecerahanBerubah = true;
      unawaited(SystemControls.setBrightness(nilai));
      _hud('Kecerahan', nilai, KyoraIcons.brightness6);
    } else {
      final nilai = (_basisVolume + delta).clamp(0.0, 1.0);
      _volume = nilai;
      unawaited(SystemControls.setVolume(nilai));
      _hud(
        'Volume',
        nilai,
        volumeBisu(nilai) ? KyoraIcons.volumeOff : KyoraIcons.volumeUp,
      );
    }
  }

  /// Tahan lama (pengendali saja): kanan 2x, kiri mundur 2x.
  void _mulaiTahan(bool maju) {
    final p = sesi.pemutar;
    if (p == null || !pegang || !p.initialized) return;
    _timerSembunyi?.cancel();
    setState(() {
      _tahanMaju = maju;
      _kontrol = false;
    });
    if (maju) {
      unawaited(p.setSpeed(2));
    } else {
      _tahanDuluMain = p.playing;
      unawaited(p.pause());
      _timerTahan?.cancel();
      _timerTahan = Timer.periodic(const Duration(milliseconds: 250), (_) {
        final kini = sesi.pemutar;
        if (kini == null) return;
        final tujuan = kini.position - const Duration(milliseconds: 500);
        unawaited(kini.seekTo(tujuan < Duration.zero ? Duration.zero : tujuan));
      });
    }
  }

  void _hentikanTahan() {
    final maju = _tahanMaju;
    if (maju == null) return;
    _timerTahan?.cancel();
    _timerTahan = null;
    if (mounted) setState(() => _tahanMaju = null);
    final p = sesi.pemutar;
    if (p == null) return;
    unawaited(p.setSpeed(sesi.room?.nobar?.speed ?? 1));
    if (!maju && _tahanDuluMain) unawaited(p.play());
    // Posisi akhir tahan dilaporkan ke room sekali.
    if (pegang) sesi.cariNobar(p.position.inMilliseconds);
  }

  /* ----------------------------------------------------------------- sheet */

  void _pengaturan() {
    final video = sesi.videoNobar;
    if (video == null) return;
    showModalBottomSheet<void>(
      context: konteksDialogKyora(context),
      backgroundColor: K.sheetSurface,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (s) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(s).height * .78,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
            children: [
              const KepalaSheetPemutar(
                ikon: KyoraIcons.settings,
                judul: 'Pengaturan Video',
                subjudul: 'Server, resolusi, subtitle, dan kecepatan',
              ),
              const _JudulSheet('Server'),
              for (final sv in video.servers) ...[
                BarisPilihanPemutar(
                  label: sv.name,
                  keterangan: sv.streams.isEmpty ? 'Tidak tersedia' : '',
                  terpilih: sv.nomor == video.selectedServer,
                  aktif: sv.streams.isNotEmpty,
                  onTap: () {
                    Navigator.pop(s);
                    final hasil = pilihEpisodeServer(
                      video.withServer(sv.nomor),
                      context.read<AppState>().quality,
                      sv.nomor,
                    );
                    unawaited(
                      sesi.gantiSumber(server: sv.nomor, stream: hasil.$2),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
              const _JudulSheet('Resolusi'),
              for (final st in video.streams) ...[
                BarisPilihanPemutar(
                  label: st.quality,
                  terpilih: st.url == sesi.streamNobar?.url,
                  onTap: () {
                    Navigator.pop(s);
                    unawaited(sesi.gantiSumber(stream: st));
                  },
                ),
                const SizedBox(height: 8),
              ],
              const _JudulSheet('Subtitle'),
              BarisPilihanPemutar(
                label: 'Mati',
                terpilih: _subtitle == null,
                onTap: () {
                  Navigator.pop(s);
                  setState(() {
                    _subtitleOff = true;
                    _pilihSubtitle();
                  });
                },
              ),
              const SizedBox(height: 8),
              for (final t in _tracks) ...[
                BarisPilihanPemutar(
                  label: t.label,
                  terpilih: _subtitle?.url == t.url,
                  onTap: () {
                    Navigator.pop(s);
                    setState(() {
                      _subtitleOff = false;
                      _subtitle = t;
                      _pilihSubtitle();
                    });
                  },
                ),
                const SizedBox(height: 8),
              ],
              if (pegang) ...[
                const _JudulSheet('Kecepatan'),
                for (final k in const [0.75, 1.0, 1.25, 1.5, 2.0]) ...[
                  BarisPilihanPemutar(
                    label: '${k}x',
                    terpilih: sesi.room?.nobar?.speed == k,
                    onTap: () {
                      Navigator.pop(s);
                      sesi.aturKecepatanNobar(k);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _daftarEpisode() {
    final daftar = sesi.daftarEpisode;
    if (daftar.isEmpty) return;
    showModalBottomSheet<void>(
      context: konteksDialogKyora(context),
      backgroundColor: K.sheetSurface,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (s) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(s).height * .72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: KepalaSheetPemutar(
                  ikon: KyoraIcons.playlistPlay,
                  judul: 'Daftar Episode',
                  subjudul: '${daftar.length} episode',
                ),
              ),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 64,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: daftar.length,
                  itemBuilder: (_, i) {
                    final e = daftar[i];
                    final aktif = e.slug == sesi.room?.nobar?.eps;
                    return Material(
                      color: aktif
                          ? K.accent.withValues(alpha: .22)
                          : Colors.white.withValues(alpha: .05),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: pegang && !aktif
                            ? () {
                                Navigator.pop(s);
                                sesi.pindahEpisode(e);
                              }
                            : null,
                        child: Center(
                          child: Text(
                            e.label,
                            style: TextStyle(
                              color: aktif ? Colors.white : K.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /* ------------------------------------------------------------------ build */

  static String _jam(int ms) {
    final d = Duration(milliseconds: ms);
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _tombol(
    IconData ikon,
    String label,
    VoidCallback? onTap, {
    double ukuran = 20,
  }) => IconButton(
    tooltip: label,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: Icon(
      ikon,
      size: ukuran,
      color: onTap == null ? Colors.white38 : Colors.white,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = sesi.pemutar;
    final isi = ColoredBox(
      color: Colors.black,
      child: sesi.galatNobar != null && p == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      sesi.galatNobar!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: sesi.cobaLagiNobar,
                    child: const Text('Retry'),
                  ),
                  if (sesi.sayaHost)
                    TextButton(
                      onPressed: sesi.hentikanNobar,
                      child: const Text('Close video'),
                    ),
                ],
              ),
            )
          : p == null || p.controller == null
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LoadingVideo(size: 60),
                  SizedBox(height: 12),
                  Text(
                    'Preparing video…',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                ],
              ),
            )
          : ListenableBuilder(
              listenable: p.listenable,
              builder: (_, _) => _pemutar(p),
            ),
    );
    if (widget.besar || _diPip) return SizedBox.expand(child: isi);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(aspectRatio: 16 / 9, child: isi),
    );
  }

  /// Susunan sama dengan pemutar Watch: pil judul + tombol atas, tombol
  /// putar di tengah, dan pil waktu + seekbar di bawah. Kendali putar hanya
  /// untuk pemegang kendali room.
  List<Widget> _kontrolPemutar(
    NobarPlayer p,
    int pos,
    int total,
    Episode? sebelum,
    Episode? berikut,
  ) {
    const celah = SizedBox(width: 6);
    final gayaWaktu = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w500,
      color: Colors.white.withValues(alpha: .9),
    );
    return [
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
                  teks: 'Nobar',
                  onTap: () => widget.besar
                      ? widget.onBesar(false)
                      : Navigator.maybePop(context),
                ),
              ),
            ),
            if (widget.besar) ...[
              celah,
              TombolPemutar(
                label: 'Kunci layar',
                icon: KyoraIcons.lock,
                ukuran: 32,
                onTap: () => setState(() {
                  _kunci = true;
                  _kontrol = false;
                }),
              ),
            ],
            if (sesi.daftarEpisode.isNotEmpty) ...[
              celah,
              TombolPemutar(
                label: 'Daftar episode',
                icon: KyoraIcons.playlistPlay,
                ukuran: 32,
                onTap: _daftarEpisode,
              ),
            ],
            celah,
            TombolPemutar(
              label: 'Picture-in-Picture',
              icon: KyoraIcons.pictureInPictureAlt,
              ukuran: 32,
              onTap: _masukPip,
            ),
            celah,
            PilPemutar(
              label: 'Ukuran layar',
              icon: KyoraIcons.aspectRatio,
              teks: _fill ? 'FILL' : 'FIT',
              onTap: () => setState(() => _fill = !_fill),
            ),
            celah,
            TombolPemutar(
              label: 'Resolusi',
              icon: KyoraIcons.highQuality,
              ukuran: 32,
              onTap: _pengaturan,
            ),
            if (sesi.sayaHost) ...[
              celah,
              TombolPemutar(
                label: 'Close video',
                icon: KyoraIcons.close,
                ukuran: 32,
                onTap: sesi.hentikanNobar,
              ),
            ],
          ],
        ),
      ),
      if (pegang)
        Positioned.fill(
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TombolPemutar(
                  label: 'Episode sebelumnya',
                  icon: KyoraIcons.skipPrevious,
                  ukuran: 48,
                  ikon: 28,
                  onTap: sebelum == null
                      ? null
                      : () => sesi.pindahEpisode(sebelum),
                ),
                const SizedBox(width: 30),
                TombolPemutar(
                  label: sesi.inginMain ? 'Jeda' : 'Putar',
                  icon: sesi.inginMain
                      ? KyoraIcons.pause
                      : KyoraIcons.playArrow,
                  ukuran: 64,
                  ikon: 27,
                  onTap: () {
                    sesi.togglePutarNobar();
                    _tampilKontrol();
                  },
                ),
                const SizedBox(width: 30),
                TombolPemutar(
                  label: 'Episode berikutnya',
                  icon: KyoraIcons.skipNext,
                  ukuran: 48,
                  ikon: 28,
                  onTap: berikut == null
                      ? null
                      : () => sesi.pindahEpisode(berikut),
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
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .42),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Text(_jam(pos), style: gayaWaktu),
              const SizedBox(width: 11),
              Expanded(
                child: IgnorePointer(
                  ignoring: !pegang,
                  child: SeekBarPemutar(
                    position: Duration(milliseconds: pos),
                    duration: p.duration,
                    bufferedFraction: 0,
                    onSeek: (target) {
                      sesi.cariNobar(target.inMilliseconds);
                      _tampilKontrol();
                    },
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Text(total > 0 ? _jam(total) : '--:--', style: gayaWaktu),
              celah,
              TombolPemutar(
                label: 'Fullscreen',
                icon: widget.besar
                    ? KyoraIcons.fullscreenExit
                    : KyoraIcons.fullscreen,
                ukuran: 30,
                ikon: 18,
                latar: false,
                onTap: () => widget.onBesar(!widget.besar),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _pemutar(NobarPlayer p) {
    final total = p.duration.inMilliseconds;
    final pos = p.position.inMilliseconds.clamp(0, total);
    final sebelum = sesi.episodeTetangga(-1);
    final berikut = sesi.episodeTetangga(1);
    final cue = _cues.isEmpty ? '' : cueAt(_cues, p.position);
    final tampilKontrol = _kontrol && !_kunci && !_diPip;
    return LayoutBuilder(
      builder: (context, batas) => Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: _fill
                ? SizedBox.expand(
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(
                        width: p.size.width > 0 ? p.size.width : 160,
                        height: p.size.height > 0 ? p.size.height : 90,
                        child: VideoPlayer(p.controller!),
                      ),
                    ),
                  )
                : AspectRatio(
                    aspectRatio: p.size.height > 0
                        ? p.size.width / p.size.height
                        : 16 / 9,
                    child: VideoPlayer(p.controller!),
                  ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_diPip || _kunci) return;
              setState(() => _kontrol = !_kontrol);
              if (_kontrol) _jadwalSembunyi();
            },
            onDoubleTapDown: (d) {
              if (_diPip || _kunci || !pegang) return;
              _seekBy(d.localPosition.dx < batas.maxWidth / 2 ? -10 : 10);
            },
            onDoubleTap: () {},
            onLongPressStart: (d) {
              if (_diPip || _kunci) return;
              _mulaiTahan(d.localPosition.dx >= batas.maxWidth / 2);
            },
            onLongPressEnd: (_) => _hentikanTahan(),
            onLongPressCancel: _hentikanTahan,
            onPanStart: (d) {
              if (_diPip || _kunci) return;
              _mulaiSeret(d, batas.maxWidth);
            },
            onPanUpdate: (d) {
              if (_diPip || _kunci) return;
              _ubahSeret(d, batas.maxHeight);
            },
          ),
          if (p.buffering && sesi.galatNobar == null && !(tampilKontrol && pegang))
            const Center(child: LoadingVideo(size: 56)),
          if (!pegang && sesi.namaPengendali.isNotEmpty && tampilKontrol)
            Positioned(
              top: 46,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .5),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  'Following ${sesi.namaPengendali}',
                  style: const TextStyle(color: Colors.white, fontSize: 10.5),
                ),
              ),
            ),
          if (cue.isNotEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: tampilKontrol ? 58 : 18,
              child: IgnorePointer(
                child: Center(
                  child: Text(
                    cue,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.25,
                      shadows: [
                        Shadow(color: Colors.black, blurRadius: 3),
                        Shadow(
                          color: Colors.black,
                          offset: Offset(1, 1),
                          blurRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (_hudLabel != null && !_diPip)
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
                    Icon(_hudIkon, color: Colors.white, size: 18),
                    const SizedBox(height: 7),
                    Text(
                      _hudLabel!,
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 80,
                      child: LinearProgressIndicator(
                        value: _hudNilai,
                        minHeight: 4,
                        backgroundColor: Colors.white.withValues(alpha: .22),
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_seekHud != null)
            Align(
              alignment: _seekHudMaju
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
                        _seekHudMaju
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
          if (_tahanMaju != null)
            Positioned(
              top: 14,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .55),
                    borderRadius: BorderRadius.circular(50),
                  ),
                  child: Text(
                    _tahanMaju! ? '2x >>' : '<< 2x',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          if (_kunci && !_diPip)
            Positioned(
              left: 16,
              top: 0,
              bottom: 0,
              child: Center(
                child: _tombol(KyoraIcons.lockOpen, 'Buka kunci', () {
                  setState(() {
                    _kunci = false;
                    _kontrol = true;
                  });
                  _jadwalSembunyi();
                }, ukuran: 24),
              ),
            ),
          if (tampilKontrol) ..._kontrolPemutar(p, pos, total, sebelum, berikut),
        ],
      ),
    );
  }
}

class _JudulSheet extends StatelessWidget {
  const _JudulSheet(this.teks);
  final String teks;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 9),
    child: Text(
      teks.toUpperCase(),
      style: const TextStyle(
        color: K.muted,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: .8,
      ),
    ),
  );
}

/// Pilih series lalu episode untuk nobar (pengganti isian slug manual).
class CariNobar extends StatefulWidget {
  const CariNobar({super.key});
  @override
  State<CariNobar> createState() => _CariNobarState();
}

class _CariNobarState extends State<CariNobar> {
  Timer? _tunda;
  List<Anime> _hasil = const [];
  AnimeDetail? _detail;
  String _info = 'Type at least 2 letters.';
  String _kata = '';
  late String _mode;
  int _generasi = 0;

  @override
  void initState() {
    super.initState();
    _mode = context.read<AppState>().contentMode == 'donghua'
        ? 'donghua'
        : 'anime';
  }

  @override
  void dispose() {
    _tunda?.cancel();
    super.dispose();
  }

  void _ketik(String kata) {
    _kata = kata.trim();
    _tunda?.cancel();
    _tunda = Timer(const Duration(milliseconds: 500), _cari);
  }

  Future<void> _cari() async {
    final generasi = ++_generasi;
    if (_kata.length < 2) {
      setState(() {
        _hasil = const [];
        _info = 'Type at least 2 letters.';
      });
      return;
    }
    setState(() => _info = 'Searching...');
    try {
      final raw = await context.read<AppState>().catalog.request(
        'search',
        query: {'q': _kata, 'page': '1'},
        mode: _mode,
      );
      if (!mounted || generasi != _generasi) return;
      final items = CatalogPage.fromJson(raw).items;
      setState(() {
        _hasil = items;
        _info = items.isEmpty ? 'Nothing found.' : '';
      });
    } catch (_) {
      if (mounted && generasi == _generasi) {
        setState(() => _info = 'Search failed.');
      }
    }
  }

  Future<void> _pilih(Anime a) async {
    final generasi = ++_generasi;
    setState(() => _info = 'Loading episodes...');
    try {
      final slug = _mode == 'donghua' ? 'dh--${a.slug}' : a.slug;
      final d = await context.read<AppState>().catalog.detail(slug);
      if (!mounted || generasi != _generasi) return;
      setState(() {
        _detail = d;
        _info = d.episodes.isEmpty ? 'No episodes yet.' : '';
      });
    } catch (e) {
      if (mounted && generasi == _generasi) {
        setState(() => _info = friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        12 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .65,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (d != null)
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => setState(() {
                      _detail = null;
                      _info = '';
                    }),
                    icon: const Icon(KyoraIcons.arrowBack, size: 20),
                  ),
                Expanded(
                  child: Text(
                    d?.anime.title ?? 'Watch together',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: K.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(KyoraIcons.close, size: 20),
                ),
              ],
            ),
            if (d == null) ...[
              Row(
                children: [
                  for (final (kode, label) in const [
                    ('anime', 'Anime'),
                    ('donghua', 'Donghua'),
                  ]) ...[
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        setState(() {
                          _mode = kode;
                          _hasil = const [];
                        });
                        _cari();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _mode == kode
                              ? K.accent.withValues(alpha: .24)
                              : Colors.white.withValues(alpha: .05),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            color: _mode == kode ? K.text : K.muted,
                            fontSize: 12.5,
                            fontWeight: _mode == kode
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: _kata,
                onChanged: _ketik,
                decoration: InputDecoration(
                  hintText: 'Search series',
                  hintStyle: const TextStyle(color: K.muted, fontSize: 13),
                  prefixIcon: const Icon(KyoraIcons.search, size: 18),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: .05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(50),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(50),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(50),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
            if (_info.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _info,
                  style: const TextStyle(color: K.muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: d == null
                  ? ListView.builder(
                      itemCount: _hasil.length,
                      itemBuilder: (_, i) {
                        final a = _hasil[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: Colors.white.withValues(alpha: .05),
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _pilih(a),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: Poster(
                                        a.poster,
                                        width: 40,
                                        height: 56,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        a.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: K.text,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      KyoraIcons.chevronRight,
                                      color: K.muted,
                                      size: 18,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 64,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: d.episodes.length,
                      itemBuilder: (_, i) {
                        final e = d.episodes[i];
                        return Material(
                          color: Colors.white.withValues(alpha: .05),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.pop(context, (
                              eps: e.slug,
                              judul: '${d.anime.title} - Ep ${e.label}',
                              animeSlug: d.anime.slug,
                            )),
                            child: Center(
                              child: Text(
                                e.label,
                                style: const TextStyle(
                                  color: K.text,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
