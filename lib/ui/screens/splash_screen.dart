import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/config.dart';
import '../theme.dart';
import '../widgets/broadcast_offline.dart' show cekKoneksiInternet;
import '../widgets/kyora_logo.dart';
import 'splash_fx.dart';

/// Splash Kyora.
///
/// Walet terbang lalu melebur jadi logo (`splash_fx.dart`). Splash baru keluar
/// setelah animasi DAN server selesai, mana pun yang lebih lama.
///
/// Selama tampil server diperiksa (`/health`, maks. 20 detik), koneksi
/// ditunggu, dan [prepare] (sesi + preload katalog) berjalan paralel
/// sejak awal. Reduced-motion membuat masuk/keluar seketika.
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
  /// Gerakan masuk tunggal; komet, logo, nama, dan status adalah
  /// interval-interval di dalamnya, bukan animasi terpisah.
  late final AnimationController _masuk;
  late final AnimationController _keluar;

  String _status = 'Menghubungkan server';
  bool _hidup = true;
  bool _mulai = false;
  final _animasiSelesai = Completer<void>();

  @override
  void initState() {
    super.initState();
    _masuk = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: kSplashMasukMs.round()),
    );
    _keluar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    unawaited(_jalan());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _masuk.value = 1;
      _tandaiAnimasiSelesai();
    } else if (!_mulai) {
      _mulai = true;
      _masuk.forward().whenComplete(_tandaiAnimasiSelesai);
    }
  }

  void _tandaiAnimasiSelesai() {
    if (!_animasiSelesai.isCompleted) _animasiSelesai.complete();
  }

  Future<void> _jalan() async {
    // Beban berat (sesi + preload katalog Beranda) dimulai seketika dan
    // berjalan paralel dengan cek koneksi/server selama animasi splash,
    // bukan baru sesudahnya. Hasilnya ditunggu di bawah.
    final persiapan = widget.prepare?.call((s) {
      if (mounted) setState(() => _status = s);
    });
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
    if (persiapan != null) await persiapan;
    if (!mounted) return;
    // Server sudah siap: tetap tunggu animasi tuntas.
    await _animasiSelesai.future;
    if (!mounted) return;
    setState(() => _status = '');
    widget.onFinished();
    // Beri layar tujuan waktu tergambar supaya pudar keluar tidak patah.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final diam = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_masuk, _keluar]),
      builder: (context, _) {
        final ms = _masuk.value * kSplashMasukMs;
        final keluar = Curves.easeOutCubic.transform(_keluar.value);
        final tampilStatus =
            _status.isNotEmpty &&
            (_masuk.isCompleted || diam || _status == 'Menunggu koneksi');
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
                      scale: 1 + 0.12 * keluar,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 150,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Opacity(
                                    opacity: faseSplash(ms, 3200, 3600),
                                    child: const KyoraMark(size: 150),
                                  ),
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: WaletPainter(_masuk.value),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 36),
                            Semantics(
                              label: 'Kyora',
                              excludeSemantics: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final (i, huruf)
                                      in 'Kyora'.split('').indexed)
                                    _huruf(
                                      huruf,
                                      faseSplash(
                                        ms,
                                        3300 + i * 90,
                                        3800 + i * 90,
                                        Curves.easeOutCubic,
                                      ),
                                    ),
                                ],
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedOpacity(
                          duration: diam
                              ? Duration.zero
                              : const Duration(milliseconds: 350),
                          opacity: tampilStatus ? 1 : 0,
                          child: Text(
                            tampilStatus ? _status : '',
                            style: const TextStyle(
                              color: K.muted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'v${AppConfig.appVersion}',
                          style: TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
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

Widget _huruf(String huruf, double t) => Opacity(
  opacity: t,
  child: Transform.translate(
    offset: Offset(0, 16 * (1 - t)),
    child: Text(
      huruf,
      style: const TextStyle(
        color: K.text,
        fontSize: 40,
        fontWeight: FontWeight.w800,
        letterSpacing: 1,
      ),
    ),
  ),
);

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
