import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';

void main() {
  group('token tema (Color.kt/StyleStore.kt/Theme.kt)', () {
    test('warna struktur persis Kotlin', () {
      // Latar, popup, dan navbar palet statis sebelumnya.
      expect(K.latarAtas, const Color(0xFF000000));
      expect(K.latarAtasTengah, const Color(0xFF000000));
      expect(K.latarTengah, const Color(0xFF000000));
      expect(K.latarBawah, const Color(0xFF000000));
      expect(K.sheetSurface, const Color(0xFF000000));
      expect(K.kacaDialog, K.sheetSurface);
      expect(K.navSurface, const Color(0xFF0E0E12));
      expect(K.glassNavSurface, K.navSurface);
      expect(K.kartuTipis, const Color(0x14FFFFFF));
      expect(K.secondary, const Color(0x1FFFFFFF));
      expect(K.borderFill, const Color(0x24FFFFFF));
      expect(K.garisForm, const Color(0x40FFFFFF));
      expect(K.hairline, const Color(0x1FFFFFFF));
      expect(K.hairlineSoft, const Color(0x0FFFFFFF));
      expect(K.text, const Color(0xFFF5F4F8));
      expect(K.secondaryText, const Color(0xFFD8D4E4));
      expect(K.muted, const Color(0xFFAAB4C8));
      expect(K.accentForeground, const Color(0xFF1A1030));
      expect(K.destructive, const Color(0xFFEF4444));
      expect(K.rose, const Color(0xFFF43F5E));
      expect(K.gold, const Color(0xFFF5B301));
      expect(K.success, const Color(0xFF22C55E));
      expect(K.admin, const Color(0xFF1D9BF0));
      expect(K.member, const Color(0xFF9C97AC));
      expect(K.input, const Color(0x1AFFFFFF));
      expect(K.kolomPopup, const Color(0x17FFFFFF));
    });

    test('aksen bawaan + turunan persis Kotlin', () {
      expect(aksenBawaan.primary, 0xFF7052E8);
      expect(aksenBawaan.chatFrom, 0x997052E8);
      expect(aksenBawaan.chatTo, 0x40FFFFFF);
      expect(katalogAksen.length, 8);
      expect(K.accent, const Color(0xFF7052E8));
      expect(K.action, const Color(0xFF7052E8));
      expect(K.chatFrom, const Color(0x997052E8));
      expect(K.chatTo, const Color(0x40FFFFFF));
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
      expect(tema.colorScheme.surfaceContainerHighest, K.sheetSurface);
      expect(tema.colorScheme.outline, K.hairline);
      expect(tema.colorScheme.outlineVariant, K.hairlineSoft);
      expect(tema.colorScheme.scrim, K.background);
      expect(tema.textTheme.displaySmall?.fontSize, 27);
      expect(tema.textTheme.headlineLarge?.fontSize, 32);
      expect(tema.textTheme.headlineMedium?.fontSize, 23);
      expect(tema.textTheme.titleMedium?.fontSize, 15.5);
      expect(tema.textTheme.bodyMedium?.color, K.text);
      expect(tema.textTheme.labelSmall?.fontSize, 10.5);
      expect(tema.dialogTheme.backgroundColor, K.sheetSurface);
      expect(tema.bottomSheetTheme.backgroundColor, K.sheetSurface);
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
                      child: SizedBox(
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
  });
}
