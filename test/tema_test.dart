import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';

void main() {
  group('token tema redesign ui-konsisten', () {
    setUp(() => ThemeController.instance.resetUntukTest());
    tearDown(() => ThemeController.instance.resetUntukTest());

    test('permukaan Glass + alias lama memetakan token baru', () {
      expect(K.surface1, const Color.fromRGBO(255, 255, 255, 0.07));
      expect(K.surface2, const Color.fromRGBO(255, 255, 255, 0.10));
      expect(K.surface3, const Color.fromRGBO(255, 255, 255, 0.14));
      expect(K.divider, const Color.fromRGBO(255, 255, 255, 0.10));
      expect(K.bar, const Color(0xFF17171D).withValues(alpha: 0.82));
      expect(K.modal, const Color(0xFF17171D).withValues(alpha: 0.86));
      expect(K.edge, const Color.fromRGBO(255, 255, 255, 0.12));
      expect(K.mediaScrim, const Color.fromRGBO(0, 0, 0, 0.60));
      expect(K.backgroundTop, const Color(0xFF1A1A21));
      expect(K.backgroundMiddle, const Color(0xFF141419));
      expect(K.backgroundBottom, const Color(0xFF0F0F13));
      // Alias const lama = nilai gelap Glass token baru.
      expect(K.kacaTipis, K.surface1);
      expect(K.kacaSedang, K.surface2);
      expect(K.kacaKuat, K.surface3);
      expect(K.sheetSurface, const Color(0xFF17171D));
      expect(K.text, K.textPrimary);
      expect(K.muted, K.textMuted);
      expect(K.rose, K.danger);
      expect(K.gold, K.premium);
    });

    test('teks + makna + on-fill', () {
      expect(K.textPrimary, const Color(0xFFF5F5F7));
      expect(K.textSecondary, const Color(0xFFDCDCE4));
      expect(K.textMuted, const Color(0xFFBDBFCB));
      expect(K.success, const Color(0xFF22C55E));
      expect(K.onSuccess, const Color(0xFF0C1F13));
      expect(K.warning, const Color(0xFFF97316));
      expect(K.onWarning, const Color(0xFF1F0E00));
      expect(K.danger, const Color(0xFFDC2626));
      expect(K.onDanger, Colors.white);
      expect(K.info, const Color(0xFF38BDF8));
      expect(K.onInfo, const Color(0xFF08202D));
      expect(K.premium, const Color(0xFFF5B301));
      expect(K.onPremium, const Color(0xFF241A00));
      expect(K.admin, const Color(0xFF1D9BF0));
      expect(K.member, const Color(0xFF9C97AC));
    });

    test('aksen picker + turunan kontras', () {
      expect(aksenBawaan.primary, 0xFF7052E8);
      expect(katalogAksen.length, 8);
      expect(K.accent, const Color(0xFF7052E8));
      expect(K.onAccent, Colors.white);
      expect(rasioKontras(K.onAccent, K.accent), greaterThanOrEqualTo(4.5));
      expect(
        rasioKontras(K.accentText, const Color(0xFF45454B)),
        greaterThanOrEqualTo(4.5),
      );
      expect(K.accentTint, K.accent.withValues(alpha: 0.20));
      expect(K.pilihanBrush, K.accentTint);
      expect(K.primaryBrush.colors.last, K.accent);
      expect(K.paletGradien.length, 3);
      expect(K.gradienDari('kyora'), K.gradienDari('kyora'));
    });

    test('colorScheme + tipografi dari token peran', () {
      final tema = K.theme;
      expect(tema.brightness, Brightness.dark);
      expect(tema.colorScheme.primary, K.accent);
      expect(tema.colorScheme.onPrimary, K.onAccent);
      expect(tema.colorScheme.error, K.danger);
      expect(tema.colorScheme.primaryContainer, K.accentTint);
      expect(tema.colorScheme.surface, K.sheetSurface);
      expect(tema.colorScheme.surfaceContainerHighest, K.surface3);
      expect(tema.colorScheme.outline, K.divider);
      expect(tema.colorScheme.scrim, K.modalScrim);
      expect(tema.textTheme.headlineSmall?.fontSize, 20);
      expect(tema.textTheme.titleMedium?.fontSize, 15.5);
      expect(tema.textTheme.bodyMedium?.color, K.textPrimary);
      expect(tema.textTheme.labelSmall?.fontSize, 11);
      expect(tema.dialogTheme.backgroundColor, K.sheetSurface);
      expect(tema.bottomSheetTheme.backgroundColor, K.sheetSurface);
      expect(tema.bottomSheetTheme.dragHandleSize, const Size(44, 4));
      expect(KyoraTeks.judulBaris.fontSize, 14);
      expect(KyoraTeks.labelGrup.fontSize, 11.5);
      expect(
        KyoraTeks.angka.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('dimens per kelas + padding layar skill §4', () {
      final kompak = KyoraDimens.hitung(320);
      expect(kompak.kelas, KelasLayar.kompak);
      expect(kompak.paddingLayar, 12);
      expect(kompak.navBarTinggi, 60);
      expect(kompak.chatAvatar, 40);
      expect(KyoraDimens.hitung(390).paddingLayar, 16);
      expect(KyoraDimens.hitung(500).paddingLayar, 16);
      expect(KyoraDimens.hitung(800).paddingLayar, 24);
      expect(KyoraDimens.hitung(1200).paddingLayar, 32);
      expect(K.paddingLayar(320), 12);
      expect(K.paddingLayar(390), 16);
      expect(K.paddingLayar(800), 24);
      expect(K.paddingLayar(1200), 32);
      final lebar = KyoraDimens.hitung(500);
      expect(lebar.lebarMaksChat, 560);
      expect(lebar.chatGelembungMaks, 340);
      final tablet = KyoraDimens.hitung(900);
      expect(tablet.lebarMaksKonten, 760);
      expect(tablet.kolomGridAnime, 5);
      expect(KyoraDimens.hitung(700).kolomGridAnime, 4);
      expect(K.lebarMaksPengaturan, 600);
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
      expect(find.byType(KyoraDragHandle), findsNothing);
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
