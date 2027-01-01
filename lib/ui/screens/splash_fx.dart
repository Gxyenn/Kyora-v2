import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/kyora_logo.dart';

/// Logo Kyora muncul berderet lalu menyatu.
///
///   0–1100     lima logo muncul satu per satu dari kiri ke kanan
///   1400–2200  logo di samping merapat ke tengah, logo tengah membesar
///   2250–2950  kilau menyapu logo
///   2500–3400  nama "Kyora" muncul huruf demi huruf, lalu ditahan
const double kSplashMasukMs = 3800;

double faseSplash(
  double ms,
  double awal,
  double akhir, [
  Curve c = Curves.linear,
]) => c.transform(((ms - awal) / (akhir - awal)).clamp(0.0, 1.0));

/// Satu logo yang dirakit: delapan kepingan terbang dari luar, menyatu,
/// lalu disapu kilau.
class RakitLogoPainter extends CustomPainter {
  RakitLogoPainter(this.masuk);
  final double masuk;

  static const _keping = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = masuk * kSplashMasukMs;
    final pusat = size.center(Offset.zero);
    final kilau = faseSplash(ms, 2250, 2950, Curves.easeInOut);
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    final logo = Path.combine(PathOperation.union, atas, bawah);

    if (ms >= 2100) {
      // Utuh: digambar sekali supaya tidak ada garis sambungan.
      canvas.drawPath(logo, Paint()..color = kUnguLogo);
    } else {
      const sudut = 2 * pi / _keping;
      final r = size.longestSide;
      for (var i = 0; i < _keping; i++) {
        final awal = 150.0 + (i * 3 % _keping) * 110;
        final t = faseSplash(ms, awal, awal + 1100, Curves.easeOutCubic);
        if (t <= 0) continue;
        final arah = Offset.fromDirection((i + .5) * sudut);
        canvas.save();
        final geser = arah * (size.width * .75 * (1 - t));
        canvas.translate(pusat.dx + geser.dx, pusat.dy + geser.dy);
        canvas.rotate((i.isEven ? 1.2 : -1.2) * (1 - t));
        canvas.translate(-pusat.dx, -pusat.dy);
        canvas.clipPath(
          Path()
            ..moveTo(pusat.dx, pusat.dy)
            ..lineTo(
              pusat.dx + r * cos(i * sudut),
              pusat.dy + r * sin(i * sudut),
            )
            ..lineTo(
              pusat.dx + r * cos((i + 1) * sudut),
              pusat.dy + r * sin((i + 1) * sudut),
            )
            ..close(),
        );
        canvas.drawPath(logo, Paint()..color = kUnguLogo.withValues(alpha: t));
        canvas.restore();
      }
    }

    if (kilau > 0 && kilau < 1) {
      final x = size.width * (2 * kilau - .5);
      canvas.save();
      canvas.clipPath(logo);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: .65),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(x - 30, 0, 60, size.height)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RakitLogoPainter old) => old.masuk != masuk;
}
