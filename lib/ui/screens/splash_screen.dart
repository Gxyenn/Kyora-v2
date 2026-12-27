import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/config.dart';
import '../theme.dart';
import '../widgets/broadcast_offline.dart' show cekKoneksiInternet;
import '../widgets/kyora_logo.dart';

/// Splash Kyora.
///
/// Animasi logo penuh: kedua bilah digambar garisnya, terisi warna, menyatu
/// dengan hentakan dan kilau, lalu nama "Kyora" terbuka. Total ±2,2 dtk.
/// Keluar: seluruh splash memudar (420 ms) sambil kelompok logo membesar
/// sangat tipis (1,0 → 1,02) ke layar tujuan yang sudah tersusun di bawahnya.
///
/// Selama tampil server diperiksa (`/health`, maks. 20 detik) dan koneksi
/// ditunggu; perilaku gerbang itu tidak berubah. Reduced-motion membuat
/// masuk/keluar seketika dan indikator muat diam.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onFinished,
    required this.onSelesai,
    this.prepare,
    this.healthCheck,
    this.onlineCheck,
  });

  /// Dipanggil saat data siap: layar tujuan mulai disusun di bawah splash.
  final VoidCallback onFinished;

  /// Dipanggil setelah animasi keluar selesai (splash dilepas).
  final VoidCallback onSelesai;

  /// Pekerjaan tambahan sebelum masuk (mis. memulihkan sesi).
  final Future<void> Function(void Function(String) status)? prepare;

  /// Bisa diganti di pengujian.
  final Future<bool> Function()? healthCheck;

  /// Bisa diganti di pengujian. Bila [healthCheck] diisi tanpa ini,
  /// penantian online dilewati (seam pengujian lama).
  final Future<bool> Function()? onlineCheck;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

/// Lama tampil minimum sejak pemeriksaan server mulai, supaya animasi masuk
/// (±2,2 dtk) sempat selesai sebelum splash keluar.
const _splashHold = Duration(milliseconds: 2300);

