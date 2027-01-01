import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/kyora_logo.dart';

/// Kitsune (rubah roh) yang berubah wujud menjadi monogram Kyora.
///
///   0–1100     lima api rubah (kitsunebi) berputar masuk ke tengah
///   600–1300   wajah kitsune muncul
///   1300–2300  mata terbuka, lalu berkedip sekali
///   2300–3300  belahan kiri/kanan wajah melebur jadi kedua bagian logo
///   3100–3600  logo asli mengambil alih, disusul cincin cahaya
///   3300–4100  nama "Kyora" muncul huruf demi huruf, lalu ditahan
const double kSplashMasukMs = 4600;

double faseSplash(
  double ms,
  double awal,
  double akhir, [
  Curve c = Curves.linear,
]) => c.transform(((ms - awal) / (akhir - awal)).clamp(0.0, 1.0));

class RubahPainter extends CustomPainter {
  RubahPainter(this.masuk);
  final double masuk;

  static const _n = 64;
  static const _terang = Color(0xFFEDE9FE);
  static const _gelap = Color(0xFF0C0818);

  /// Belahan wajah; [s] 1 kiri, -1 kanan (cermin).
  Path _kepala(double s) => Path()
      ..moveTo(0, -34)
      ..lineTo(s * -22, -36)
      ..cubicTo(s * -36, -52, s * -50, -68, s * -66, -76)
      ..cubicTo(s * -73, -54, s * -73, -30, s * -64, -10)
      ..cubicTo(s * -68, 3, s * -73, 14, s * -82, 23)
      ..lineTo(s * -60, 29)
      ..cubicTo(s * -46, 47, s * -22, 60, 0, 68)
      ..close();

  Path _telinga(double s) => Path()
      ..moveTo(s * -60, -62)
      ..cubicTo(s * -50, -56, s * -42, -48, s * -35, -39)
      ..cubicTo(s * -43, -36, s * -52, -31, s * -58, -24)
      ..cubicTo(s * -63, -36, s * -63, -50, s * -60, -62)
      ..close();

  Path _pipi(double s) => Path()
      ..moveTo(s * -74, 22)
      ..cubicTo(s * -52, 17, s * -30, 22, s * -16, 36)
      ..lineTo(0, 50)
      ..lineTo(0, 68)
      ..cubicTo(s * -22, 60, s * -46, 47, s * -60, 29)
      ..close();

  Path _mata(double s) => Path()
      ..moveTo(s * -45, -3)
      ..cubicTo(s * -34, -4, s * -23, 1, s * -16, 11)
      ..cubicTo(s * -28, 13, s * -40, 8, s * -45, -3)
      ..close();

  Path _hidung(double s) => Path()
      ..moveTo(s * -7, 55)
      ..cubicTo(s * -3, 53, 0, 53, 0, 53)
      ..lineTo(0, 63)
      ..cubicTo(s * -3, 61, s * -6, 58, s * -7, 55)
      ..close();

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

    // Api rubah: berputar merapat, padam saat wajah muncul.
    for (var i = 0; i < 5; i++) {
      for (var ekor = 8; ekor >= 0; ekor--) {
        final lalu = ms - ekor * 32 - i * 60;
        final t = faseSplash(lalu, 0, 1100, Curves.easeInOutSine);
        final padam = 1 - faseSplash(ms, 900, 1300);
        if (lalu <= 0 || padam <= 0) continue;
        final sudut = i * math.pi * 2 / 5 + t * math.pi * 2.2;
        final jari = 190 * (1 - t) + 6;
        final f = 1 - ekor / 9;
        canvas.drawCircle(
          pusat + Offset(math.cos(sudut), math.sin(sudut)) * jari,
          7 * f,
          Paint()
            ..color = Color.lerp(
              kUnguLogo,
              _terang,
              f,
            )!.withValues(alpha: .8 * f * padam),
        );
      }
    }

    final muncul = faseSplash(ms, 600, 1300, Curves.easeOut);
    if (muncul <= 0) return;

    canvas.save();
    canvas.translate(pusat.dx, pusat.dy);
    final skala = .6 + .4 * faseSplash(ms, 600, 1500, Curves.easeOutBack);
    canvas.scale(skala + (1 - skala) * morf);

    final (atas, bawah) = bilahKyora(Offset.zero & size);
    var kiri = _kepala(1), kanan = _kepala(-1);
    if (morf > 0) {
      kiri = _lebur(kiri, atas.shift(-pusat), morf);
      kanan = _lebur(kanan, bawah.shift(-pusat), morf);
    }
    final alfa = muncul * (1 - hilang);
    final cat = Paint()..color = kUnguLogo.withValues(alpha: alfa);
    canvas.drawPath(kiri, cat);
    canvas.drawPath(kanan, cat);

    // Rincian wajah memudar sebelum bentuknya melebur.
    final rinci = muncul * (1 - faseSplash(ms, 2200, 2600));
    if (rinci > 0) {
      final terang = Paint()..color = _terang.withValues(alpha: rinci);
      final gelap = Paint()..color = _gelap.withValues(alpha: rinci);
      // Mata: terbuka perlahan, lalu satu kedipan.
      final kedip = math.sin(faseSplash(ms, 1850, 2050) * math.pi);
      final buka =
          faseSplash(ms, 1300, 1600, Curves.easeOutBack) * (1 - .9 * kedip);
      for (final s in const [1.0, -1.0]) {
        canvas.drawPath(_telinga(s), terang);
        canvas.drawPath(_pipi(s), terang);
        canvas.drawPath(_hidung(s), gelap);
        canvas.save();
        canvas.translate(0, 4);
        canvas.scale(1, math.max(.08, buka));
        canvas.translate(0, -4);
        canvas.drawPath(_mata(s), gelap);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RubahPainter old) => old.masuk != masuk;
}
