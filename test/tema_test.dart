import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';

void main() {
  group('token tema (Color.kt/StyleStore.kt/Theme.kt)', () {
    test('warna struktur glass gelap', () {
      expect(K.latarAtas, const Color(0xFF1B1640));
      expect(K.latarAtasTengah, const Color(0xFF17133A));
      expect(K.latarTengah, const Color(0xFF13102D));
      expect(K.latarBawah, const Color(0xFF0F0D1F));
      expect(K.sheetSurface, const Color(0xE614122A));
      expect(K.kartuTipis, const Color(0x16FFFFFF));
      expect(K.secondary, const Color(0x1FFFFFFF));
      expect(K.borderFill, const Color(0x26FFFFFF));
      expect(K.garisForm, const Color(0x40FFFFFF));
      expect(K.hairline, const Color(0x14FFFFFF));
      expect(K.hairlineSoft, const Color(0x0AFFFFFF));
      expect(K.borderKhusus, const Color(0x33FFFFFF));
      expect(K.text, const Color(0xFFF7F4FF));
      expect(K.secondaryText, const Color(0xFFDDD6F5));
      expect(K.muted, const Color(0xFFA9A0C7));
      expect(K.accentForeground, const Color(0xFF1A1030));
      expect(K.destructive, const Color(0xFFEF4444));
      expect(K.rose, const Color(0xFFF43F5E));
      expect(K.gold, const Color(0xFFF5B301));
      expect(K.success, const Color(0xFF22C55E));
      expect(K.admin, const Color(0xFF1D9BF0));
      expect(K.member, const Color(0xFFA9A0C7));
      expect(K.input, const Color(0x1AFFFFFF));
      expect(K.kolomPopup, const Color(0x17FFFFFF));
      expect(K.glassGradient.colors.length, 2);
      expect(K.radiusKartu, 24);
      expect(K.radiusPil, 50);
      expect(K.genreGradient('Action').length, 2);
    });

    test('aksen bawaan + turunan', () {
      expect(aksenBawaan.primary, 0xFF8A6CFF);
      expect(aksenBawaan.chatFrom, 0x997C5CFF);
      expect(aksenBawaan.chatTo, 0x409E86FF);
      expect(katalogAksen.length, 8);
      expect(K.accent, const Color(0xFF8A6CFF));
      expect(K.action, const Color(0xFF7C5CFF));
      expect(K.chatFrom, const Color(0x997C5CFF));
      expect(K.chatTo, const Color(0x409E86FF));
      expect(K.pilihanBrush, K.action.withValues(alpha: 0.28));
      expect(K.tagIsi, K.action.withValues(alpha: 0.30));
      expect(K.primaryBrush.colors.last, K.action);
      expect(K.ikonBrush.colors, [K.accent, K.action]);
      expect(K.paletGradien.length, 3);
      expect(K.gradienDari('kyora'), K.gradienDari('kyora'));
    });

    test('colorScheme + tipografi persis Theme.kt', () {
      final tema = K.theme;
      expect(tema.colorScheme.error, K.destructive);
      expect(tema.colorScheme.primaryContainer, K.accent);
      expect(tema.colorScheme.onTertiary, K.accentForeground);
      expect(tema.colorScheme.surface, K.kacaDialog);
      expect(tema.colorScheme.surfaceContainerHighest, K.latarAtas);
      expect(tema.colorScheme.outline, K.hairline);
      expect(tema.colorScheme.outlineVariant, K.hairlineSoft);
      expect(tema.colorScheme.scrim, K.background);
      expect(tema.textTheme.displaySmall?.fontSize, 27);
      expect(tema.textTheme.headlineLarge?.fontSize, 32);
      expect(tema.textTheme.headlineMedium?.fontSize, 23);
      expect(tema.textTheme.titleMedium?.fontSize, 15.5);
      expect(tema.textTheme.bodyMedium?.color, K.text);
      expect(tema.textTheme.labelSmall?.fontSize, 10.5);
      expect(tema.dialogTheme.backgroundColor, Colors.transparent);
      expect(tema.bottomSheetTheme.backgroundColor, K.glassSheet);
      expect(tema.bottomSheetTheme.dragHandleSize, const Size(44, 4));
    });

    test('dimens per kelas persis UkuranUi.kt', () {
      final kompak = KyoraDimens.hitung(320);
      expect(kompak.kelas, KelasLayar.kompak);
      expect(kompak.lebarLayar, 320);
      expect(kompak.paddingLayar, 12);
      expect(kompak.navBarTinggi, 60);
      expect(kompak.chatAvatar, 40);
      final standar = KyoraDimens.hitung(390);
      expect(standar.paddingLayar, 16);
      expect(standar.chatGelembungPadH, 12);
      expect(standar.kolomGridAnime, 3);
      final lebar = KyoraDimens.hitung(500);
      expect(lebar.lebarMaksChat, 560);
      expect(lebar.chatGelembungMaks, 340);
      final tablet = KyoraDimens.hitung(900);
      expect(tablet.lebarMaksKonten, 760);
      expect(tablet.kolomGridAnime, 5);
      expect(KyoraDimens.hitung(700).kolomGridAnime, 4);
    });
  });

  group('komponen bersama', () {
    testWidgets('dialog Kyora: judul, isi, tombol bahaya', (tester) async {
      bool? hasil;
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  hasil = await showKyoraDialog<bool>(
                    context,
                    judul: 'Hapus pesan?',
                    isi: 'Tidak bisa dibatalkan.',
                    labelKonfirmasi: 'Hapus',
                    bahaya: true,
                  );
                },
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus pesan?'), findsOneWidget);
      expect(find.text('Tidak bisa dibatalkan.'), findsOneWidget);
      expect(find.byType(KyoraDragHandle), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(hasil, isTrue);
    });

    testWidgets('sheet Kyora + header + skeleton + press-scale', (
      tester,
    ) async {
      var diketuk = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ListView(
                children: [
                  TextButton(
                    onPressed: () => showKyoraSheet<void>(
                      context,
                      builder: (ctx) => KyoraSheetHeader(
                        judul: 'Judul sheet',
                        subjudul: 'Sub',
                        onClose: () => Navigator.pop(ctx),
                      ),
                    ),
                    child: const Text('sheet'),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KyoraClickable(
                      onTap: () => diketuk++,
                      child: const SizedBox(
                        width: 80,
                        height: 40,
                        child: ColoredBox(color: K.secondary),
                      ),
                    ),
                  ),
                  const KyoraListSkeleton(count: 1, tepi: 0),
                  const KyoraGridSkeleton(count: 3),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(KyoraClickable));
      await tester.pump();
      expect(diketuk, 1);
      await tester.tap(find.text('sheet'));
      // Skeleton shimmer berulang terus: pumpAndSettle tidak akan selesai.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Judul sheet'), findsOneWidget);
      expect(find.byType(KyoraDragHandle), findsOneWidget);
    });

    testWidgets('panel kaca tanpa border default, border hanya khusus', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: Column(
              children: [
                const KyoraGlassPanel(
                  key: ValueKey('kaca'),
                  child: SizedBox(width: 100, height: 40),
                ),
                const KyoraGlassPanel(
                  key: ValueKey('khusus'),
                  bordered: true,
                  child: SizedBox(width: 100, height: 40),
                ),
                KyoraGlassIconButton(
                  icon: KyoraIcons.favorite,
                  label: 'Suka',
                  onTap: () {},
                ),
                const KyoraGlassPill(label: 'Action', selected: true),
              ],
            ),
          ),
        ),
      );
      BoxDecoration dekorasi(Key key) {
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(DecoratedBox),
          ),
        );
        return box.decoration as BoxDecoration;
      }

      expect(dekorasi(const ValueKey('kaca')).border, isNull);
      expect(dekorasi(const ValueKey('kaca')).gradient, K.glassGradient);
      expect(dekorasi(const ValueKey('khusus')).border, isNotNull);
      expect(find.text('Action'), findsOneWidget);
      expect(find.bySemanticsLabel('Suka'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
