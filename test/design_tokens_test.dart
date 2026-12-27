import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';

/// Gerbang fondasi redesign ui-konsisten: token permukaan/teks/makna,
/// radius, padding per kelas lebar, clamp skala font.
void main() {
  setUp(() => ThemeController.instance.resetUntukTest());
  tearDown(() => ThemeController.instance.resetUntukTest());

  test('surface Glass putih 7/10/14 + divider 10 (§3.2)', () {
    expect(K.surface1, const Color.fromRGBO(255, 255, 255, 0.07));
    expect(K.surface2, const Color.fromRGBO(255, 255, 255, 0.10));
    expect(K.surface3, const Color.fromRGBO(255, 255, 255, 0.14));
    expect(K.divider, const Color.fromRGBO(255, 255, 255, 0.10));
    expect(K.kacaTipis, K.surface1);
    expect(K.secondary, K.surface2);
    expect(K.input, K.surface2);
  });

  test('bar 82% / modal 86% #17171D, latar §3.2, scrim', () {
    expect(K.bar, const Color(0xFF17171D).withValues(alpha: 0.82));
    expect(K.modal, const Color(0xFF17171D).withValues(alpha: 0.86));
    expect(K.backgroundTop, const Color(0xFF1A1A21));
    expect(K.backgroundMiddle, const Color(0xFF141419));
    expect(K.backgroundBottom, const Color(0xFF0F0F13));
    expect(K.mediaScrim, const Color.fromRGBO(0, 0, 0, 0.60));
    expect(K.modalScrim, Colors.black.withValues(alpha: 0.50));
    expect(K.glowMaks, 0.08);
  });

  test('makna tetap (§2.2), warning oranye bukan rose', () {
    expect(K.success, const Color(0xFF22C55E));
    expect(K.warning, const Color(0xFFF97316));
    expect(K.danger, const Color(0xFFDC2626));
    expect(K.info, const Color(0xFF38BDF8));
    expect(K.premium, const Color(0xFFF5B301));
    expect(K.rose, K.danger);
  });

  test('radius & padding per kelas lebar (§4)', () {
    expect(K.radiusBaris, 18);
    expect(K.radiusKartu, 22);
    expect(K.radiusPoster, 16);
    expect(K.radiusPopup, 28);
    expect(K.radiusSheet, 30);
    expect(K.paddingLayar(320), 12);
    expect(K.paddingLayar(390), 16);
    expect(K.paddingLayar(500), 16);
    expect(K.paddingLayar(800), 24);
    expect(K.paddingLayar(1200), 32);
  });

  test('skala font di-clamp 0.85–1.15', () {
    expect(skalaFontAman(const TextScaler.linear(2)).scale(10), 11.5);
    expect(skalaFontAman(const TextScaler.linear(0.5)).scale(10), 8.5);
    expect(skalaFontAman(const TextScaler.linear(1)).scale(10), 10);
  });
}
