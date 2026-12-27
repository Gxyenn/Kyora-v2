import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/media_upload.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/leaderboard_screen.dart';
import 'package:kyora/ui/widgets/profile_backdrop.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCloud extends CloudApi {
  @override
  Future<List<GiveawayLeaderEntry>> leaderboardGiveaway({
    int limit = 100,
  }) async => const [];
}

Uint8List _gif([int ukuran = 16]) {
  final b = Uint8List(ukuran);
  b.setAll(0, 'GIF89a'.codeUnits);
  return b;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RemoteConfig social/donation/devComment (Kotlin)', () {
    test(
      'social bentuk baru: links bebas, fallback name/link, saring kosong',
      () {
        final rc = RemoteConfig.fromJson({
          'social': {
            'links': [
              {'title': 'Instagram', 'url': 'https://instagram.com/kyora'},
              {'name': 'Discord', 'link': 'https://discord.gg/kyora'},
              {'title': 'Tanpa URL', 'url': ''},
              {'title': '', 'url': 'https://x.test'},
              {'title': ' ', 'url': ' '},
            ],
          },
        });
        expect(rc.social.entries.map((e) => (e.title, e.url)).toList(), [
          ('Instagram', 'https://instagram.com/kyora'),
          ('Discord', 'https://discord.gg/kyora'),
        ]);
        expect(rc.social.isEmpty, false);
      },
    );

    test('social bentuk lama berkunci tetap dikonversi berurutan Kotlin', () {
      final rc = RemoteConfig.fromJson({
        'social': {
          'website': 'https://kyora.test',
          'instagram': 'https://instagram.com/kyora',
          'x': '',
          'tiktok': 'https://tiktok.com/@kyora',
        },
      });
      expect(rc.social.entries.map((e) => (e.title, e.url)).toList(), [
        ('Instagram', 'https://instagram.com/kyora'),
        ('TikTok', 'https://tiktok.com/@kyora'),
        ('Website', 'https://kyora.test'),
      ]);
      expect(RemoteConfig.fromJson({}).social.isEmpty, true);
    });

    test('donation saweria_url di-trim, kosong = belum tersedia', () {
      final ada = RemoteConfig.fromJson({
        'donation': {'saweria_url': '  https://saweria.co/kyora  '},
      });
      expect(ada.donation.saweriaUrl, 'https://saweria.co/kyora');
      expect(ada.donation.tersedia, true);
      expect(RemoteConfig.fromJson({}).donation.tersedia, false);
    });

    test('devComment dititipkan di broadcast, tampil hanya enabled+isi', () {
      final rc = RemoteConfig.fromJson({
        'broadcast': {
          'dev_comment_enabled': true,
          'dev_comment_text': 'Selamat menonton!',
        },
      });
      expect(rc.devComment.tampil, true);
      expect(rc.devComment.text, 'Selamat menonton!');
      expect(
        RemoteConfig.fromJson({
          'broadcast': {'dev_comment_enabled': true, 'dev_comment_text': ' '},
        }).devComment.tampil,
        false,
      );
      expect(RemoteConfig.fromJson({}).devComment.tampil, false);
    });
  });

  group('Avatar GIF (ImageUpload/KyoraRepo Kotlin)', () {
    test('magic bytes menentukan GIF, bukan nama/MIME umum', () {
      expect(mimeDariMagic(_gif()), 'image/gif');
      expect(adalahGif(mime: 'image/*', nama: 'foto', bytes: _gif()), true);
      expect(
        adalahGif(
          mime: 'image/png',
          nama: 'x.gif',
          bytes: Uint8List.fromList([
            0x89,
            0x50,
            0x4E,
            0x47,
            0x0D,
            0x0A,
            0x1A,
            0x0A,
          ]),
        ),
        false,
      );
      expect(adalahGif(mime: 'image/gif', bytes: Uint8List(0)), true);
      expect(adalahGif(nama: 'x.GIF'), true);
      expect(urlGif('https://s.test/media/a.gif?x=1'), true);
      expect(urlGif('https://s.test/media/a.png'), false);
    });

    test('validasi: non-Premium ditolak, >=10MB ditolak, sah lolos', () {
      expect(
        galatGifAvatar(bytes: _gif(), aksesPremium: false),
        contains('hanya untuk pengguna Premium'),
      );
      expect(
        galatGifAvatar(bytes: _gif(maksBackgroundByte), aksesPremium: true),
        'Ukuran GIF harus di bawah 10 MB.',
      );
      expect(
        galatGifAvatar(bytes: _gif(maksBackgroundByte - 1), aksesPremium: true),
        isNull,
      );
      expect(
        galatGifAvatar(
          bytes: Uint8List.fromList([1, 2, 3]),
          aksesPremium: true,
        ),
        contains('bukan gambar'),
      );
      expect(batasMedia('avatar'), maksBackgroundByte);
      expect(batasMedia('stiker'), 5 * 1024 * 1024);
    });
  });

  group('UI remote config', () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      app = AppState(
        await SharedPreferences.getInstance(),
        cloud: _FakeCloud(),
      );
    });
    tearDown(() => app.dispose());

    Future<void> pumpLeaderboard(WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: LeaderboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('tombol Donate tampil; dialog tanpa tautan menonaktifkan '
        'Buka Saweria', (tester) async {
      app.user = UserProfile.fromJson({
        'id': 'u1',
        'email': 'budi@gmail.com',
        'public_id': 'KYR123',
      });
      app.remoteConfig = RemoteConfig.fromJson({});
      await pumpLeaderboard(tester);
      expect(find.text('Donate'), findsOneWidget);
      expect(find.text('Dukung Kyora lewat Saweria'), findsOneWidget);

      await tester.tap(find.text('Donate'));
      await tester.pumpAndSettle();
      expect(find.text('Dukung Kyora'), findsOneWidget);
      expect(find.text('KYR123'), findsOneWidget);
      expect(find.text('bu***@gmail.com'), findsOneWidget);
      expect(find.text('Donasi belum dibuka.'), findsOneWidget);
      // Centang persetujuan pun tidak mengaktifkan tanpa saweria_url.
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      final tombol = tester.widget<InkWell>(
        find.ancestor(
          of: find.text('Buka Saweria'),
          matching: find.byType(InkWell),
        ),
      );
      expect(tombol.onTap, isNull);
    });

    testWidgets('dialog donasi tanpa login meminta masuk dulu', (tester) async {
      app.remoteConfig = RemoteConfig.fromJson({
        'donation': {'saweria_url': 'https://saweria.co/kyora'},
      });
      await pumpLeaderboard(tester);
      await tester.tap(find.text('Donate'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Masuk ke akun Kyora dulu supaya donasimu bisa tertaut ke leaderboard.',
        ),
        findsOneWidget,
      );
      expect(find.text('Donasi belum dibuka.'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('ProfileBackdrop kosong = latar polos; GIF memuat skeleton '
        'dan pudar bawah terpasang', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SizedBox(
            width: 320,
            height: 230,
            child: ProfileBackdrop(url: '', radius: 0, pudarBawah: 110),
          ),
        ),
      );
      expect(find.byType(SkeletonLatar), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: SizedBox(
            width: 320,
            height: 230,
            child: ProfileBackdrop(
              url: 'https://s.test/media/latar.gif',
              type: 'gif',
              radius: 0,
              pudarBawah: 110,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SkeletonLatar), findsOneWidget);
      expect(find.byType(ShaderMask), findsWidgets);
    });
  });
}
