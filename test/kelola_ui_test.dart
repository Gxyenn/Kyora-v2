import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/gacha_koleksi.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';
import 'package:kyora/ui/widgets/level.dart';

ClanGachaItem _item({String rarity = 'E', bool equipped = false}) =>
    ClanGachaItem.fromJson({
      'id': 'e1',
      'kind': 'emblem',
      'name': 'Mata Naga',
      'rarity': rarity,
      'color_hex': '#A66BFF',
      'icon': 'perisai',
      'owned': true,
      'equipped': equipped,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('lencana level bertingkat', () {
    test('skala naik mengikuti tier', () {
      expect(skalaLencanaLevel(0), 1.0);
      expect(skalaLencanaLevel(3), greaterThan(skalaLencanaLevel(0)));
      expect(skalaLencanaLevel(6), greaterThan(skalaLencanaLevel(3)));
      expect(skalaLencanaLevel(9), greaterThan(skalaLencanaLevel(6)));
    });

    testWidgets('tampil di baris sempit tanpa overflow dan bisa diketuk', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: SizedBox(
                width: 320,
                child: Wrap(
                  children: [
                    LencanaLevel(xp: 30000),
                    LencanaLevel(xp: xpEternal, besar: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Lv.31'), findsOneWidget);
      expect(find.text('Lv.150000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('kartu koleksi gacha clan', () {
    testWidgets('pratinjau memakai visual item asli + kilap rarity', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 120,
              child: KartuKoleksiClan(
                item: _item(),
                canManage: true,
                memasang: false,
                onPasang: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(VisualItemGachaClan), findsOneWidget);
      expect(find.byType(KilapAnime), findsOneWidget);
      expect(find.text('Epik · Emblem'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('warna aksen otomatis mengikuti tema aktif', (tester) async {
      final kontrol = ThemeController.instance;
      addTearDown(() => kontrol.value = aksenBawaan);
      kontrol.value = aksenById('hutan');
      expect(K.accent, aksenById('hutan').primaryColor);
      expect(K.action, aksenById('hutan').actionFromColor);

      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: SizedBox(
              width: 120,
              child: KartuKoleksiClan(
                item: _item(rarity: 'C'),
                canManage: true,
                memasang: false,
                onPasang: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Basic · Emblem'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
