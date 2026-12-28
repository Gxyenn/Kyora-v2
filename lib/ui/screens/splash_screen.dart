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
/// Dua komet bertabrakan dan menempa logo "K", orbit miring muncul, lalu nama
/// "Kyora" ditulis oleh sapuan cahaya. Total ±2,2 dtk. Efeknya ada di
/// `splash_fx.dart`.
/// Keluar: seluruh splash memudar (420 ms) sambil kelompok logo membesar
/// ke layar tujuan yang sudah tersusun di bawahnya.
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
  /// Gerakan masuk tunggal; komet, logo, nama, dan status adalah
  /// interval-interval di dalamnya, bukan animasi terpisah.
  late final AnimationController _masuk;
  late final AnimationController _keluar;

  /// Siklus berulang: orbit, debu cahaya, dan kilau logo.
  late final AnimationController _ulang;

  /// Garis muat: merayap sampai 90%, lalu penuh begitu data siap.
  late final AnimationController _muat;
  String _status = 'Menghubungkan server';
  bool _hidup = true;
  bool _mulai = false;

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
    _ulang = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    );
    _muat = AnimationController(vsync: this);
    unawaited(_jalan());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _masuk.value = 1;
      _ulang.stop();
      _muat.value = .5;
    } else if (!_mulai) {
      _mulai = true;
      _masuk.forward();
      _ulang.repeat();
      _muat.animateTo(
        .9,
        duration: const Duration(seconds: 7),
        curve: Curves.easeOutCubic,
      );
    } else if (!_ulang.isAnimating) {
      _ulang.repeat();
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
    if (!MediaQuery.disableAnimationsOf(context)) {
      _muat.animateTo(1, duration: const Duration(milliseconds: 260));
    }
    final sisa = _splashHold - DateTime.now().difference(mulai);
    if (sisa > Duration.zero) await Future<void>.delayed(sisa);
    if (!mounted) return;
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
    _ulang.dispose();
    _muat.dispose();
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
    final layar = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_masuk, _keluar, _ulang, _muat]),
      builder: (context, _) {
        final logoPudar = _interval(0, 0.25);
        final nama = _interval(0.57, 0.9);
        // Hentakan logo sesaat setelah tabrakan.
        final hentak = Curves.easeOutBack.transform(
          const Interval(0.33, 0.62).transform(_masuk.value),
        );
        final ujungCahaya = nama * 1.35;
        final cahaya = Color.lerp(K.accent, Colors.white, 0.45)!;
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
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: SplashLatarPainter(
                                        masuk: _masuk.value,
                                        ulang: _ulang.value,
                                        layar: layar,
                                        aksen: K.accent,
                                      ),
                                    ),
                                  ),
                                  Opacity(
                                    opacity: logoPudar,
                                    child: Transform.scale(
                                      scale: 0.72 + 0.28 * hentak,
                                      child: KyoraMark(
                                        size: 150,
                                        gambar: _masuk.value,
                                      ),
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: SplashDepanPainter(
                                        masuk: _masuk.value,
                                        ulang: _ulang.value,
                                        aksen: K.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 36),
                            Transform.translate(
                              offset: Offset(0, 12 * (1 - nama)),
                              // Nama "ditulis" sapuan cahaya dari kiri.
                              child: ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (kotak) => LinearGradient(
                                  colors: [
                                    K.text,
                                    K.text,
                                    cahaya,
                                    cahaya.withValues(alpha: 0),
                                  ],
                                  stops: [
                                    0,
                                    (ujungCahaya - 0.35).clamp(0.0, 1.0),
                                    (ujungCahaya - 0.15).clamp(0.0, 1.0),
                                    ujungCahaya.clamp(0.0, 1.0),
                                  ],
                                ).createShader(kotak),
                                child: const Text(
                                  'Kyora',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: K.text,
                                    fontSize: 40,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1,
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
                            width: 132,
                            height: 12,
                            child: CustomPaint(
                              painter: _GarisMuat(_muat.value, K.accent),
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

/// Garis kemajuan tipis dengan ujung yang menyala.
class _GarisMuat extends CustomPainter {
  _GarisMuat(this.nilai, this.aksen);
  final double nilai;
  final Color aksen;

  @override
  void paint(Canvas canvas, Size size) {
    const tebal = 3.0;
    final y = (size.height - tebal) / 2;
    const bulat = Radius.circular(tebal / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, y, size.width, tebal), bulat),
      Paint()..color = K.secondary,
    );
    final lebar = size.width * nilai.clamp(0.0, 1.0);
    if (lebar <= 0) return;
    final isi = Rect.fromLTWH(0, y, lebar, tebal);
    canvas.drawRRect(
      RRect.fromRectAndRadius(isi, bulat),
      Paint()
        ..shader = LinearGradient(
          colors: [
            aksen.withValues(alpha: 0.55),
            Color.lerp(aksen, Colors.white, 0.45)!,
          ],
        ).createShader(isi),
    );
    final ujung = Offset(lebar, size.height / 2);
    final pendar = Rect.fromCircle(center: ujung, radius: size.height / 2);
    canvas.drawCircle(
      ujung,
      size.height / 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.7),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(pendar),
    );
  }

  @override
  bool shouldRepaint(_GarisMuat old) =>
      old.nilai != nilai || old.aksen != aksen;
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
