import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon halaman Pengaturan.
enum AturIkon { warna, kualitas, gestur, premium, level, privasi, notif }

/// Ikon gambar sendiri, sebahasa dengan ikon navbar: garis membulat, isian
/// aksen, dan satu gerakan khas saat pertama tampil.
class KyoraAturIcon extends StatelessWidget {
  const KyoraAturIcon(this.jenis, {super.key, this.size = 26});

  final AturIkon jenis;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900),
    builder: (context, g, _) => CustomPaint(
      size: Size.square(size),
      painter: _PelukisAtur(jenis, g, K.accent),
    ),
  );
}

/// Digambar pada bidang 24x24.
class _PelukisAtur extends CustomPainter {
  const _PelukisAtur(this.jenis, this.g, this.aksen);

  final AturIkon jenis;
  final double g;
  final Color aksen;

  @override
  void paint(Canvas canvas, Size size) {
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    final isi = Paint()..color = aksen.withValues(alpha: .65);
    final titik = Paint()..color = Colors.white;
    // Goyangan yang meredam, nol di awal dan akhir.
    final goyang = math.sin(g * math.pi * 3) * (1 - g);
    final muncul = Curves.easeOutBack.transform(g);

    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (jenis) {
      case AturIkon.warna:
        // Tiga tetes cat yang berputar lalu bertumpuk.
        canvas.translate(12, 12);
        canvas.rotate((1 - g) * math.pi);
        for (var i = 0; i < 3; i++) {
          final s = i * math.pi * 2 / 3 - math.pi / 2;
          final c = Offset(math.cos(s), math.sin(s)) * (4.4 * muncul);
          if (i == 0) canvas.drawCircle(c, 5.4, isi);
          canvas.drawCircle(c, 5.4, garis);
        }
      case AturIkon.kualitas:
        // Kristal dengan kilau kecil.
        final kristal = Path()
          ..moveTo(7, 4)
          ..lineTo(17, 4)
          ..lineTo(21, 9.5)
          ..lineTo(12, 21)
          ..lineTo(3, 9.5)
          ..close();
        canvas.drawPath(kristal, isi);
        canvas.drawPath(kristal, garis);
        canvas.drawPath(
          Path()
            ..moveTo(3, 9.5)
            ..lineTo(21, 9.5)
            ..moveTo(9, 9.5)
            ..lineTo(12, 21)
            ..lineTo(15, 9.5),
          garis..strokeWidth = 1.2,
        );
        _bintang(canvas, const Offset(20, 3.5), 3 * muncul, titik);
      case AturIkon.gestur:
        // Titik sentuh dengan lintasan usap.
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(12, 14), radius: 10),
          math.pi * 1.15,
          math.pi * .7 * g,
          false,
          garis,
        );
        final x = 7 + 10 * Curves.easeInOutCubic.transform(g);
        final y = 14 - math.sin(g * math.pi) * 3;
        canvas.drawCircle(Offset(x, y), 5.2, isi);
        canvas.drawCircle(Offset(x, y), 5.2, garis);
        canvas.drawCircle(Offset(x, y), 1.6, titik);
      case AturIkon.premium:
        // Mahkota yang melompat.
        canvas.translate(0, -goyang.abs() * 4);
        final mahkota = Path()
          ..moveTo(4.5, 18)
          ..lineTo(3, 7)
          ..lineTo(8.5, 11)
          ..lineTo(12, 4.5)
          ..lineTo(15.5, 11)
          ..lineTo(21, 7)
          ..lineTo(19.5, 18)
          ..close();
        canvas.drawPath(mahkota, isi);
        canvas.drawPath(mahkota, garis);
        canvas.drawLine(const Offset(6, 21), const Offset(18, 21), garis);
      case AturIkon.level:
        // Dua pangkat naik dan bintang di puncak.
        for (var i = 0; i < 2; i++) {
          final y = 14.0 + i * 5 + (1 - muncul) * (4 + i * 3);
          canvas.drawPath(
            Path()
              ..moveTo(5, y + 3)
              ..lineTo(12, y - 1.5)
              ..lineTo(19, y + 3),
            garis,
          );
        }
        _bintang(canvas, const Offset(12, 6.5), 5.5 * muncul, isi);
        _bintang(canvas, const Offset(12, 6.5), 2.4 * muncul, titik);
      case AturIkon.privasi:
        // Mata di balik perisai yang berkedip.
        final perisai = Path()
          ..moveTo(12, 2.8)
          ..lineTo(20, 6)
          ..quadraticBezierTo(20, 17, 12, 21.5)
          ..quadraticBezierTo(4, 17, 4, 6)
          ..close();
        canvas.drawPath(perisai, isi);
        canvas.drawPath(perisai, garis);
        final buka = 1 - math.sin(g * math.pi) * .9;
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(12, 11.5),
            width: 9,
            height: 5.5 * buka,
          ),
          garis..strokeWidth = 1.4,
        );
        canvas.drawCircle(const Offset(12, 11.5), 1.5 * buka, titik);
      case AturIkon.notif:
        // Lonceng berayun dengan titik kabar.
        canvas.translate(12, 4);
        canvas.rotate(goyang * .5);
        canvas.translate(-12, -4);
        final lonceng = Path()
          ..moveTo(4.5, 17)
          ..quadraticBezierTo(6.5, 15, 6.5, 10)
          ..cubicTo(6.5, 2.8, 17.5, 2.8, 17.5, 10)
          ..quadraticBezierTo(17.5, 15, 19.5, 17)
          ..close();
        canvas.drawPath(lonceng, isi);
        canvas.drawPath(lonceng, garis);
        canvas.drawLine(const Offset(10, 20.5), const Offset(14, 20.5), garis);
        canvas.drawCircle(const Offset(18, 5.5), 2.8 * muncul, titik);
    }
    canvas.restore();
  }

  void _bintang(Canvas canvas, Offset c, double r, Paint kuas) {
    canvas.drawPath(
      Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
        ..close(),
      kuas,
    );
  }

  @override
  bool shouldRepaint(_PelukisAtur old) =>
      old.g != g || old.jenis != jenis || old.aksen != aksen;
}
