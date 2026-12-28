import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Ikon gambar sendiri untuk Edit Profil, chat, dan kartu gift.
enum EditIkon {
  profil,
  border,
  warna,
  badge,
  nama,
  username,
  bio,
  ikonProfil,
  foto,
  atur,
  blur,
  hapus,
  kunci,
  pensil,
  salin,
  stiker,
  polling,
  hadiah,
  simpan,
}

/// Ikon gambar sendiri, sebahasa dengan ikon navbar: garis saat diam, terisi
/// saat aktif, dengan satu gerakan khas tiap kali muncul atau dipilih.
class KyoraEditIcon extends StatelessWidget {
  const KyoraEditIcon(
    this.jenis, {
    super.key,
    this.size = 24,
    this.aktif = true,
    this.warna,
  });

  final EditIkon jenis;
  final double size;
  final bool aktif;
  final Color? warna;

  @override
  Widget build(BuildContext context) {
    final diam = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      // Kunci per status supaya gerakan diulang saat tab dipilih.
      key: ValueKey((jenis, aktif)),
      tween: Tween(begin: diam || !aktif ? 1 : 0, end: 1),
      duration: diam ? Duration.zero : const Duration(milliseconds: 620),
      builder: (context, g, _) => CustomPaint(
        size: Size.square(size),
        painter: _PelukisEdit(
          jenis,
          g,
          aktif,
          warna ?? (aktif ? Colors.white : K.muted),
          K.accent,
        ),
      ),
    );
  }
}

/// Digambar pada bidang 24x24.
class _PelukisEdit extends CustomPainter {
  const _PelukisEdit(this.jenis, this.g, this.aktif, this.warna, this.aksen);

  final EditIkon jenis;
  final double g;
  final bool aktif;
  final Color warna, aksen;

