import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/clan_ui.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';

/// DESIGN.md §2/§7 area clan+gacha+premium: permukaan kaca, popup gacha
/// solid + gradien raritas 12%→2%, inner tab pil kaca, glow clan ≤14%.
void main() {
  testWidgets('PopupGacha: base solid sheetSurface, X tutup, judul polos', (
    tester,
  ) async {
    var tutup = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PopupGacha(
            judul: 'Hasil Summon',
            aksen: K.gold,
            ikon: const Icon(KyoraIcons.star),
            onTutup: () => tutup++,
            child: const Text('isi'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Ada wadah solid #141319 (bukan tint transparan) radius popup 28.
    final wadah = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .toList();
    expect(
      wadah.any(
        (d) =>
            d.color == K.sheetSurface &&
            d.borderRadius == BorderRadius.circular(K.radiusPopup),
      ),
      isTrue,
    );
    // Gradien raritas 12% → 2% di atas base solid.
    final gradien = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>()
        .toList();
    expect(gradien, isNotEmpty);
    expect(gradien.first.colors.first.a, closeTo(.12, .001));
    expect(gradien.first.colors.last.a, closeTo(.02, .001));

    expect(find.text('Hasil Summon'), findsOneWidget);
    expect(find.text('HASIL SUMMON'), findsNothing);
    expect(find.text('Tutup'), findsNothing);
    await tester.tap(find.byIcon(KyoraIcons.close));
    expect(tutup, 1);
  });

  testWidgets('TabJenisGacha: track KacaTipis, terpilih KacaKuat', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TabJenisGacha(pilih: 0, onPilih: _abaikan)),
      ),
    );
    final dekorasi = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .toList();
    expect(dekorasi.any((d) => d.color == K.kacaTipis), isTrue);
    expect(dekorasi.any((d) => d.color == K.kacaKuat), isTrue);
    expect(dekorasi.any((d) => d.gradient != null), isFalse);
  });

  testWidgets('LatarClan: glow aksen tidak lebih dari 14%', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LatarClan(glow: .9, child: SizedBox.expand())),
    );
    final radial = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<RadialGradient>()
        .toList();
    expect(radial, isNotEmpty);
    expect(radial.first.colors.first.a, closeTo(K.glowClanMaks, .001));
  });

  test('warnaHexClan cadangan aksen aktif, bukan ungu hardcode', () {
    expect(warnaHexClan(''), K.accent);
    expect(warnaHexClan('#38BDF8'), const Color(0xFF38BDF8));
  });
}

void _abaikan(int _) {}
