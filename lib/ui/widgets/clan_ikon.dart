import 'package:flutter/material.dart';

import '../theme.dart';

enum IkonMenu { chat, hall, gacha, peringkat }

/// Ikon menu clan khas Kyora: dua lapis warna aksen, tanpa kotak atau garis.
class IkonKyoraClan extends StatelessWidget {
  const IkonKyoraClan(this.ikon, {super.key});
  final IkonMenu ikon;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(38),
    painter: _Pelukis(ikon, K.accent),
  );
}

class _Pelukis extends CustomPainter {
  const _Pelukis(this.ikon, this.warna);
  final IkonMenu ikon;
  final Color warna;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final muda = Paint()..color = warna.withValues(alpha: .42);
    final penuh = Paint()..color = warna;
    final putih = Paint()..color = Colors.white;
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

    switch (ikon) {
      case IkonMenu.chat: // Dua gelembung bertumpuk.
        kotak(muda, 8, 2, 15, 12, 6);
        kotak(penuh, 1, 8, 17, 12, 6);
        bidang(penuh, const [Offset(4, 17), Offset(3, 23), Offset(10, 19)]);
        for (final x in [6.0, 9.5, 13.0]) {
          bulat(putih, x, 14, 1.2);
        }
      case IkonMenu.hall: // Papan klap film.
        bidang(muda, const [
          Offset(2, 5),
          Offset(20, 1),
          Offset(21, 6),
          Offset(3, 10),
        ]);
        kotak(penuh, 2, 9, 20, 13, 3);
        bidang(putih, const [Offset(10, 12), Offset(16, 15.5), Offset(10, 19)]);
      case IkonMenu.gacha: // Kapsul gacha.
        final bola = Rect.fromCircle(center: const Offset(12, 12), radius: 10);
        canvas.drawArc(bola, 3.1416, 3.1416, true, muda);
        canvas.drawArc(bola, 0, 3.1416, true, penuh);
        bulat(putih, 12, 12, 3);
        bulat(penuh, 12, 12, 1.4);
      case IkonMenu.peringkat: // Podium berbintang.
        kotak(muda, 1.5, 13, 6.5, 10, 2);
        kotak(muda, 16, 16, 6.5, 7, 2);
        kotak(penuh, 8.5, 10, 7, 13, 2);
        bidang(penuh, const [
          Offset(12, 0),
          Offset(13.4, 3),
          Offset(16.5, 3.4),
          Offset(14.2, 5.5),
          Offset(14.8, 8.6),
          Offset(12, 7),
          Offset(9.2, 8.6),
          Offset(9.8, 5.5),
          Offset(7.5, 3.4),
          Offset(10.6, 3),
        ]);
    }
  }

  @override
  bool shouldRepaint(_Pelukis o) => o.ikon != ikon || o.warna != warna;
}
