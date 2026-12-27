import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_extras.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:kyora/ui/widgets/gift_card.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:kyora/ui/widgets/podium_papan.dart';
import 'package:kyora/ui/widgets/profile_backdrop.dart';
import 'package:kyora/ui/widgets/verified_badge.dart';

/// Gerbang DESIGN.md area sosial/chat/profil: bubble kaca datar, glow
/// chat ≤10%, ikon chat aksen (kirim nonaktif 55%), dock solid, scrim
/// profil ≥60%, popup lewat komponen bersama, tanpa emoji Unicode.
Widget _bungkus(Widget anak) => MaterialApp(
  home: KyoraDimensScope(
    dimens: KyoraDimens.hitung(390),
    child: Scaffold(body: anak),
  ),
);

void main() {
  test('bubble datar token kaca, tanpa gradien/border', () {
    final sendiri = dekorasiGelembung(dariAku: true);
    final lain = dekorasiGelembung(dariAku: false);
    expect(sendiri.gradient, isNull);
    expect(sendiri.color, K.chatBubbleSendiri);
    expect(lain.gradient, isNull);
    expect(lain.color, K.kacaTipis);
    expect(lain.border, isNull);
    expect(dekorasiGelembung(dariAku: false, sorot: true).color, K.tagIsi);
  });

  test('biru hanya badge admin/premium', () {
    expect(warnaCentangBiru, K.admin);
    expect(warnaCentang(admin: true), K.admin);
  });

  testWidgets('glow chat aksen maks 10% di sepertiga atas', (tester) async {
    await tester.pumpWidget(_bungkus(const GlowChat(child: SizedBox.expand())));
    final kotak = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox));
    final gradien = kotak
        .map((k) => (k.decoration as BoxDecoration).gradient)
        .whereType<RadialGradient>()
        .single;
    expect(gradien.colors.first.a, closeTo(K.glowChatMaks, 0.001));
    expect(K.glowChatMaks, lessThanOrEqualTo(0.10));
    expect(gradien.colors.last.a, 0);
  });

  testWidgets('ikon chat aksen; kirim nonaktif aksen 55%', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        Row(
          children: [
            TombolChat(KyoraIcons.sticker, 'Stiker', () {}),
            const TombolKirimChat(onTap: null),
          ],
        ),
      ),
    );
    final tombol = tester.widget<IconButton>(find.byType(IconButton));
    final fg = tombol.style!.foregroundColor!.resolve({});
    expect(fg, K.accent);
    final kirim = tester.widget<Icon>(
      find.descendant(
        of: find.byType(TombolKirimChat),
        matching: find.byType(Icon),
      ),
    );
    expect(kirim.color!.a, closeTo(0.55, 0.001));
    expect(kirim.color!.withValues(alpha: 1), K.accent.withValues(alpha: 1));
  });

  testWidgets('dock chat solid sheetSurface tanpa gradien', (tester) async {
    await tester.pumpWidget(_bungkus(const ChatDock(children: [Text('x')])));
    final dekorasi = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .first;
    expect(dekorasi.color, K.sheetSurface);
    expect(dekorasi.gradient, isNull);
    expect(dekorasi.border, isNull);
  });

  testWidgets('scrim profil mencapai ≥60% di zona teks bawah', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        const SizedBox(
          width: 320,
          height: 176,
          child: ProfileBackdrop(url: 'https://contoh.invalid/b.jpg'),
        ),
      ),
    );
    await tester.pump();
    final gradien = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((k) => (k.decoration as BoxDecoration).gradient)
        .whereType<LinearGradient>()
        .single;
    expect(gradien.colors.last.a, greaterThanOrEqualTo(0.60));
    expect(
      gradien.colors[gradien.colors.length - 2].a,
      greaterThanOrEqualTo(K.scrimProfilDetailMin),
    );
  });

  testWidgets('PollDialog & GiftDialog popup komponen bersama', (tester) async {
    await tester.pumpWidget(_bungkus(const PollDialog()));
    expect(find.byType(KyoraAlertDialog), findsOneWidget);
    expect(find.text('Buat polling'), findsOneWidget);
    await tester.pumpWidget(
      _bungkus(const GiftDialog(contextKind: 'chat_global', roomId: 'r1')),
    );
    expect(find.byType(KyoraAlertDialog), findsOneWidget);
    expect(find.text('Giveaway Premium'), findsOneWidget);
  });

  testWidgets('reaksi vektor tanpa teks emoji Unicode', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ReactionBar(
          hasil: const HasilPoll([1, 2, 0, 0, 0, 0], 0),
          onReact: (_) {},
        ),
      ),
    );
    expect(find.byType(Icon), findsNWidgets(6));
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      expect(
        t.data,
        isNot(matches(RegExp(r'[\u{1F000}-\u{1FAFF}]', unicode: true))),
      );
    }
  });

  testWidgets('banner podium tanpa border/hairline', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        const BannerTiga(
          label: 'Level',
          aksen: K.gold,
          baris: [
            BarisPapan(
              rank: 1,
              nama: 'A',
              avatar: '',
              nilai: 'Lv.1',
              keterangan: '1 XP',
            ),
          ],
        ),
      ),
    );
    final dekorasi = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .first;
    expect(dekorasi.border, isNull);
    expect(dekorasi.color, K.kacaTipis);
    expect(find.text('Top 3'), findsOneWidget);
  });
}
