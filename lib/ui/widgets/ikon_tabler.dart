import 'package:flutter/material.dart';

/// Ikon dari Tabler Icons (https://tabler.io/icons), lisensi MIT,
/// © 2020-2025 Paweł Kuna. Dibangkitkan dari berkas SVG @tabler/icons 3.34.0.
enum Tabler {
  messageCircle,
  bell,
  arrowsExchange,
  users,
  homeHeart,
  hearts,
  mailHeart,
  headphones,
  book,
  download,
  logout,
  receipt,
  inbox,
  idBadge,
  pencil,
  settings,
  arrowLeft,
  x,
  messages,
  checks,
  adjustments,
  usersGroup,
  search,
  send,
  speakerphone,
  messageDots,
  shieldCheck,
}

class IkonTabler extends StatelessWidget {
  const IkonTabler(this.ikon, {super.key, this.size = 24, this.warna = Colors.white});

  final Tabler ikon;
  final double size;
  final Color warna;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _PelukisTabler(ikon, warna)),
  );
}

class _PelukisTabler extends CustomPainter {
  const _PelukisTabler(this.ikon, this.warna);
  final Tabler ikon;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      _path(ikon),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = warna,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PelukisTabler old) =>
      old.ikon != ikon || old.warna != warna;
}

Path _path(Tabler ikon) => switch (ikon) {
  Tabler.messageCircle => Path()
    ..moveTo(3, 20)
    ..lineTo(4.3, 16.1)
    ..cubicTo(1.976, 12.663, 2.874, 8.228, 6.4, 5.726)
    ..cubicTo(9.926, 3.225, 14.99, 3.43, 18.245, 6.206)
    ..cubicTo(21.5, 8.983, 21.94, 13.472, 19.274, 16.707)
    ..cubicTo(16.608, 19.942, 11.659, 20.922, 7.7, 19)
    ..lineTo(3, 20),
  Tabler.bell => Path()
    ..moveTo(10, 5)
    ..arcToPoint(const Offset(14, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: true)
    ..arcToPoint(const Offset(18, 11), radius: const Radius.elliptical(7, 7), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(18, 14)
    ..arcToPoint(const Offset(20, 17), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(4, 17)
    ..arcToPoint(const Offset(6, 14), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(6, 11)
    ..arcToPoint(const Offset(10, 5), radius: const Radius.elliptical(7, 7), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(9, 17)
    ..lineTo(9, 18)
    ..arcToPoint(const Offset(15, 18), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(15, 17),
  Tabler.arrowsExchange => Path()
    ..moveTo(7, 10)
    ..lineTo(21, 10)
    ..lineTo(17, 6)
    ..moveTo(17, 14)
    ..lineTo(3, 14)
    ..lineTo(7, 18),
  Tabler.users => Path()
    ..moveTo(9, 7)
    ..moveTo(5, 7)
    ..arcToPoint(const Offset(13, 7), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(5, 7), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(3, 21)
    ..lineTo(3, 19)
    ..arcToPoint(const Offset(7, 15), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(11, 15)
    ..arcToPoint(const Offset(15, 19), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(15, 21)
    ..moveTo(16, 3.13)
    ..arcToPoint(const Offset(16, 10.88), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(21, 21)
    ..lineTo(21, 19)
    ..arcToPoint(const Offset(18, 15.15), radius: const Radius.elliptical(4, 4), rotation: 0, largeArc: false, clockwise: false),
  Tabler.homeHeart => Path()
    ..moveTo(21, 12)
    ..lineTo(12, 3)
    ..lineTo(3, 12)
    ..lineTo(5, 12)
    ..lineTo(5, 19)
    ..arcToPoint(const Offset(7, 21), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(13, 21)
    ..moveTo(9, 21)
    ..lineTo(9, 15)
    ..arcToPoint(const Offset(11, 13), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(13, 13)
    ..cubicTo(13.39, 13, 13.754, 13.112, 14.061, 13.304)
    ..moveTo(19, 21.5)
    ..lineTo(21.518, 18.92)
    ..arcToPoint(const Offset(21.518, 16.507), radius: const Radius.elliptical(1.74, 1.74), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(19.172, 16.507), radius: const Radius.elliptical(1.627, 1.627), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(19.004, 16.679)
    ..lineTo(18.836, 16.507)
    ..arcToPoint(const Offset(16.49, 16.507), radius: const Radius.elliptical(1.627, 1.627), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(16.49, 18.919), radius: const Radius.elliptical(1.74, 1.74), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(19, 21.509)
    ..close(),
  Tabler.hearts => Path()
    ..moveTo(14.017, 18)
    ..lineTo(12, 20)
    ..lineTo(4.5, 12.572)
    ..arcToPoint(const Offset(12, 6.006), radius: const Radius.elliptical(5, 5), rotation: 0, largeArc: true, clockwise: true)
    ..arcToPoint(const Offset(20.153, 11.79), radius: const Radius.elliptical(5, 5), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(15.99, 20)
    ..lineTo(20.187, 15.777)
    ..arcToPoint(const Offset(20.187, 11.829), radius: const Radius.elliptical(2.81, 2.81), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(16.277, 11.822), radius: const Radius.elliptical(2.747, 2.747), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(15.997, 12.104)
    ..lineTo(15.718, 11.821)
    ..arcToPoint(const Offset(11.808, 11.814), radius: const Radius.elliptical(2.747, 2.747), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(11.801, 15.762), radius: const Radius.elliptical(2.81, 2.81), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(15.983, 20)
    ..close(),
  Tabler.mailHeart => Path()
    ..moveTo(10.5, 19)
    ..lineTo(5, 19)
    ..arcToPoint(const Offset(3, 17), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(3, 7)
    ..arcToPoint(const Offset(5, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(19, 5)
    ..arcToPoint(const Offset(21, 7), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 11)
    ..moveTo(3, 7)
    ..lineTo(12, 13)
    ..lineTo(14.983, 11.011)
    ..lineTo(21, 7)
    ..moveTo(18, 22)
    ..lineTo(21.35, 18.716)
    ..arcToPoint(const Offset(21.355, 15.645), radius: const Radius.elliptical(2.143, 2.143), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(18.226, 15.639), radius: const Radius.elliptical(2.242, 2.242), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(18.002, 15.859)
    ..lineTo(17.779, 15.639)
    ..arcToPoint(const Offset(14.651, 15.633), radius: const Radius.elliptical(2.242, 2.242), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(14.645, 18.704), radius: const Radius.elliptical(2.143, 2.143), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(18, 22)
    ..close(),
  Tabler.headphones => Path()
    ..moveTo(4, 13)
    ..moveTo(4, 15)
    ..arcToPoint(const Offset(6, 13), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(7, 13)
    ..arcToPoint(const Offset(9, 15), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(9, 18)
    ..arcToPoint(const Offset(7, 20), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(6, 20)
    ..arcToPoint(const Offset(4, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..close()
    ..moveTo(15, 13)
    ..moveTo(15, 15)
    ..arcToPoint(const Offset(17, 13), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(18, 13)
    ..arcToPoint(const Offset(20, 15), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(20, 18)
    ..arcToPoint(const Offset(18, 20), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(17, 20)
    ..arcToPoint(const Offset(15, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..close()
    ..moveTo(4, 15)
    ..lineTo(4, 12)
    ..arcToPoint(const Offset(20, 12), radius: const Radius.elliptical(8, 8), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(20, 15),
  Tabler.book => Path()
    ..moveTo(3, 19)
    ..arcToPoint(const Offset(12, 19), radius: const Radius.elliptical(9, 9), rotation: 0, largeArc: false, clockwise: true)
    ..arcToPoint(const Offset(21, 19), radius: const Radius.elliptical(9, 9), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(3, 6)
    ..arcToPoint(const Offset(12, 6), radius: const Radius.elliptical(9, 9), rotation: 0, largeArc: false, clockwise: true)
    ..arcToPoint(const Offset(21, 6), radius: const Radius.elliptical(9, 9), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(3, 6)
    ..lineTo(3, 19)
    ..moveTo(12, 6)
    ..lineTo(12, 19)
    ..moveTo(21, 6)
    ..lineTo(21, 19),
  Tabler.download => Path()
    ..moveTo(4, 17)
    ..lineTo(4, 19)
    ..arcToPoint(const Offset(6, 21), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(18, 21)
    ..arcToPoint(const Offset(20, 19), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(20, 17)
    ..moveTo(7, 11)
    ..lineTo(12, 16)
    ..lineTo(17, 11)
    ..moveTo(12, 4)
    ..lineTo(12, 16),
  Tabler.logout => Path()
    ..moveTo(14, 8)
    ..lineTo(14, 6)
    ..arcToPoint(const Offset(12, 4), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(5, 4)
    ..arcToPoint(const Offset(3, 6), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(3, 18)
    ..arcToPoint(const Offset(5, 20), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(12, 20)
    ..arcToPoint(const Offset(14, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..lineTo(14, 16)
    ..moveTo(9, 12)
    ..lineTo(21, 12)
    ..lineTo(18, 9)
    ..moveTo(18, 15)
    ..lineTo(21, 12),
  Tabler.receipt => Path()
    ..moveTo(5, 21)
    ..lineTo(5, 5)
    ..arcToPoint(const Offset(7, 3), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(17, 3)
    ..arcToPoint(const Offset(19, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(19, 21)
    ..lineTo(16, 19)
    ..lineTo(14, 21)
    ..lineTo(12, 19)
    ..lineTo(10, 21)
    ..lineTo(8, 19)
    ..lineTo(5, 21)
    ..moveTo(9, 7)
    ..lineTo(15, 7)
    ..moveTo(9, 11)
    ..lineTo(15, 11)
    ..moveTo(13, 15)
    ..lineTo(15, 15),
  Tabler.inbox => Path()
    ..moveTo(4, 4)
    ..moveTo(4, 6)
    ..arcToPoint(const Offset(6, 4), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(18, 4)
    ..arcToPoint(const Offset(20, 6), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(20, 18)
    ..arcToPoint(const Offset(18, 20), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(6, 20)
    ..arcToPoint(const Offset(4, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..close()
    ..moveTo(4, 13)
    ..lineTo(7, 13)
    ..lineTo(10, 16)
    ..lineTo(14, 16)
    ..lineTo(17, 13)
    ..lineTo(20, 13),
  Tabler.idBadge => Path()
    ..moveTo(3, 4)
    ..moveTo(3, 7)
    ..arcToPoint(const Offset(6, 4), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(18, 4)
    ..arcToPoint(const Offset(21, 7), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 17)
    ..arcToPoint(const Offset(18, 20), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(6, 20)
    ..arcToPoint(const Offset(3, 17), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..close()
    ..moveTo(9, 10)
    ..moveTo(7, 10)
    ..arcToPoint(const Offset(11, 10), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(7, 10), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(15, 8)
    ..lineTo(17, 8)
    ..moveTo(15, 12)
    ..lineTo(17, 12)
    ..moveTo(7, 16)
    ..lineTo(17, 16),
  Tabler.pencil => Path()
    ..moveTo(4, 20)
    ..lineTo(8, 20)
    ..lineTo(18.5, 9.5)
    ..arcToPoint(const Offset(14.5, 5.5), radius: const Radius.elliptical(2.828, 2.828), rotation: 0, largeArc: true, clockwise: false)
    ..lineTo(4, 16)
    ..lineTo(4, 20)
    ..moveTo(13.5, 6.5)
    ..lineTo(17.5, 10.5),
  Tabler.settings => Path()
    ..moveTo(10.325, 4.317)
    ..cubicTo(10.751, 2.561, 13.249, 2.561, 13.675, 4.317)
    ..arcToPoint(const Offset(16.248, 5.383), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(17.791, 4.443, 19.558, 6.209, 18.618, 7.753)
    ..arcToPoint(const Offset(19.683, 10.325), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(21.439, 10.751, 21.439, 13.249, 19.683, 13.675)
    ..arcToPoint(const Offset(18.617, 16.248), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(19.557, 17.791, 17.791, 19.558, 16.247, 18.618)
    ..arcToPoint(const Offset(13.675, 19.683), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(13.249, 21.439, 10.751, 21.439, 10.325, 19.683)
    ..arcToPoint(const Offset(7.752, 18.617), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(6.209, 19.557, 4.442, 17.791, 5.382, 16.247)
    ..arcToPoint(const Offset(4.317, 13.675), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(2.561, 13.249, 2.561, 10.751, 4.317, 10.325)
    ..arcToPoint(const Offset(5.383, 7.752), radius: const Radius.elliptical(1.724, 1.724), rotation: 0, largeArc: false, clockwise: false)
    ..cubicTo(4.443, 6.209, 6.209, 4.442, 7.753, 5.382)
    ..cubicTo(8.753, 5.99, 10.049, 5.452, 10.325, 4.317)
    ..close()
    ..moveTo(9, 12)
    ..arcToPoint(const Offset(15, 12), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(9, 12), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: false),
  Tabler.arrowLeft => Path()
    ..moveTo(5, 12)
    ..lineTo(19, 12)
    ..moveTo(5, 12)
    ..lineTo(11, 18)
    ..moveTo(5, 12)
    ..lineTo(11, 6),
  Tabler.x => Path()
    ..moveTo(18, 6)
    ..lineTo(6, 18)
    ..moveTo(6, 6)
    ..lineTo(18, 18),
  Tabler.messages => Path()
    ..moveTo(21, 14)
    ..lineTo(18, 11)
    ..lineTo(11, 11)
    ..arcToPoint(const Offset(10, 10), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(10, 4)
    ..arcToPoint(const Offset(11, 3), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(20, 3)
    ..arcToPoint(const Offset(21, 4), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 14)
    ..moveTo(14, 15)
    ..lineTo(14, 17)
    ..arcToPoint(const Offset(13, 18), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(6, 18)
    ..lineTo(3, 21)
    ..lineTo(3, 11)
    ..arcToPoint(const Offset(4, 10), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(6, 10),
  Tabler.checks => Path()
    ..moveTo(7, 12)
    ..lineTo(12, 17)
    ..lineTo(22, 7)
    ..moveTo(2, 12)
    ..lineTo(7, 17)
    ..moveTo(12, 12)
    ..lineTo(17, 7),
  Tabler.adjustments => Path()
    ..moveTo(14, 6)
    ..moveTo(12, 6)
    ..arcToPoint(const Offset(16, 6), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(12, 6), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(4, 6)
    ..lineTo(12, 6)
    ..moveTo(16, 6)
    ..lineTo(20, 6)
    ..moveTo(8, 12)
    ..moveTo(6, 12)
    ..arcToPoint(const Offset(10, 12), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(6, 12), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(4, 12)
    ..lineTo(6, 12)
    ..moveTo(10, 12)
    ..lineTo(20, 12)
    ..moveTo(17, 18)
    ..moveTo(15, 18)
    ..arcToPoint(const Offset(19, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(15, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(4, 18)
    ..lineTo(15, 18)
    ..moveTo(19, 18)
    ..lineTo(20, 18),
  Tabler.usersGroup => Path()
    ..moveTo(10, 13)
    ..arcToPoint(const Offset(14, 13), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(10, 13), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..moveTo(8, 21)
    ..lineTo(8, 20)
    ..arcToPoint(const Offset(10, 18), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(14, 18)
    ..arcToPoint(const Offset(16, 20), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(16, 21)
    ..moveTo(15, 5)
    ..arcToPoint(const Offset(19, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(15, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..moveTo(17, 10)
    ..lineTo(19, 10)
    ..arcToPoint(const Offset(21, 12), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 13)
    ..moveTo(5, 5)
    ..arcToPoint(const Offset(9, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(5, 5), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: false)
    ..moveTo(3, 13)
    ..lineTo(3, 12)
    ..arcToPoint(const Offset(5, 10), radius: const Radius.elliptical(2, 2), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(7, 10),
  Tabler.search => Path()
    ..moveTo(10, 10)
    ..moveTo(3, 10)
    ..arcToPoint(const Offset(17, 10), radius: const Radius.elliptical(7, 7), rotation: 0, largeArc: true, clockwise: false)
    ..arcToPoint(const Offset(3, 10), radius: const Radius.elliptical(7, 7), rotation: 0, largeArc: true, clockwise: false)
    ..moveTo(21, 21)
    ..lineTo(15, 15),
  Tabler.send => Path()
    ..moveTo(10, 14)
    ..lineTo(21, 3)
    ..moveTo(21, 3)
    ..lineTo(14.5, 21)
    ..arcToPoint(const Offset(13.5, 21), radius: const Radius.elliptical(0.55, 0.55), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(10, 14)
    ..lineTo(3, 10.5)
    ..arcToPoint(const Offset(3, 9.5), radius: const Radius.elliptical(0.55, 0.55), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 3),
  Tabler.speakerphone => Path()
    ..moveTo(18, 8)
    ..arcToPoint(const Offset(18, 14), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(10, 8)
    ..lineTo(10, 19)
    ..arcToPoint(const Offset(9, 20), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(8, 20)
    ..arcToPoint(const Offset(7, 19), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(7, 14)
    ..moveTo(12, 8)
    ..lineTo(12, 8)
    ..lineTo(16.524, 4.23)
    ..arcToPoint(const Offset(18, 4.922), radius: const Radius.elliptical(0.9, 0.9), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(18, 17.078)
    ..arcToPoint(const Offset(16.524, 17.77), radius: const Radius.elliptical(0.9, 0.9), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(12, 14)
    ..lineTo(4, 14)
    ..arcToPoint(const Offset(3, 13), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(3, 9)
    ..arcToPoint(const Offset(4, 8), radius: const Radius.elliptical(1, 1), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(12, 8),
  Tabler.messageDots => Path()
    ..moveTo(12, 11)
    ..lineTo(12, 11.01)
    ..moveTo(8, 11)
    ..lineTo(8, 11.01)
    ..moveTo(16, 11)
    ..lineTo(16, 11.01)
    ..moveTo(18, 4)
    ..arcToPoint(const Offset(21, 7), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(21, 15)
    ..arcToPoint(const Offset(18, 18), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(13, 18)
    ..lineTo(8, 21)
    ..lineTo(8, 18)
    ..lineTo(6, 18)
    ..arcToPoint(const Offset(3, 15), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..lineTo(3, 7)
    ..arcToPoint(const Offset(6, 4), radius: const Radius.elliptical(3, 3), rotation: 0, largeArc: false, clockwise: true)
    ..close(),
  Tabler.shieldCheck => Path()
    ..moveTo(11.46, 20.846)
    ..arcToPoint(const Offset(3.5, 6), radius: const Radius.elliptical(12, 12), rotation: 0, largeArc: false, clockwise: true)
    ..arcToPoint(const Offset(12, 3), radius: const Radius.elliptical(12, 12), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(20.5, 6), radius: const Radius.elliptical(12, 12), rotation: 0, largeArc: false, clockwise: false)
    ..arcToPoint(const Offset(20.41, 13.06), radius: const Radius.elliptical(12, 12), rotation: 0, largeArc: false, clockwise: true)
    ..moveTo(15, 19)
    ..lineTo(17, 21)
    ..lineTo(21, 17),
};
