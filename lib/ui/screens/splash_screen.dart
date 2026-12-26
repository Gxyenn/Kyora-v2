import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/config.dart';
import '../theme.dart';
import '../widgets/broadcast_offline.dart' show cekKoneksiInternet;
import '../widgets/kyora_logo.dart';

/// Splash — port `SplashScreen` di `AuthScreens.kt`.
///
/// Kedua bilah logo bertemu perlahan sambil membesar tipis, lalu nama "Kyora"
/// muncul mengambang naik dengan jarak huruf yang merapat. Selama itu server
/// diperiksa (`/health`), maks. 20 detik, lalu logo menembus layar (zoom
/// through) ke layar tujuan yang sudah tersusun di bawahnya.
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

  /// Dipanggil setelah animasi tembus selesai (splash dilepas).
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

const _splashHold = Duration(milliseconds: 3200);
const Curve _lembut = Cubic(0.22, 1, 0.36, 1);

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
  late final AnimationController _rakit;
  late final AnimationController _kata;
  late final AnimationController _tembus;

  /// Putaran tanpa henti untuk aura, orbit, kilau nama, dan garis muat.
  late final AnimationController _aura;
  final GlobalKey _logoKey = GlobalKey();
  final GlobalKey _rootKey = GlobalKey();
  String _status = 'Menghubungkan server';
  bool _hidup = true;

  @override
  void initState() {
    super.initState();
    _rakit = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _kata = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    _tembus = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    );
    _aura = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    Future.delayed(const Duration(milliseconds: 250), () {
      if (_hidup) _rakit.forward();
    });
    Future.delayed(const Duration(milliseconds: 1300), () {
      if (_hidup) _kata.forward();
    });
    unawaited(_jalan());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _aura.stop();
    } else if (!_aura.isAnimating) {
      _aura.repeat();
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
    // Beri layar tujuan waktu tergambar supaya zoom tidak patah-patah.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _tembus.value = 1;
    } else {
      await _tembus.forward();
    }
    if (mounted) widget.onSelesai();
  }

  @override
  void dispose() {
    _hidup = false;
    _rakit.dispose();
    _kata.dispose();
    _tembus.dispose();
    _aura.dispose();
    super.dispose();
  }

  Rect? _kotakLogo() {
    final logo = _logoKey.currentContext?.findRenderObject() as RenderBox?;
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    if (logo == null || root == null || !logo.hasSize) return null;
    final o = logo.localToGlobal(Offset.zero, ancestor: root);
    return o & logo.size;
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnimatedBuilder(
      animation: Listenable.merge([_rakit, _kata, _tembus, _aura]),
      builder: (context, _) {
        final rakit = _lembut.transform(_rakit.value);
        final kata = _lembut.transform(_kata.value);
        final p = _tembus.value;
        final teksPudar = (1 - p / 0.2).clamp(0.0, 1.0);
        final isi = Stack(
          key: _rootKey,
          fit: StackFit.expand,
          children: [
            const KyoraBackdrop(child: SizedBox.expand()),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      // Saat menembus, logo digambar oleh jendela di atas.
                      opacity: p > 0 ? 0 : 1,
                      child: CustomPaint(
                        painter: _Aura(_aura.value, rakit),
                        child: Transform.scale(
                          scale: 0.92 + 0.08 * rakit,
                          child: KyoraMark(
                            key: _logoKey,
                            size: 120,
                            rakit: rakit,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Opacity(
                      opacity: (kata * teksPudar).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, (1 - kata) * 14),
                        child: ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => LinearGradient(
                            begin: Alignment(-3 + 6 * _aura.value, -0.4),
                            end: Alignment(-1.6 + 6 * _aura.value, 0.4),
                            colors: const [K.text, kBilahAwal, K.text],
                          ).createShader(r),
                          child: Text(
                            'Kyora',
                            style: TextStyle(
                              color: K.text,
                              fontSize: 36,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 3 - 2 * kata,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 40 + bottom,
              child: Opacity(
                opacity: teksPudar,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _status.isEmpty
                          ? const SizedBox.shrink()
                          : Padding(
                              key: ValueKey(_status),
                              padding: const EdgeInsets.only(bottom: 12),
                              child: AnimasiMemuatServer(teks: _status),
                            ),
                    ),
                    SizedBox(
                      width: 132,
                      height: 3,
                      child: CustomPaint(painter: _GarisMuat(_aura.value)),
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
        );
        final kotak = p > 0 ? _kotakLogo() : null;
        // Splash berada di atas Navigator: tanpa Material, teks mendapat garis
        // bawah kuning ganda bawaan Flutter.
        return Material(
          type: MaterialType.transparency,
          child: AbsorbPointer(
            // Selama splash tampil, sentuhan tidak boleh tembus ke bawah.
            absorbing: true,
            child: kotak == null
                ? isi
                : CustomPaint(
                    foregroundPainter: _JendelaWarna(p, kotak),
                    child: ClipPath(
                      clipper: _JendelaLogo(p, kotak),
                      child: isi,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// Pendar ungu bernapas dan dua ekor cahaya yang mengorbit monogram.
class _Aura extends CustomPainter {
  _Aura(this.t, this.muncul);
  final double t;
  final double muncul;

  @override
  void paint(Canvas canvas, Size size) {
    final alfa = muncul.clamp(0.0, 1.0);
    if (alfa <= 0) return;
    final c = size.center(Offset.zero);
    final napas = 0.5 + 0.5 * math.sin(t * 2 * math.pi);
    final r = size.longestSide * (0.95 + 0.12 * napas);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            kBilahAwal.withValues(alpha: (0.22 + 0.12 * napas) * alfa),
            kBilahAwal.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    for (final (jari, arah, fase) in const [
      (0.68, 1.0, 0.0),
      (0.82, -1.0, 0.5),
    ]) {
      final kotak = Rect.fromCircle(center: c, radius: size.longestSide * jari);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(arah * (t + fase) * 2 * math.pi);
      canvas.translate(-c.dx, -c.dy);
      canvas.drawArc(
        kotak,
        0,
        math.pi * 0.8,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2
          ..shader = SweepGradient(
            endAngle: math.pi * 0.8,
            colors: [
              kBilahAkhir.withValues(alpha: 0),
              kBilahAwal.withValues(alpha: alfa),
            ],
          ).createShader(kotak),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Aura old) => old.t != t || old.muncul != muncul;
}

/// Garis muat tipis: seberkas cahaya yang meluncur bolak-balik.
class _GarisMuat extends CustomPainter {
  _GarisMuat(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final jalur = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height),
    );
    canvas.drawRRect(jalur, Paint()..color = const Color(0x14FFFFFF));
    final lebar = size.width * 0.45;
    final geser = 0.5 - 0.5 * math.cos(t * 2 * math.pi);
    final berkas = Rect.fromLTWH(
      geser * (size.width - lebar),
      0,
      lebar,
      size.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(berkas, Radius.circular(size.height)),
      Paint()
        ..shader = const LinearGradient(
          colors: [kBilahAkhir, kBilahAwal],
        ).createShader(berkas),
    );
  }

  @override
  bool shouldRepaint(_GarisMuat old) => old.t != t;
}

/// Geometri zoom-through: bilah logo jadi jendela ke layar di bawah splash,
/// lalu membesar sampai menutupi seluruh layar. Port `jendelaLogo` Kotlin.
Float64List _transformJendela(double p, Rect logo, Size size) {
  final (atas, _) = bilahKyora(logo);
  final s = skalaBilah(logo);
  final fokus = atas.getBounds().center;
  final akhir =
      math.sqrt(size.width * size.width + size.height * size.height) /
      2 /
      (35 * s) *
      1.1;
  var z = ((p - 0.25) / 0.75).clamp(0.0, 1.0);
  z = z * z * (3 - 2 * z);
  final skala = p < 0.25
      ? 1 - 0.1 * math.sin(p / 0.25 * math.pi)
      : math.pow(akhir, z).toDouble();
  final pusat = size.center(Offset.zero);
  final geser = (pusat - fokus) * z;
  final tx = geser.dx + fokus.dx * (1 - skala);
  final ty = geser.dy + fokus.dy * (1 - skala);
  return Float64List.fromList([
    skala,
    0,
    0,
    0,
    0,
    skala,
    0,
    0,
    0,
    0,
    1,
    0,
    tx,
    ty,
    0,
    1,
  ]);
}

class _JendelaLogo extends CustomClipper<Path> {
  _JendelaLogo(this.p, this.logo);
  final double p;
  final Rect logo;

  @override
  Path getClip(Size size) {
    final (atas, bawah) = bilahKyora(logo);
    final m = _transformJendela(p, logo, size);
    final lubang = Path()
      ..addPath(atas.transform(m), Offset.zero)
      ..addPath(bawah.transform(m), Offset.zero);
    // Splash tetap tampil KECUALI di dalam jendela bilah.
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      lubang,
    );
  }

  @override
  bool shouldReclip(_JendelaLogo old) => old.p != p || old.logo != logo;
}

class _JendelaWarna extends CustomPainter {
  _JendelaWarna(this.p, this.logo);
  final double p;
  final Rect logo;

  @override
  void paint(Canvas canvas, Size size) {
    final warna = (1 - p / 0.3).clamp(0.0, 1.0);
    if (warna <= 0) return;
    final (atas, bawah) = bilahKyora(logo);
    canvas.save();
    canvas.transform(_transformJendela(p, logo, size));
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [kBilahAwal, kBilahAkhir],
      ).createShader(logo);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, warna));
    canvas.drawPath(atas, paint);
    canvas.drawPath(bawah, paint);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_JendelaWarna old) => old.p != p || old.logo != logo;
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
