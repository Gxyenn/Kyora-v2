
import 'package:flutter/material.dart';

import '../widgets/kyora_logo.dart';

/// Logo Kyora muncul berderet lalu menyatu.
///
///   0–1100     lima logo muncul satu per satu dari kiri ke kanan
///   1400–2200  logo di samping merapat ke tengah, logo tengah membesar
///   2250–2950  kilau menyapu logo
///   2500–3400  nama "Kyora" muncul huruf demi huruf, lalu ditahan
const double kSplashMasukMs = 2200;

double faseSplash(
  double ms,
  double awal,
  double akhir, [
  Curve c = Curves.linear,
]) => c.transform(((ms - awal) / (akhir - awal)).clamp(0.0, 1.0));

/// Satu logo yang membesar halus sambil memudar masuk.
class LogoMasukPainter extends CustomPainter {
  LogoMasukPainter(this.masuk);
  final double masuk;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = masuk * kSplashMasukMs;
    final alfa = faseSplash(ms, 0, 900, Curves.easeOut);
    if (alfa <= 0) return;
    final skala = .72 + .28 * faseSplash(ms, 0, 1200, Curves.easeOutCubic);
    final pusat = size.center(Offset.zero);
    final (atas, bawah) = bilahKyora(Offset.zero & size);
    canvas.translate(pusat.dx, pusat.dy);
    canvas.scale(skala);
    canvas.translate(-pusat.dx, -pusat.dy);
    canvas.drawPath(
      Path.combine(PathOperation.union, atas, bawah),
      Paint()..color = kUnguLogo.withValues(alpha: alfa),
    );
  }

  @override
  bool shouldRepaint(LogoMasukPainter old) => old.masuk != masuk;
}
