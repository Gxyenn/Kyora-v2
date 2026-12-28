import 'package:flutter/material.dart';

enum IkonMenu { gacha, persetujuan, undang, role, badge, aktivitas }

/// Ikon menu clan khas Kyora: dua lapis putih, sengaja tidak mengikuti
/// warna tema, tanpa kotak atau garis.
class IkonKyoraClan extends StatelessWidget {
  const IkonKyoraClan(this.ikon, {super.key});
  final IkonMenu ikon;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size.square(38), painter: _Pelukis(ikon));
}

class _Pelukis extends CustomPainter {
  const _Pelukis(this.ikon);
  final IkonMenu ikon;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    // Lapisan sendiri supaya detail bisa dilubangi (tembus pandang).
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    final muda = Paint()..color = Colors.white.withValues(alpha: .45);
    final penuh = Paint()..color = Colors.white;
    final lubang = Paint()..blendMode = BlendMode.clear;
    void kotak(Paint p, double x, double y, double w, double h, double r) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          p,
        );
    void bulat(Paint p, double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, p);
    void bidang(Paint p, List<Offset> titik) =>
        canvas.drawPath(Path()..addPolygon(titik, true), p);
    void centang(double x, double y) => canvas.drawPath(
      Path()
        ..moveTo(x - 3, y)
        ..lineTo(x - .8, y + 2.2)
        ..lineTo(x + 3.2, y - 2.2),
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    switch (ikon) {
      case IkonMenu.gacha: // Kapsul gacha.
        final bola = Rect.fromCircle(center: const Offset(12, 12), radius: 10);
        canvas.drawArc(bola, 3.1416, 3.1416, true, muda);
        canvas.drawArc(bola, 0, 3.1416, true, penuh);
        bulat(lubang, 12, 12, 3);
        bulat(penuh, 12, 12, 1.4);
      case IkonMenu.persetujuan: // Orang dengan tanda centang.
        bulat(muda, 9, 7, 4.5);
        kotak(muda, 1, 13, 16, 9, 4.5);
        bulat(penuh, 17, 16, 6.5);
        centang(17, 16);
      case IkonMenu.undang: // Orang dengan tanda tambah.
        bulat(penuh, 9, 7, 4.5);
        kotak(penuh, 1, 13, 16, 9, 4.5);
        kotak(muda, 17.5, 4, 3, 11, 1.5);
        kotak(muda, 13.5, 8, 11, 3, 1.5);
      case IkonMenu.role: // Mahkota.
        bidang(penuh, const [
          Offset(2, 6),
          Offset(7.5, 11),
          Offset(12, 3),
          Offset(16.5, 11),
          Offset(22, 6),
          Offset(20, 17),
          Offset(4, 17),
        ]);
        kotak(muda, 4, 19, 16, 3, 1.5);
      case IkonMenu.badge: // Perisai.
        final perisai = Path()
          ..moveTo(12, 1.5)
          ..lineTo(21, 5)
          ..lineTo(21, 11)
          ..quadraticBezierTo(21, 19, 12, 23)
          ..quadraticBezierTo(3, 19, 3, 11)
          ..lineTo(3, 5)
          ..close();
        canvas.drawPath(perisai, muda);
        bulat(penuh, 12, 11, 5);
      case IkonMenu.aktivitas: // Grafik batang.
        kotak(muda, 2, 12, 5, 10, 2);
        kotak(penuh, 9.5, 3, 5, 19, 2);
        kotak(muda, 17, 8, 5, 14, 2);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pelukis o) => o.ikon != ikon;
}
