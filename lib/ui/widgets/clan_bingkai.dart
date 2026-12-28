import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Kerangka statis di belakang medali, satu per style (tiap 50 level):
/// bentuk bergilir bulat → perisai segi enam → segi delapan → permata →
/// bintang, sayap bertambah tiap 5 style, emas mulai style 10.
void bingkaiTierClan(
  Canvas canvas, {
  required int style,
  required Offset pusat,
  required double r,
  required Color warna,
}) {
  final emas = style >= 10;
  final terang = emas
      ? const Color(0xFFFFE7A3)
      : Color.lerp(warna, Colors.white, .65)!;
  final gelap = emas
      ? const Color(0xFFB4690E)
      : Color.lerp(warna, Colors.black, .25)!;
  final isi = Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [terang, gelap],
    ).createShader(Rect.fromCircle(center: pusat, radius: r * 1.4));

  Offset di(double sudut, double jarak) =>
      pusat + Offset(math.cos(sudut), math.sin(sudut)) * jarak;

  // Sayap bulu di kiri: 0–4 helai.
  final helai = style ~/ 5 + (style == 0 ? 0 : 1);
  for (var i = 0; i < helai; i++) {
    final a = math.pi - .7 + i * 1.3 / math.max(1, helai - 1);
    final ujung = di(a, r * (1.62 - i * .07));
    canvas.drawPath(
      Path()
        ..moveTo(di(a - .32, r * .8).dx, di(a - .32, r * .8).dy)
        ..quadraticBezierTo(
          di(a - .2, r * 1.35).dx,
          di(a - .2, r * 1.35).dy,
          ujung.dx,
          ujung.dy,
        )
        ..lineTo(di(a + .28, r * .8).dx, di(a + .28, r * .8).dy)
        ..close(),
      isi,
    );
  }

  final (sisi, lekuk) = const [
    (32, 1.0),
    (6, 1.0),
    (8, 1.0),
    (4, 1.0),
    (8, .82),
  ][style % 5];
  final titik = lekuk < 1 ? sisi * 2 : sisi;
  final luar = r * (sisi == 4 ? 1.42 : 1.22);
  final bentuk = Path()
    ..addPolygon([
      for (var i = 0; i < titik; i++)
        di(
          -math.pi / 2 + i * 2 * math.pi / titik,
          i.isOdd ? luar * lekuk : luar,
        ),
    ], true);
  canvas.drawPath(bentuk, isi);
  canvas.drawPath(
    bentuk,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .07
      ..color = Colors.white.withValues(alpha: .7),
  );

  // Paku permata: makin banyak di tiap putaran bentuk.
  for (var i = 0; i < style ~/ 5; i++) {
    canvas.drawCircle(
      di(math.pi / 2 + (i - (style ~/ 5 - 1) / 2) * .42, r * 1.16),
      r * .11,
      Paint()..color = terang,
    );
  }
}
