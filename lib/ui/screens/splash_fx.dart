import 'dart:ui' show lerpDouble;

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

class DeretLogoPainter extends CustomPainter {
  DeretLogoPainter(this.masuk);
  final double masuk;

  /// Urutan gambar: paling luar dulu, logo tengah terakhir (paling depan).
  static const _urutan = [-2, 2, -1, 1, 0];
  static const _jarak = 52.0;
  static const _kecil = .42;

  @override
  void paint(Canvas canvas, Size size) {
    final ms = masuk * kSplashMasukMs;
    final pusat = size.center(Offset.zero);
    final satu = faseSplash(ms, 1400, 2200, Curves.easeInOutCubic);
    final kilau = faseSplash(ms, 2250, 2950, Curves.easeInOut);
    final (atas, bawah) = bilahKyora(Offset.zero & size);

    for (final i in _urutan) {
      final awal = (i + 2) * 130.0;
      final muncul = faseSplash(ms, awal, awal + 550, Curves.easeOutCubic);
      final pudar = i == 0 ? 1.0 : (1 - satu) * (1 - .22 * i.abs());
      final alfa = muncul * pudar;
      if (alfa <= 0) continue;
      final lentur = faseSplash(ms, awal, awal + 550, Curves.easeOutBack);
      final skala = lerpDouble(
        _kecil * (.6 + .4 * lentur),
        i == 0 ? 1 : _kecil,
        satu,
      )!;

      canvas.save();
      canvas.translate(
        pusat.dx + i * _jarak * (1 - satu),
        pusat.dy + 36 * (1 - muncul),
      );
      canvas.scale(skala);
      canvas.translate(-pusat.dx, -pusat.dy);
      final cat = Paint()..color = kUnguLogo.withValues(alpha: alfa);
      canvas.drawPath(atas, cat);
      canvas.drawPath(bawah, cat);
      canvas.restore();
    }

    if (kilau > 0 && kilau < 1) {
      final logo = Path.combine(PathOperation.union, atas, bawah);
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
  bool shouldRepaint(DeretLogoPainter old) => old.masuk != masuk;
}