  @override
  void paint(Canvas canvas, Size size) {
    final garis = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = warna;
    final isi = Paint()..color = aksen.withValues(alpha: aktif ? .65 : 0);
    final titik = Paint()..color = warna;
    final muncul = Curves.easeOutBack.transform(g);
    final lompat = math.sin(g * math.pi * 2) * (1 - g);

    void bentuk(Path p) {
      canvas.drawPath(p, isi);
      canvas.drawPath(p, garis);
    }

    void lingkaran(Offset c, double r) =>
        bentuk(Path()..addOval(Rect.fromCircle(center: c, radius: r)));

    void kotak(Rect r, double sudut) => bentuk(
      Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(sudut))),
    );

    // Bintang empat sudut, tanda khas Kyora.
    void kilau(Offset c, double r) {
      final p = Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r);
      canvas.drawPath(p, titik);
    }

    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    switch (jenis) {
      case EditIkon.profil:
        // Kepala mengangguk, bahu lebar, sehelai ahoge.
        final k = Offset(12, 9 - lompat.abs() * 3);
        lingkaran(k, 4.4);
        canvas.drawPath(
          Path()
            ..moveTo(k.dx, k.dy - 4.4)
            ..quadraticBezierTo(k.dx + .5, k.dy - 7.5, k.dx + 3.5, k.dy - 6),
          garis,
        );
        bentuk(
          Path()
            ..moveTo(4, 21)
            ..cubicTo(4, 14, 20, 14, 20, 21)
            ..close(),
        );
      case EditIkon.border:
        // Bingkai segi enam berputar mengunci di sekeliling inti.
        canvas.save();
        canvas.translate(12, 12);
        canvas.rotate((1 - muncul) * math.pi / 2);
        final hex = Path();
        for (var i = 0; i < 6; i++) {
          final s = i * math.pi / 3 - math.pi / 2;
          final p = Offset(math.cos(s), math.sin(s)) * 9.5;
          i == 0 ? hex.moveTo(p.dx, p.dy) : hex.lineTo(p.dx, p.dy);
        }
        bentuk(hex..close());
        canvas.restore();
        canvas.drawCircle(const Offset(12, 12), 3.6 * muncul, garis);
        kilau(const Offset(20, 4.5), 3 * muncul);
      case EditIkon.warna:
        // Tetes tinta jatuh lalu memantul.
        canvas.translate(0, -6 * (1 - Curves.bounceOut.transform(g)));
        bentuk(
          Path()
            ..moveTo(11, 3)
            ..cubicTo(14, 8, 17.5, 11, 17.5, 14.5)
            ..cubicTo(17.5, 23, 4.5, 23, 4.5, 14.5)
            ..cubicTo(4.5, 11, 8, 8, 11, 3)
            ..close(),
        );
        canvas.drawArc(
          const Rect.fromLTRB(7.5, 11.5, 14.5, 18),
          math.pi * .55,
          math.pi * .45,
          false,
          garis,
        );
        kilau(const Offset(19, 6), 3.2 * muncul);
      case EditIkon.badge:
        // Perisai bersayap pita dengan bintang di tengah.
        canvas.translate(12, 12);
        canvas.scale(.6 + .4 * muncul);
        canvas.translate(-12, -12);
        bentuk(
          Path()
            ..moveTo(12, 2.5)
            ..lineTo(20, 6)
            ..lineTo(18.5, 16)
            ..lineTo(12, 21.5)
            ..lineTo(5.5, 16)
            ..lineTo(4, 6)
            ..close(),
        );
        kilau(const Offset(12, 11), 4.6 * muncul);
      case EditIkon.nama:
        // Label gantung yang berayun.
        canvas.translate(12, 4);
        canvas.rotate(lompat * .5);
        canvas.translate(-12, -4);
        bentuk(
          Path()
            ..moveTo(12, 3)
            ..lineTo(19, 9)
            ..lineTo(19, 21)
            ..lineTo(5, 21)
            ..lineTo(5, 9)
            ..close(),
        );
        canvas.drawCircle(const Offset(12, 8.5), 1.4, titik);
        canvas.drawLine(const Offset(8.5, 13.5), Offset(8.5 + 7 * g, 13.5), garis);
        canvas.drawLine(const Offset(8.5, 17), Offset(8.5 + 4.5 * g, 17), garis);
      case EditIkon.username:
        // Gelembung berekor berisi @.
        canvas.translate(0, -lompat.abs() * 3);
        bentuk(
          Path()
            ..addOval(const Rect.fromLTRB(3, 3, 21, 21))
            ..moveTo(5, 17)
            ..lineTo(3, 21.5)
            ..lineTo(8, 20),
        );
        canvas.drawCircle(const Offset(11.5, 12), 2.8, garis);
        canvas.drawArc(
          const Rect.fromLTRB(11.3, 7, 17.3, 17),
          math.pi,
          -math.pi * 1.1 * g,
          false,
          garis,
        );
      case EditIkon.bio:
        // Gulungan cerita yang barisnya tertulis.
        kotak(const Rect.fromLTRB(5, 4, 19, 20), 3);
        canvas.drawLine(const Offset(3.5, 4), const Offset(20.5, 4), garis);
        canvas.drawLine(const Offset(3.5, 20), const Offset(20.5, 20), garis);
        for (var i = 0; i < 3; i++) {
          final p = Interval(i * .2, .6 + i * .2).transform(g);
          final y = 8.5 + i * 3.5;
          canvas.drawLine(
            Offset(8.5, y),
            Offset(8.5 + (i == 2 ? 4 : 7) * p, y),
            garis,
          );
        }
      case EditIkon.ikonProfil:
        // Kepala bertelinga kucing.
        canvas.translate(12, 14);
        canvas.scale(.7 + .3 * muncul);
        canvas.translate(-12, -14);
        bentuk(
          Path()
            ..moveTo(4, 13)
            ..lineTo(4.5, 3.5)
            ..lineTo(10, 7)
            ..quadraticBezierTo(12, 6.6, 14, 7)
            ..lineTo(19.5, 3.5)
            ..lineTo(20, 13)
            ..cubicTo(20, 23.5, 4, 23.5, 4, 13)
            ..close(),
        );
        final mata = 1.4 * Curves.easeOut.transform(g);
        canvas.drawCircle(const Offset(9, 13.5), mata, titik);
        canvas.drawCircle(const Offset(15, 13.5), mata, titik);
      case EditIkon.foto:
        // Polaroid miring yang jatuh tegak.
        canvas.translate(12, 12);
        canvas.rotate(-.12 - (1 - muncul) * .5);
        canvas.translate(-12, -12);
        kotak(const Rect.fromLTRB(4, 3.5, 20, 21), 3);
        canvas.drawPath(
          Path()
            ..moveTo(6.5, 15.5)
            ..lineTo(10.5, 10.5)
            ..lineTo(13.5, 13.5)
            ..lineTo(15, 12)
            ..lineTo(17.5, 15.5)
            ..close(),
          garis,
        );
        kilau(const Offset(15.5, 7.5), 2.8 * muncul);
      case EditIkon.atur:
        // Dua penggeser yang meluncur.
        for (var i = 0; i < 2; i++) {
          final y = i == 0 ? 8.0 : 16.0;
          final x = i == 0 ? 6 + 9 * muncul : 18 - 9 * muncul;
          canvas.drawLine(Offset(3.5, y), Offset(20.5, y), garis);
          canvas.drawCircle(Offset(x, y), 3, Paint()..color = aksen);
          canvas.drawCircle(Offset(x, y), 3, garis);
        }
      case EditIkon.blur:
        // Lensa dengan titik-titik yang memudar.
        lingkaran(const Offset(10, 12), 6.5);
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(
            Offset(18.5 + i * .8, 7.0 + i * 5),
            (1.8 - i * .3) * muncul,
            Paint()..color = warna.withValues(alpha: 1 - i * .28),
          );
        }
      case EditIkon.hapus:
        // Tempat sampah yang tutupnya terangkat.
        bentuk(
          Path()
            ..moveTo(5.5, 8.5)
            ..lineTo(18.5, 8.5)
            ..lineTo(17, 21)
            ..lineTo(7, 21)
            ..close(),
        );
        canvas.save();
        canvas.translate(4, 6);
        canvas.rotate(-lompat.abs());
        canvas.drawLine(Offset.zero, const Offset(16, 0), garis);
        canvas.drawLine(const Offset(5.5, -2.5), const Offset(10.5, -2.5), garis);
        canvas.restore();
        canvas.drawLine(const Offset(10, 12), const Offset(10, 17.5), garis);
        canvas.drawLine(const Offset(14, 12), const Offset(14, 17.5), garis);
      case EditIkon.kunci:
        final naik = 2.5 * (1 - muncul);
        canvas.drawPath(
          Path()
            ..moveTo(8, 10.5 - naik)
            ..lineTo(8, 8 - naik)
            ..cubicTo(8, 2 - naik, 16, 2 - naik, 16, 8 - naik)
            ..lineTo(16, 10.5 - naik),
          garis,
        );
        kotak(const Rect.fromLTRB(5, 10.5, 19, 21), 4);
        kilau(const Offset(12, 15.7), 3.2 * muncul);
      case EditIkon.pensil:
        // Pena miring yang menggores.
        canvas.translate(lompat * 3, -lompat * 3);
        bentuk(
          Path()
            ..moveTo(4, 20)
            ..lineTo(5.5, 14.5)
            ..lineTo(15.5, 4.5)
            ..quadraticBezierTo(17.5, 3, 19.5, 4.5)
            ..quadraticBezierTo(21, 6.5, 19.5, 8.5)
            ..lineTo(9.5, 18.5)
            ..close(),
        );
        canvas.drawLine(const Offset(13.5, 6.5), const Offset(17.5, 10.5), garis);
        canvas.drawLine(const Offset(12, 21), Offset(12 + 8 * g, 21), garis);
      case EditIkon.salin:
        kotak(const Rect.fromLTRB(3.5, 3.5, 15, 15), 3);
        final geser = 3 * muncul;
        kotak(Rect.fromLTWH(6 + geser, 6 + geser, 11.5, 11.5), 3);
      case EditIkon.stiker:
        // Stiker berwajah dengan sudut yang terkelupas.
        bentuk(
          Path()
            ..moveTo(12, 3)
            ..cubicTo(-.5, 3, -.5, 21, 12, 21)
            ..lineTo(21, 12)
            ..cubicTo(21, 6.5, 17, 3, 12, 3)
            ..close(),
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 21)
            ..quadraticBezierTo(12, 12, 21, 12),
          garis,
        );
        canvas.drawCircle(const Offset(7.8, 9.5), 1.3 * muncul, titik);
        canvas.drawCircle(const Offset(13.5, 8.5), 1.3 * muncul, titik);
        canvas.drawArc(
          const Rect.fromLTRB(7, 9.5, 12, 15.5),
          math.pi * .2,
          math.pi * .6 * g,
          false,
          garis,
        );
      case EditIkon.polling:
        // Tiga batang yang tumbuh bergantian.
        for (var i = 0; i < 3; i++) {
          final p = Curves.easeOutBack.transform(
            Interval(i * .15, .6 + i * .15).transform(g),
          );
          final tinggi = const [9.0, 16.0, 12.0][i] * p;
          kotak(Rect.fromLTWH(3.5 + i * 6.3, 21 - tinggi, 4.4, tinggi), 2);
        }
        kilau(const Offset(19, 4.5), 2.8 * muncul);
      case EditIkon.hadiah:
        // Kado yang tutupnya melompat.
        kotak(const Rect.fromLTRB(5, 11.5, 19, 21), 2.5);
        canvas.translate(0, -lompat.abs() * 3.5);
        kotak(const Rect.fromLTRB(3.5, 7.5, 20.5, 11.5), 1.8);
        canvas.drawLine(const Offset(12, 7.5), const Offset(12, 20), garis);
        canvas.drawPath(
          Path()
            ..moveTo(12, 7.5)
            ..cubicTo(3, 6, 7, -1, 12, 7.5)
            ..cubicTo(17, -1, 21, 6, 12, 7.5),
          garis,
        );
      case EditIkon.simpan:
        // Pita penanda yang jatuh, berbintang.
        canvas.translate(0, -6 * (1 - Curves.bounceOut.transform(g)));
        bentuk(
          Path()
            ..moveTo(6, 3.5)
            ..lineTo(18, 3.5)
            ..lineTo(18, 20.5)
            ..lineTo(12, 16.5)
            ..lineTo(6, 20.5)
            ..close(),
        );
        kilau(const Offset(12, 9.5), 3.6 * muncul);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisEdit old) =>
      old.g != g ||
      old.jenis != jenis ||
      old.aktif != aktif ||
      old.warna != warna ||
      old.aksen != aksen;
}
