import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';

void main() {
  group('token tema gaya foto', () {
    test('warna struktur ungu-navy solid', () {
      expect(K.latarAtas, const Color(0xFF20153F));
      expect(K.latarAtasTengah, const Color(0xFF1B1236));
      expect(K.latarTengah, const Color(0xFF150E2C));
      expect(K.latarBawah, const Color(0xFF0E0822));
      expect(K.sheetSurface, const Color(0xFF211847));
      expect(K.kartuTipis, const Color(0xFF251C4E));
      expect(K.secondary, const Color(0xFF32265F));
      expect(K.borderFill, const Color(0xFF3D2F73));
      expect(K.garisForm, const Color(0x59B9A8FF));
      expect(K.hairline, const Color(0x14B9A8FF));
      expect(K.hairlineSoft, const Color(0x0DB9A8FF));
      expect(K.text, const Color(0xFFF7F3FF));
      expect(K.secondaryText, const Color(0xFFE3DDF5));
      expect(K.muted, const Color(0xFFA79BC9));
      expect(K.accentForeground, const Color(0xFF1B0F38));
      expect(K.destructive, const Color(0xFFEF4444));
      expect(K.rose, const Color(0xFFF43F5E));
      expect(K.gold, const Color(0xFFFFB020));
      expect(K.oranye, const Color(0xFFFF8A3D));
      expect(K.success, const Color(0xFF22C55E));
      expect(K.admin, const Color(0xFF1D9BF0));
      expect(K.member, const Color(0xFFA79BC9));
      expect(K.input, const Color(0xFF2A2054));
      expect(K.kolomPopup, const Color(0xFF2E2360));
      // Radius besar satu bahasa pill.
      expect(K.radiusKartu, 28);
      expect(K.radiusKartuBesar, 32);
      expect(K.radiusPil, 50);
    });

    test('aksen bawaan ungu elektrik + turunan', () {
      expect(aksenBawaan.primary, 0xFF9D6BFF);
      expect(aksenBawaan.chatFrom, 0x997C3AED);
      expect(aksenBawaan.chatTo, 0x409D6BFF);
      expect(katalogAksen.length, 8);
      expect(K.accent, const Color(0xFF9D6BFF));
      expect(K.action, const Color(0xFF7C3AED));
      expect(K.chatFrom, const Color(0x997C3AED));
      expect(K.chatTo, const Color(0x409D6BFF));
      expect(K.pilihanBrush, K.action.withValues(alpha: 0.36));
      expect(K.tagIsi, K.action.withValues(alpha: 0.36));
      expect(K.primaryBrush.colors.last, K.action);
      expect(K.ikonBrush.colors, [K.accent, K.action]);
      expect(K.paletGradien.length, 3);
      expect(K.gradienDari('kyora'), K.gradienDari('kyora'));
    });

    test('colorScheme + tipografi besar gaya foto', () {
      final tema = K.theme;
      expect(tema.colorScheme.error, K.destructive);
      expect(tema.colorScheme.primaryContainer, K.accent);
      expect(tema.colorScheme.onTertiary, K.accentForeground);
      expect(tema.colorScheme.surface, K.kacaDialog);
      expect(tema.colorScheme.surfaceContainerHighest, K.borderFill);
      expect(tema.colorScheme.outline, K.hairline);
      expect(tema.colorScheme.outlineVariant, K.hairlineSoft);
      expect(tema.colorScheme.scrim, K.background);
      expect(tema.textTheme.displaySmall?.fontSize, 34);
      expect(tema.textTheme.headlineLarge?.fontSize, 32);
      expect(tema.textTheme.headlineMedium?.fontSize, 28);
      expect(tema.textTheme.titleMedium?.fontSize, 17);
      expect(tema.textTheme.bodyMedium?.color, K.text);
      expect(tema.textTheme.labelSmall?.fontSize, 11);
      expect(tema.dialogTheme.backgroundColor, K.sheetSurface);
      expect(tema.bottomSheetTheme.backgroundColor, K.sheetSurface);
      expect(tema.bottomSheetTheme.dragHandleSize, const Size(48, 5));
    });

    test('dimens per kelas lebih lega', () {
      final kompak = KyoraDimens.hitung(320);
      expect(kompak.kelas, KelasLayar.kompak);
      expect(kompak.lebarLayar, 320);
      expect(kompak.paddingLayar, 14);
      expect(kompak.navBarTinggi, 64);
      expect(kompak.chatAvatar, 40);
      final standar = KyoraDimens.hitung(390);
      expect(standar.paddingLayar, 18);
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
  });
}
