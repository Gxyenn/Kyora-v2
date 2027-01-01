import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon halaman Pengaturan.
enum AturIkon {
  warna,
  kualitas,
  gestur,
  premium,
  level,
  privasi,
  notif,
  mode,
  sinkron,
  cache,
  transaksi,
  masukan,
  pengumuman,
  backup,
  kebijakan,
  info,
}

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
      case AturIkon.mode:
        // Dua kartu yang bertukar tempat.
        final geser = 3 * (1 - muncul);
        final belakang = RRect.fromRectAndRadius(
          Rect.fromLTWH(8 + geser, 3, 13, 13),
          const Radius.circular(4),
        );
        final depan = RRect.fromRectAndRadius(
          Rect.fromLTWH(3 - geser, 8, 13, 13),
          const Radius.circular(4),
        );
        canvas.drawRRect(belakang, garis);
        canvas.drawRRect(depan, isi);
        canvas.drawRRect(depan, garis);
      case AturIkon.sinkron:
        // Dua panah melingkar yang berputar.
        canvas.translate(12, 12);
        canvas.rotate(Curves.easeInOutCubic.transform(g) * math.pi * 2);
        canvas.drawCircle(Offset.zero, 3.4, isi);
        final kotak = Rect.fromCircle(center: Offset.zero, radius: 8.5);
        for (var i = 0; i < 2; i++) {
          canvas.save();
          canvas.rotate(i * math.pi);
          canvas.drawArc(kotak, math.pi * 1.1, math.pi * .75, false, garis);
          canvas.drawCircle(const Offset(8.3, -1.9), 1.6, titik);
          canvas.restore();
        }
      case AturIkon.cache:
        // Sapu kilat: petir dengan serpihan.
        final petir = Path()
          ..moveTo(13.5, 2.5)
          ..lineTo(5.5, 13.5)
          ..lineTo(11, 13.5)
          ..lineTo(10, 21.5)
          ..lineTo(18.5, 10)
          ..lineTo(13, 10)
          ..close();
        canvas.drawPath(petir, isi);
        canvas.drawPath(petir, garis);
        _bintang(canvas, const Offset(20, 18), 2.8 * muncul, titik);
        _bintang(canvas, const Offset(4.5, 5), 2.2 * muncul, titik);
      case AturIkon.transaksi:
        // Struk bergerigi yang barisnya tertulis.
        final struk = Path()
          ..moveTo(5, 3)
          ..lineTo(19, 3)
          ..lineTo(19, 21)
          ..lineTo(16.7, 19)
          ..lineTo(14.3, 21)
          ..lineTo(12, 19)
          ..lineTo(9.7, 21)
          ..lineTo(7.3, 19)
          ..lineTo(5, 21)
          ..close();
        canvas.drawPath(struk, isi);
        canvas.drawPath(struk, garis);
        canvas.drawLine(const Offset(8.5, 8), Offset(8.5 + 7 * g, 8), garis);
        canvas.drawLine(const Offset(8.5, 12), Offset(8.5 + 5 * g, 12), garis);
        _bintang(canvas, const Offset(20.5, 4), 2.6 * muncul, titik);
      case AturIkon.masukan:
        // Pesawat kertas yang meluncur masuk.
        canvas.translate(-5 * (1 - muncul), 5 * (1 - muncul));
        final pesawat = Path()
          ..moveTo(21, 3)
          ..lineTo(3, 10.5)
          ..lineTo(10.5, 13.5)
          ..lineTo(13.5, 21)
          ..close();
        canvas.drawPath(pesawat, isi);
        canvas.drawPath(pesawat, garis);
        canvas.drawLine(const Offset(10.5, 13.5), const Offset(21, 3), garis);
      case AturIkon.pengumuman:
        // Toa pengumuman dengan gelombang suara yang mengembang.
        canvas.translate(-1.5 * (1 - muncul), 0);
        final toa = Path()
          ..moveTo(4, 10)
          ..lineTo(15, 5)
          ..lineTo(15, 19)
          ..lineTo(4, 14)
          ..close();
        canvas.drawPath(toa, isi);
        canvas.drawPath(toa, garis);
        canvas.drawLine(const Offset(7, 14), const Offset(8.5, 20), garis);
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(15, 12), radius: 4.5 * muncul),
          -0.9,
          1.8,
          false,
          garis,
        );
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(15, 12), radius: 7.5 * muncul),
          -0.9,
          1.8,
          false,
          garis,
        );
      case AturIkon.backup:
        // Awan dengan panah naik: backup terupload ke Drive.
        final awan = Path()
          ..moveTo(6.5, 18.5)
          ..cubicTo(3.8, 18.5, 2.5, 16.6, 2.5, 14.6)
          ..cubicTo(2.5, 12.7, 3.9, 11.2, 5.7, 11)
          ..cubicTo(6.3, 7.9, 8.9, 5.8, 12, 5.8)
          ..cubicTo(15, 5.8, 17.3, 7.8, 18, 10.6)
          ..cubicTo(19.9, 11, 21.3, 12.6, 21.3, 14.6)
          ..cubicTo(21.3, 16.8, 19.6, 18.5, 17.4, 18.5)
          ..close();
        canvas.drawPath(awan, isi);
        canvas.drawPath(awan, garis);
        final naik = 2 * (1 - muncul);
        canvas.drawPath(
          Path()
            ..moveTo(12, 16.5 + naik)
            ..lineTo(12, 10.5 + naik)
            ..moveTo(9.8, 12.7 + naik)
            ..lineTo(12, 10.5 + naik)
            ..lineTo(14.2, 12.7 + naik),
          garis,
        );
      case AturIkon.kebijakan:
        // Gembok yang mengunci.
        final naik = 2.5 * (1 - muncul);
        canvas.drawPath(
          Path()
            ..moveTo(8, 10.5 - naik)
            ..lineTo(8, 8 - naik)
            ..cubicTo(8, 2 - naik, 16, 2 - naik, 16, 8 - naik)
            ..lineTo(16, 10.5 - naik),
          garis,
        );
        final badan = RRect.fromRectAndRadius(
          const Rect.fromLTRB(4.5, 10.5, 19.5, 21),
          const Radius.circular(4),
        );
        canvas.drawRRect(badan, isi);
        canvas.drawRRect(badan, garis);
        canvas.drawCircle(const Offset(12, 15.8), 1.8, titik);
      case AturIkon.info:
        // Gelembung huruf i.
        canvas.translate(0, -goyang.abs() * 3);
        canvas.drawCircle(const Offset(12, 12), 9.2 * muncul, isi);
        canvas.drawCircle(const Offset(12, 12), 9.2 * muncul, garis);
        canvas.drawCircle(const Offset(12, 7.8), 1.4, titik);
        canvas.drawLine(const Offset(12, 11.5), const Offset(12, 16.5), garis);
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
