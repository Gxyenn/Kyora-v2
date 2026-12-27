import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/widgets/series_terkait.dart';
import 'package:kyora/ui/widgets/warna_poster.dart';

Uint8List _piksel(List<Color> warna) => Uint8List.fromList([
  for (final w in warna) ...[
    (w.r * 255).round(),
    (w.g * 255).round(),
    (w.b * 255).round(),
    255,
  ],
]);

void main() {
  test('warna dominan mengabaikan hitam dan putih', () {
    final hasil = warnaDominan(
      _piksel([
        Colors.black,
        Colors.black,
        Colors.white,
        const Color(0xFFFF0000),
        const Color(0xFFFF0000),
        const Color(0xFF0000FF),
      ]),
    );
    expect(hasil, const Color(0xFFFF0000));
  });

  test('poster abu tetap netral', () {
    final hasil = warnaDominan(_piksel([Colors.black, Colors.white]))!;
    expect(HSLColor.fromColor(WarnaPoster.dari(hasil).aksen).saturation, 0);
    expect(warnaDominan(Uint8List(0)), isNull);
  });

  test('label relasi', () {
    expect(labelRelasi('Sequel'), 'Lanjutan');
    expect(labelRelasi('Prequel'), 'Sebelumnya');
    expect(labelRelasi('Side Story'), 'Side Story');
    expect(labelRelasi(''), '');
  });
}
