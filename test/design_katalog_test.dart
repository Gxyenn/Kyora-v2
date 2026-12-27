import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Gerbang DESIGN.md area katalog: glass token, tanpa violet hardcode,
/// popup/sheet lewat komponen bersama, dock + mode switch terjangkau.
void main() {
  const area = [
    'lib/ui/screens/home_screen.dart',
    'lib/ui/screens/explore_screen.dart',
    'lib/ui/screens/schedule_screen.dart',
    'lib/ui/screens/search_screen.dart',
    'lib/ui/screens/detail_screen.dart',
    'lib/ui/screens/watch_screen.dart',
    'lib/ui/screens/reader_screen.dart',
    'lib/ui/screens/downloads_screen.dart',
    'lib/ui/screens/browse_screen.dart',
    'lib/ui/screens/login_screen.dart',
    'lib/ui/screens/onboarding_screen.dart',
    'lib/ui/screens/maintenance_screen.dart',
    'lib/ui/screens/update_screen.dart',
    'lib/ui/widgets/mini_player.dart',
    'lib/ui/widgets/gacha_banner.dart',
  ];

  String baca(String path) => File(path).readAsStringSync();

  test('tanpa violet hardcode & sheet/dialog mentah di area katalog', () {
    for (final path in area) {
      final isi = baca(path);
      expect(isi, isNot(contains('0xFF7052E8')), reason: path);
      expect(isi, isNot(contains('0xFF7444D6')), reason: path);
      expect(isi, isNot(contains('showModalBottomSheet')), reason: path);
      expect(isi, isNot(contains('BackdropFilter')), reason: path);
    }
  });

  test('mode switch terjangkau Home/Search/Schedule/Detail/Downloads', () {
    for (final path in [
      'lib/ui/screens/home_screen.dart',
      'lib/ui/screens/search_screen.dart',
      'lib/ui/screens/schedule_screen.dart',
      'lib/ui/screens/detail_screen.dart',
      'lib/ui/screens/downloads_screen.dart',
    ]) {
      expect(baca(path), contains('pilihMode'), reason: path);
    }
  });

  test('dock solid sheetSurface di Detail & Downloads', () {
    expect(baca('lib/ui/screens/detail_screen.dart'), contains('_dockAksi'));
    expect(
      baca('lib/ui/screens/downloads_screen.dart'),
      contains('_dockUnduhan'),
    );
    expect(
      baca('lib/ui/screens/reader_screen.dart'),
      contains('color: K.sheetSurface'),
    );
  });

  test('glass token dipakai, bukan alias permukaan lama', () {
    for (final path in area) {
      final isi = baca(path);
      expect(isi, isNot(contains('K.surface')), reason: path);
      expect(isi, isNot(contains('K.elevated')), reason: path);
      expect(isi, isNot(contains('K.hairline')), reason: path);
    }
  });
}
