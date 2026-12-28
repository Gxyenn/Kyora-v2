import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/kyora_logo.dart';

/// Burung walet yang berubah wujud menjadi monogram Kyora.
///
///   0–2300     walet terbang melengkung dari kiri bawah, meninggalkan jejak
///   2300–3300  sayap kiri/kanan melebur jadi bilah atas/bawah
///   3100–3600  logo asli mengambil alih, disusul cincin cahaya
///   3300–4100  nama "Kyora" muncul huruf demi huruf, lalu ditahan
const double kSplashMasukMs = 4600;

double faseSplash(
  double ms,
  double awal,
  double akhir, [
  Curve c = Curves.linear,
]) => c.transform(((ms - awal) / (akhir - awal)).clamp(0.0, 1.0));

class WaletPainter extends CustomPainter {
  WaletPainter(this.masuk);
  final double masuk;

  static const _n = 64;

  Offset _posisi(double ms, Size layar) {
    final t = faseSplash(ms, 0, 2500, Curves.easeInOutSine);
    final w = layar.width, h = layar.height;
    final a = Offset(-w * .75, h * .28), b = Offset(w * .95, h * .08);
    final c = Offset(-w * .55, -h * .38);
    final u = 1 - t;
    return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t);
  }

  /// Sayap sabit; [sisi] -1 kiri, 1 kanan. [kepak] -1..1.
  Path _sayap(double sisi, double kepak) {
    Offset p(double x, double y) =>
        Offset(sisi * x * (1 - .28 * kepak.abs()), y + kepak * x * .42);
    final a = p(3, -14), b = p(34, -24), c = p(80, 26);
    final d = p(38, -2), e = p(4, 10);
    final k1 = p(16, -28), k2 = p(64, -16), k3 = p(58, 4), k4 = p(18, 0);
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(k1.dx, k1.dy, b.dx, b.dy)
      ..quadraticBezierTo(k2.dx, k2.dy, c.dx, c.dy)
      ..quadraticBezierTo(k3.dx, k3.dy, d.dx, d.dy)
      ..quadraticBezierTo(k4.dx, k4.dy, e.dx, e.dy)
      ..close();
  }

  List<Offset> _titik(Path path) {
    final m = path.computeMetrics().first;
    return [
      for (var i = 0; i < _n; i++)
        m.getTangentForOffset(m.length * i / _n)!.position,
    ];
  }

  /// Pasangkan titik awal & arah yang paling dekat supaya bentuk tidak melintir.
  Path _lebur(Path dari, Path ke, double t) {
    final a = _titik(dari), b = _titik(ke);
    var terbaik = double.infinity, geser = 0, arah = 1;
    for (final d in const [1, -1]) {
      for (var g = 0; g < _n; g++) {
        var total = 0.0;
        for (var i = 0; i < _n; i++) {
          total += (a[i] - b[(g + d * i) % _n]).distanceSquared;
        }
        if (total < terbaik) {
          terbaik = total;
          geser = g;
          arah = d;
        }
      }
    }
    return Path()..addPolygon([
      for (var i = 0; i < _n; i++)
        Offset.lerp(a[i], b[(geser + arah * i) % _n], t)!,
    ], true);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ms = masuk * kSplashMasukMs;
    final pusat = size.center(Offset.zero);
    final layar = Size(size.width * 2.6, size.height * 5);
    final morf = faseSplash(ms, 2300, 3300, Curves.easeInOutCubic);
    final hilang = faseSplash(ms, 3200, 3600);

    final cincin = faseSplash(ms, 3200, 4100, Curves.easeOutCubic);
    if (cincin > 0 && cincin < 1) {
      canvas.drawCircle(
        pusat,
        40 + 110 * cincin,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * (1 - cincin)
          ..color = const Color(0xFFDDD6FF)
              .withValues(alpha: .7 * (1 - cincin)),
      );
    }
    if (hilang >= 1) return;

    // Jejak cahaya.
    for (var i = 26; i > 0; i--) {
      final lalu = ms - i * 24;
      if (lalu <= 0) continue;
      final f = 1 - i / 27;
      final p = pusat + _posisi(lalu, layar);
      final q = pusat + _posisi(lalu + 24, layar);
      canvas.drawLine(
        p,
        q,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 7 * f
          ..color = Color.lerp(
            kBilahAkhir,
            const Color(0xFFF3D9A4),
            f,
          )!.withValues(alpha: .55 * f * (1 - morf)),
      );
    }

    final pos = _posisi(ms, layar);
    final maju = _posisi(ms + 30, layar) - pos;
    final sudut = maju.distance < .5 ? 0.0 : math.atan2(maju.dx, -maju.dy);
    final tegak = faseSplash(ms, 1800, 2500, Curves.easeInOut);
    final kepak =
        math.sin(ms / 1000 * math.pi * 5.2) * (1 - faseSplash(ms, 1900, 2400));
    final skala = .55 + .45 * faseSplash(ms, 0, 2300, Curves.easeOut);

    canvas.save();
    canvas.translate(pusat.dx + pos.dx, pusat.dy + pos.dy);
    canvas.rotate(math.atan2(math.sin(sudut), math.cos(sudut)) * (1 - tegak));
    canvas.scale(skala);

    final (atas, bawah) = bilahKyora(Offset.zero & size);
    var kiri = _sayap(-1, kepak), kanan = _sayap(1, kepak);
    if (morf > 0) {
      kiri = _lebur(kiri, atas.shift(-pusat), morf);
      kanan = _lebur(kanan, bawah.shift(-pusat), morf);
    }
    final cat = Paint()
      ..shader = LinearGradient(
        colors: [
          Color.lerp(const Color(0xFFF3D9A4), kBilahAwal, .35 + .65 * morf)!,
          kBilahAkhir,
        ],
      ).createShader(const Rect.fromLTWH(-75, -75, 150, 150))
      ..color = Color.fromRGBO(0, 0, 0, 1 - hilang);
    canvas.drawPath(kiri, cat);
    canvas.drawPath(kanan, cat);

    // Badan dan ekor bercabang menyusut saat melebur.
    final sisa = 1 - faseSplash(ms, 2300, 2900, Curves.easeIn);
    if (sisa > 0) {
      canvas.scale(sisa);
      final badan = Path()
        ..moveTo(0, -30)
        ..cubicTo(11, -24, 8, 4, 4, 16)
        ..lineTo(16, 48)
        ..lineTo(0, 28)
        ..lineTo(-16, 48)
        ..lineTo(-4, 16)
        ..cubicTo(-8, 4, -11, -24, 0, -30)
        ..close();
      canvas.drawPath(badan, cat);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WaletPainter old) => old.masuk != masuk;
}
