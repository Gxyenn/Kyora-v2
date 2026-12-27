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

  test('dock aksi §9.1 di Detail, permukaan bar di Downloads/Reader', () {
    expect(baca('lib/ui/screens/detail_screen.dart'), contains('_dockAksi'));
    expect(baca('lib/ui/screens/detail_screen.dart'), contains('KyoraDokAksi'));
    expect(
      baca('lib/ui/screens/downloads_screen.dart'),
      contains('_dockUnduhan'),
    );
    expect(
      baca('lib/ui/screens/reader_screen.dart'),
      contains('color: K.bar'),
    );
  });

  test('token permukaan skill dipakai, bukan alias lama', () {
    for (final path in area) {
      final isi = baca(path);
      // Alias lama persis; K.surface1/2/3 adalah token skill yang sah.
      expect(isi, isNot(matches(RegExp(r'K\.surface(?![123])'))), reason: path);
      expect(isi, isNot(contains('K.elevated')), reason: path);
      expect(isi, isNot(contains('K.hairline')), reason: path);
    }
    // Layar katalog yang sudah dimigrasi redesign: tanpa alias kaca lama.
    for (final path in [
      'lib/ui/screens/home_screen.dart',
      'lib/ui/screens/explore_screen.dart',
      'lib/ui/screens/schedule_screen.dart',
      'lib/ui/screens/search_screen.dart',
      'lib/ui/screens/detail_screen.dart',
      'lib/ui/screens/browse_screen.dart',
      'lib/ui/screens/splash_screen.dart',
      'lib/ui/widgets/common.dart',
      'lib/ui/widgets/mode_sheet.dart',
    ]) {
      final isi = baca(path);
      expect(isi, isNot(contains('K.kaca')), reason: path);
      expect(isi, isNot(contains('K.kartuTipis')), reason: path);
      expect(isi, isNot(contains('K.muted')), reason: path);
      expect(isi, isNot(matches(RegExp(r'K\.text(?![A-Z])'))), reason: path);
    }
  });
}
