import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:kyora/ui/widgets/kyora_nav_bar.dart';

void main() {
  group('tautan sosial remote config', () {
    test('bentuk baru links bebas, hanya yang lengkap tampil', () {
      final s = SocialLinks.fromJson({
        'links': [
          {'title': 'Instagram', 'url': 'https://ig.example/kyora'},
          {'title': 'Kosong', 'url': ''},
          {'name': 'Discord', 'link': 'https://discord.example/kyora'},
        ],
      });
      expect(s.entries.map((e) => e.title), ['Instagram', 'Discord']);
      expect(s.isEmpty, isFalse);
    });

    test('bentuk lama berkunci tetap dikonversi urut Kotlin', () {
      final s = SocialLinks.fromJson({
        'tiktok': 'https://tiktok.example/kyora',
        'instagram': 'https://ig.example/kyora',
        'x': '',
      });
      expect(s.entries.map((e) => e.title), ['Instagram', 'TikTok']);
    });

    test('RemoteConfig membaca social', () {
      final c = RemoteConfig.fromJson({
        'social': {
          'links': [
            {'title': 'Website', 'url': 'https://kyora.example'},
          ],
        },
      });
      expect(c.social.entries.single.title, 'Website');
      expect(RemoteConfig.fromJson({}).social.isEmpty, isTrue);
    });
  });

  group('navbar Kyora', () {
    testWidgets('tab aktif melebar pegas + label, glow di pil aktif', (
      tester,
    ) async {
      var terpilih = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: StatefulBuilder(
                builder: (context, atur) => KyoraNavBar(
                  selectedIndex: terpilih,
                  onSelect: (i) => atur(() => terpilih = i),
                  dimens: KyoraDimens.hitung(390),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Explore'), findsNothing);
      // Cahaya pil aktif digambar CustomPaint di belakang item terpilih.
      expect(find.byType(CustomPaint), findsWidgets);

      await tester.tap(find.byIcon(KyoraIcons.apps));
      await tester.pump();
      expect(terpilih, 1);
      expect(find.text('Explore'), findsOneWidget);
      // Pegas bobot menetap tanpa overflow.
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      final lebarExplore = tester.getSize(find.text('Explore')).width;
      expect(lebarExplore, greaterThan(0));
    });
  });

  group('dialog Kyora', () {
    testWidgets('konfirmasi bahaya mengembalikan true', (tester) async {
      bool? hasil;
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                hasil = await showKyoraDialog<bool>(
                  context,
                  judul: 'Hapus?',
                  isi: 'Permanen.',
                  labelKonfirmasi: 'Hapus',
                  bahaya: true,
                );
              },
              child: const Text('buka'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus?'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(hasil, isTrue);
    });
  });
}
