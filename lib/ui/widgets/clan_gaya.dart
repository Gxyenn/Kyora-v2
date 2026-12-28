import 'package:flutter/material.dart';

import '../theme.dart';

/// Satu sumber gaya untuk seluruh halaman Clan.
///
/// Kartu biasa tanpa garis tepi. Garis berkilau ungu hanya dipakai pada
/// elemen penting: pilihan aktif dan kartu utama.
abstract final class GayaClan {
  static const double radiusKartu = 20;
  static const double radiusKontrol = 14;
  static const Color kilau = Color(0xFFA78BFA);

  static BoxDecoration kartu() => BoxDecoration(
    color: K.kartuTipis,
    borderRadius: BorderRadius.circular(radiusKartu),
  );

  static BoxDecoration kartuUtama({double radius = radiusKartu}) =>
      BoxDecoration(
        color: Color.alphaBlend(kilau.withValues(alpha: .08), K.latarTengah),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: kilau.withValues(alpha: .55)),
        boxShadow: [
          BoxShadow(
            color: kilau.withValues(alpha: .22),
            blurRadius: 18,
            spreadRadius: -4,
          ),
        ],
      );
}