Future<bool> serverSiap() async {
  if (!AppConfig.backendConfigured) return true;
  try {
    final r = await http
        .get(Uri.parse('${AppConfig.backendUrl}/health'))
        .timeout(const Duration(seconds: 4));
    return r.statusCode >= 200 && r.statusCode < 500;
  } catch (_) {
    return false;
  }
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  /// Gerakan masuk tunggal 1.050 ms; logo, nama, dan status adalah
  /// interval-interval di dalamnya, bukan animasi terpisah.
  late final AnimationController _masuk;
  late final AnimationController _keluar;

  /// Putaran indikator muat tipis di bawah (satu arah, pelan).
  late final AnimationController _indikator;
  String _status = 'Menghubungkan server';
  bool _hidup = true;
  bool _mulai = false;

  @override
  void initState() {
    super.initState();
    _masuk = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _keluar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _indikator = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    unawaited(_jalan());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _masuk.value = 1;
      _indikator.stop();
    } else if (!_mulai) {
      _mulai = true;
      _masuk.forward();
      _indikator.repeat();
    } else if (!_indikator.isAnimating && _keluar.value == 0) {
      _indikator.repeat();
    }
  }

  Future<void> _jalan() async {
    // Tanpa internet splash tetap menunggu (tanpa batas), cermin Kotlin:
    // popup offline di gerbang yang memberi jalan pintas ke Unduhan.
    final cekOnline =
        widget.onlineCheck ??
        (widget.healthCheck == null ? cekKoneksiInternet : null);
    if (cekOnline != null) {
      var gagal = 0;
      while (_hidup && !await cekOnline()) {
        gagal++;
        if (gagal >= 2 && mounted) {
          setState(() => _status = 'Menunggu koneksi');
        }
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
      if (!_hidup) return;
      if (mounted) setState(() => _status = 'Menghubungkan server');
    }
    final mulai = DateTime.now();
    final cek = widget.healthCheck ?? serverSiap;
    // Tunggu server menjawab; setelah 20 detik tetap lanjut agar tidak macet.
    while (_hidup &&
        !await cek() &&
        DateTime.now().difference(mulai) < const Duration(seconds: 20)) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    }
    if (!_hidup) return;
    if (widget.prepare != null) {
      await widget.prepare!((s) {
        if (mounted) setState(() => _status = s);
      });
    }
    if (!mounted) return;
    setState(() => _status = '');
    final sisa = _splashHold - DateTime.now().difference(mulai);
    if (sisa > Duration.zero) await Future<void>.delayed(sisa);
    if (!mounted) return;
    widget.onFinished();
    // Beri layar tujuan waktu tergambar supaya pudar keluar tidak patah.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    _indikator.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      _keluar.value = 1;
    } else {
      await _keluar.forward();
    }
    if (mounted) widget.onSelesai();
  }

  @override
  void dispose() {
    _hidup = false;
    _masuk.dispose();
    _keluar.dispose();
    _indikator.dispose();
    super.dispose();
  }

  /// Kemajuan satu interval dari gerakan masuk, sudah di-easeOutCubic.
  double _interval(double awal, double akhir) => Curves.easeOutCubic.transform(
    Interval(awal, akhir).transform(_masuk.value),
  );

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final diam = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_masuk, _keluar, _indikator]),
      builder: (context, _) {
        final logoPudar = _interval(0, 0.25);
        final logoZoom = _interval(0.02, 0.72);
        final nama = _interval(0.66, 0.94);
        final bawah = _interval(0.2, 0.5);
        final keluar = Curves.easeOutCubic.transform(_keluar.value);
        // Splash berada di atas Navigator: tanpa Material, teks mendapat
        // garis bawah kuning ganda bawaan Flutter.
        return Material(
          type: MaterialType.transparency,
          child: AbsorbPointer(
            // Selama splash tampil, sentuhan tidak boleh tembus ke bawah.
            absorbing: true,
            child: Opacity(
              opacity: 1 - keluar,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const KyoraBackdrop(child: SizedBox.expand()),
                  Center(
                    child: Transform.scale(
                      scale: 1 + 0.02 * keluar,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Transform.scale(
                              scale:
                                  (0.86 + 0.14 * logoZoom) *
                                  (1 + 0.16 * keluar),
                              child: Opacity(
                                opacity: logoPudar,
                                child: SizedBox(
                                  width: 220,
                                  height: 220,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              K.accent.withValues(alpha: .26),
                                              K.accent.withValues(alpha: .08),
                                              Colors.transparent,
                                            ],
                                            stops: const [0, .55, 1],
                                          ),
                                        ),
                                        child: const SizedBox.expand(),
                                      ),
                                      Container(
                                        width: 176,
                                        height: 176,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: K.glassGradient,
                                          color: K.kartuTipis,
                                          boxShadow: K.bayanganPopup,
                                        ),
                                      ),
                                      KyoraMark(
                                        size: 132,
                                        gambar: _masuk.value,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            Opacity(
                              opacity: nama,
                              // Nama terbuka dari tengah, huruf merapat.
                              child: ClipRect(
                                child: Align(
                                  widthFactor: nama,
                                  child: Text(
                                    'Kyora',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: K.text,
                                      fontSize: 36,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1 + 7 * (1 - nama),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: 40 + bottom,
                    child: Opacity(
                      opacity: bawah,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedSwitcher(
                            duration: diam
                                ? Duration.zero
                                : const Duration(milliseconds: 250),
                            child: _status.isEmpty
                                ? const SizedBox.shrink()
                                : Padding(
                                    key: ValueKey(_status),
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Semantics(
                                      liveRegion: true,
                                      label: _status,
                                      child: ExcludeSemantics(
                                        child: Text(
                                          _status,
                                          maxLines: 1,
                                          style: const TextStyle(
                                            color: K.muted,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                          SizedBox(
                            width: 96,
                            height: 3,
                            child: CustomPaint(
                              painter: _IndikatorMuat(
                                diam ? 0.5 : _indikator.value,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'v${AppConfig.appVersion}',
                            style: TextStyle(
                              color: K.muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1,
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
        );
      },
    );
  }
}

/// Garis muat tipis: jalur putih 12% selebar 96, segmen aksen 38 yang
/// meluncur satu arah kiri→kanan dengan easeInOut, pelan dan redup.
class _IndikatorMuat extends CustomPainter {
  _IndikatorMuat(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final jalur = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height),
    );
    canvas.drawRRect(jalur, Paint()..color = K.kacaIsi);
    const lebarSegmen = 38.0;
    final geser = Curves.easeInOutCubic.transform(t.clamp(0.0, 1.0));
    final segmen = Rect.fromLTWH(
      -lebarSegmen + geser * (size.width + lebarSegmen),
      0,
      lebarSegmen,
      size.height,
    );
    canvas.save();
    canvas.clipRRect(jalur);
    canvas.drawRRect(
      RRect.fromRectAndRadius(segmen, Radius.circular(size.height)),
      Paint()..color = K.accent.withValues(alpha: 0.85),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IndikatorMuat old) => old.t != t;
}

/// Teks polos "Menghubungkan server" dengan titik `...` yang beranimasi halus.
class AnimasiMemuatServer extends StatefulWidget {
  const AnimasiMemuatServer({super.key, this.teks = 'Menghubungkan server'});
  final String teks;

  @override
  State<AnimasiMemuatServer> createState() => _AnimasiMemuatServerState();
}

class _AnimasiMemuatServerState extends State<AnimasiMemuatServer> {
  int _tahap = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 380), (_) {
      if (mounted) setState(() => _tahap = (_tahap % 4) + 1);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final warna = K.muted.withValues(alpha: 0.92);
    return Semantics(
      liveRegion: true,
      label: widget.teks,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.teks,
              maxLines: 1,
              style: TextStyle(
                color: warna,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            for (var i = 0; i < 3; i++)
              AnimatedSlide(
                duration: const Duration(milliseconds: 220),
                offset: Offset(0, _tahap > i && _tahap <= 3 ? -0.08 : 0),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _tahap > i && _tahap <= 3 ? 1 : 0.15,
                  child: Text(
                    '.',
                    style: TextStyle(
                      color: warna,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
