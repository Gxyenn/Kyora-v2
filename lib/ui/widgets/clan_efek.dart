import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Efek animasi plat clan per style level. Setiap style punya gerak sendiri,
/// lapisannya menumpuk: makin tinggi level makin ramai dan mewah.
///
/// [belakang] true digambar di belakang medali, false di depan pita.
/// Semua gerak dihitung dari [fase] 0..1 dengan kelipatan bulat supaya
/// putarannya mulus tanpa lompatan.
void efekTierClan(
  Canvas canvas,
  Size size, {
  required bool belakang,
  required int style,
  required Offset pusat,
  required double r,
  required double fase,
  required Color warna,
}) {
  const tau = math.pi * 2;
  final denyut = math.sin(fase * tau) * .5 + .5;
  final terang = Color.lerp(warna, Colors.white, .5)!;
  final mewah = (style / 14).clamp(0.0, 1.0);

  if (belakang) {
    // Semua style: pendar bernapas, makin lebar di level tinggi.
    final jari = r * (1.2 + .25 * mewah + .14 * denyut);
    canvas.drawCircle(
      pusat,
      jari,
      Paint()
        ..shader = RadialGradient(
          colors: [
            warna.withValues(alpha: .35 + .3 * denyut),
            warna.withValues(alpha: 0),
          ],
          stops: const [.55, 1],
        ).createShader(Rect.fromCircle(center: pusat, radius: jari)),
    );
    // Style 9+: sinar berputar di balik medali.
    if (style >= 9) {
      final jumlah = style >= 12 ? 12 : 8;
      final cat = Paint()..color = terang.withValues(alpha: .38);
      for (var i = 0; i < jumlah; i++) {
        final a = (i + fase) * tau / jumlah;
        final panjang = r * (i.isEven ? 1.55 : 1.34);
        canvas.drawPath(
          Path()
            ..moveTo(pusat.dx, pusat.dy)
            ..lineTo(
              pusat.dx + math.cos(a - .1) * panjang,
              pusat.dy + math.sin(a - .1) * panjang,
            )
            ..lineTo(
              pusat.dx + math.cos(a + .1) * panjang,
              pusat.dy + math.sin(a + .1) * panjang,
            )
            ..close(),
          cat,
        );
      }
    }
    return;
  }

  // Style 6+: cincin gelombang memancar.
  if (style >= 6) {
    for (var i = 0; i < (style >= 10 ? 2 : 1); i++) {
      final t = (fase + i * .5) % 1;
      canvas.drawCircle(
        pusat,
        r * (1 + .45 * t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(.8, r * .09 * (1 - t))
          ..color = terang.withValues(alpha: .7 * (1 - t)),
      );
    }
  }

  // Style 1+: satelit mengorbit medali; jumlahnya naik bertahap.
  if (style >= 1) {
    final jumlah = math.min(1 + style ~/ 3, 5);
    for (var i = 0; i < jumlah; i++) {
      final a = (fase + i / jumlah) * tau * (style.isEven ? -1 : 1);
      // Ekor komet untuk style 11+.
      final ekor = style >= 11 ? 4 : 1;
      for (var e = 0; e < ekor; e++) {
        final sudut = a + (style.isEven ? 1 : -1) * e * .16;
        canvas.drawCircle(
          pusat + Offset(math.cos(sudut), math.sin(sudut)) * r * 1.12,
          math.max(.7, r * .11 * (1 - e * .2)),
          Paint()..color = Colors.white.withValues(alpha: .95 - e * .22),
        );
      }
    }
  }

  // Style 3+: percikan naik dari pita.
  if (style >= 3) {
    final jumlah = math.min(2 + style ~/ 2, 9);
    final awal = pusat.dx + r;
    final lebar = size.width - awal - size.height * .15;
    for (var i = 0; i < jumlah; i++) {
      final t = (fase + i * .37) % 1;
      final x = awal + lebar * ((i + .5) / jumlah);
      final y = size.height * (.82 - .74 * t);
      final s = math.max(.6, size.height * .045) * math.sin(t * math.pi);
      canvas.drawCircle(
        Offset(x + math.sin(t * tau + i) * s, y),
        s,
        Paint()
          ..color = (i.isEven ? terang : Colors.white).withValues(alpha: .9),
      );
    }
  }
}
