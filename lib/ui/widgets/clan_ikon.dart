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
    void bulat(Paint p, double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, p);
    void bidang(Paint p, List<Offset> titik) =>
        canvas.drawPath(Path()..addPolygon(titik, true), p);
    void garis(Paint p, double tebal, List<Offset> titik) => canvas.drawPath(
      Path()..addPolygon(titik, false),
      Paint()
        ..color = p.color
        ..blendMode = p.blendMode
        ..style = PaintingStyle.stroke
        ..strokeWidth = tebal
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    switch (ikon) {
      case IkonMenu.gacha:
        bidang(muda, [const Offset(3, 13), const Offset(7.5, 9), const Offset(9, 21)]);
        bidang(muda, [const Offset(21, 13), const Offset(16.5, 9), const Offset(15, 21)]);
        bidang(penuh, [const Offset(12, 2), const Offset(17, 9), const Offset(12, 22), const Offset(7, 9)]);
        garis(lubang, 1.2, [const Offset(7, 9), const Offset(12, 11), const Offset(17, 9)]);
        garis(lubang, 1.2, [const Offset(12, 11), const Offset(12, 22)]);
        bidang(penuh, [const Offset(4, 2), const Offset(5, 4.5), const Offset(7.5, 5.5), const Offset(5, 6.5), const Offset(4, 9), const Offset(3, 6.5), const Offset(0.5, 5.5), const Offset(3, 4.5)]);
        bulat(penuh, 20, 4, 1.3);
      case IkonMenu.persetujuan:
        bidang(muda, [const Offset(4, 3), const Offset(18, 3), const Offset(18, 18), const Offset(4, 18)]);
        bulat(penuh, 4, 4.5, 2);
        bulat(penuh, 18, 4.5, 2);
        garis(penuh, 3, [const Offset(4, 3), const Offset(18, 3)]);
        garis(lubang, 1.4, [const Offset(7, 8.5), const Offset(15, 8.5)]);
        garis(lubang, 1.4, [const Offset(7, 12), const Offset(12, 12)]);
        bidang(penuh, [const Offset(14, 17), const Offset(13, 23), const Offset(16, 21.2), const Offset(19, 23), const Offset(18, 17)]);
        bulat(lubang, 16, 16, 6);
        bulat(penuh, 16, 16, 5);
        garis(lubang, 1.6, [const Offset(13.8, 16), const Offset(15.4, 17.6), const Offset(18.4, 14.4)]);
      case IkonMenu.undang:
        garis(penuh, 2, [const Offset(5, 3), const Offset(5, 22)]);
        bidang(penuh, [const Offset(5, 0.5), const Offset(7, 3), const Offset(5, 5), const Offset(3, 3)]);
        bidang(muda, [const Offset(6.5, 5), const Offset(22, 5), const Offset(18, 11), const Offset(22, 17), const Offset(6.5, 17)]);
        garis(penuh, 2.4, [const Offset(12, 8), const Offset(12, 14)]);
        garis(penuh, 2.4, [const Offset(9, 11), const Offset(15, 11)]);
      case IkonMenu.role:
        bidang(penuh, [const Offset(4, 11), const Offset(3, 3), const Offset(8.5, 7), const Offset(12, 1.5), const Offset(15.5, 7), const Offset(21, 3), const Offset(20, 11)]);
        bulat(lubang, 12, 8.2, 1.4);
        garis(penuh, 2.4, [const Offset(4, 14), const Offset(12, 17.5), const Offset(20, 14)]);
        garis(muda, 2.4, [const Offset(4, 18.5), const Offset(12, 22), const Offset(20, 18.5)]);
      case IkonMenu.badge:
        bidang(muda, [const Offset(0.5, 4), const Offset(8, 6), const Offset(8, 16), const Offset(4.5, 13.5), const Offset(5.5, 11.5), const Offset(2.5, 10), const Offset(3.5, 8)]);
        bidang(muda, [const Offset(23.5, 4), const Offset(16, 6), const Offset(16, 16), const Offset(19.5, 13.5), const Offset(18.5, 11.5), const Offset(21.5, 10), const Offset(20.5, 8)]);
        bidang(penuh, [const Offset(6, 4), const Offset(12, 2), const Offset(18, 4), const Offset(18, 14), const Offset(12, 22), const Offset(6, 14)]);
        bidang(lubang, [const Offset(12, 6.5), const Offset(15, 11), const Offset(12, 16), const Offset(9, 11)]);
        bidang(penuh, [const Offset(12, 9), const Offset(13.3, 11), const Offset(12, 13.2), const Offset(10.7, 11)]);
      case IkonMenu.aktivitas:
        bidang(muda, [const Offset(13, 0), const Offset(16, 5), const Offset(16.5, 9), const Offset(20, 5.5), const Offset(19.5, 11), const Offset(21.5, 15), const Offset(18, 21), const Offset(12, 23.5), const Offset(6, 21), const Offset(2.5, 15), const Offset(4, 9), const Offset(5, 5), const Offset(8, 10), const Offset(9, 6)]);
        garis(penuh, 2.2, [const Offset(1, 15), const Offset(7, 15), const Offset(9.5, 10), const Offset(13.5, 20), const Offset(16, 15), const Offset(23, 15)]);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pelukis o) => o.ikon != ikon;
}
