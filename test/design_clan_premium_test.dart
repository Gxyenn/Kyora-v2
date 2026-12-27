import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/clan_ui.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';

/// DESIGN.md area clan+gacha+premium: popup gacha permukaan modal +
/// strip raritas, inner tab KyoraTabDalam, glow clan ≤8%.
void main() {
  testWidgets('PopupGacha: permukaan modal, strip raritas, X tutup', (
    tester,
  ) async {
    var tutup = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PopupGacha(
            judul: 'Hasil Summon',
            aksen: K.premium,
            ikon: const Icon(KyoraIcons.star),
            onTutup: () => tutup++,
            child: const Text('isi'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Permukaan modal fondasi radius popup.
    final permukaan = tester.widget<KyoraSurface>(find.byType(KyoraSurface));
    expect(permukaan.level, KyoraSurfaceLevel.modal);
    expect(permukaan.borderRadius, BorderRadius.circular(K.radiusPopup));
    // Strip raritas/aksen solid di kepala popup.
    final strip = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.color == K.premium);
    expect(strip, isNotEmpty);

    expect(find.text('Hasil Summon'), findsOneWidget);
    expect(find.text('HASIL SUMMON'), findsNothing);
    expect(find.text('Tutup'), findsNothing);
    await tester.tap(find.byIcon(KyoraIcons.close));
    expect(tutup, 1);
  });

  testWidgets('TabJenisGacha: KyoraTabDalam Border/Warna Nama', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TabJenisGacha(pilih: 0, onPilih: _abaikan)),
      ),
    );
    expect(find.byType(KyoraTabDalam), findsOneWidget);
    expect(find.text('Border'), findsOneWidget);
    expect(find.text('Warna Nama'), findsOneWidget);
  });

  testWidgets('LatarClan: glow aksen tidak lebih dari 8%', (tester) async {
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
    expect(radial.first.colors.first.a, closeTo(K.glowMaks, .001));
    expect(K.glowMaks, lessThanOrEqualTo(.08));
  });

  test('warnaHexClan cadangan aksen aktif, bukan ungu hardcode', () {
    expect(warnaHexClan(''), K.accent);
    expect(warnaHexClan('#38BDF8'), const Color(0xFF38BDF8));
  });
}

void _abaikan(int _) {}
