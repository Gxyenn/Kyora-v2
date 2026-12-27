import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';

/// Gerbang DESIGN.md §2–§4: token glass, permukaan solid, radius, padding
/// per kelas lebar, dan clamp skala font.
void main() {
  test('glass satu tint #D9DCE4 tiga kekuatan (§2)', () {
    expect(K.kacaTipis, const Color(0x14D9DCE4));
    expect(K.kacaSedang, const Color(0x1FD9DCE4));
    expect(K.kacaKuat, const Color(0x2ED9DCE4));
    expect(K.kartuTipis, K.kacaTipis);
    expect(K.secondary, K.kacaSedang);
    expect(K.input, K.kacaSedang);
  });

  test('popup/sheet/navbar solid #141319, latar gradien §2', () {
    expect(K.sheetSurface, const Color(0xFF141319));
    expect(K.glassSurface, K.sheetSurface);
    expect(K.glassNavSurface, K.sheetSurface);
    expect(K.latarAtas, const Color(0xFF1C1A24));
    expect(K.latarTengah, const Color(0xFF16151D));
    expect(K.latarBawah, const Color(0xFF111017));
    expect(K.latarPremium, const Color(0xFF202128));
  });

  test('semantik tetap (§2)', () {
    expect(K.success, const Color(0xFF22C55E));
    expect(K.gold, const Color(0xFFF5B301));
    expect(K.rose, const Color(0xFFF43F5E));
    expect(K.destructiveDeep, const Color(0xFFDC2626));
    expect(K.admin, const Color(0xFF1D9BF0));
    expect(K.info, const Color(0xFF38BDF8));
  });

  test('radius & padding per kelas lebar (§3)', () {
    expect(K.radiusBaris, 18);
    expect(K.radiusKartu, 22);
    expect(K.radiusPoster, 16);
    expect(K.radiusPopup, 28);
    expect(K.radiusSheet, 30);
    expect(K.paddingLayar(320), 12);
    expect(K.paddingLayar(390), 16);
    expect(K.paddingLayar(500), 18);
    expect(K.paddingLayar(800), 24);
  });

  test('skala font di-clamp 0.85–1.15 (§4)', () {
    expect(skalaFontAman(const TextScaler.linear(2)).scale(10), 11.5);
    expect(skalaFontAman(const TextScaler.linear(0.5)).scale(10), 8.5);
    expect(skalaFontAman(const TextScaler.linear(1)).scale(10), 10);
  });
}
