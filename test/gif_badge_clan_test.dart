import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/media_upload.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/clan_screen.dart';
import 'package:kyora/ui/widgets/avatar_frame.dart';
import 'package:kyora/ui/widgets/clan_badge.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyora/ui/widgets/clan_aliran.dart';

Uint8List _bytes(String kepala, [int ukuran = 64]) {
  final b = Uint8List(ukuran);
  b.setAll(0, kepala.codeUnits);
  return b;
}

void main() {
  setUpAll(() => DetakClan.aktif = false);

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    lencanaClan.value = {};
    aksesGifAvatar.value = {};
  });

  group('catatLencanaPengguna', () {
    test(
      'badge clan mencatat clan_id; balasan sebagian tidak menghapusnya',
      () {
        catatLencanaPengguna({
          'data': [
            {
              'user_id': 'u1',
              'clan_tag': 'KYR',
              'clan_color': '#FF0000',
              'clan_emblem': 'naga',
              'clan_id': 'clan-1',
            },
          ],
        });
        expect(lencanaClan.value['u1']?.clanId, 'clan-1');
        expect(lencanaClan.value['u1']?.tag, 'KYR');

        // Payload berikutnya hanya membawa tag (tanpa clan_id).
        catatLencanaPengguna({
          'author': {'id': 'u1', 'clan_tag': 'KYR', 'clan_color': '#00FF00'},
        });
        expect(lencanaClan.value['u1']?.clanId, 'clan-1');
        expect(lencanaClan.value['u1']?.warna, '#00FF00');

        // Keluar clan: tag kosong menghapus badge.
        catatLencanaPengguna({'id': 'u1', 'clan_tag': ''});
        expect(lencanaClan.value.containsKey('u1'), false);
      },
    );

    test('hak GIF: Premium/admin/Developer boleh, member tidak', () {
      catatLencanaPengguna([
        {'id': 'prem', 'avatar_url': 'x', 'tag': 'PREMIUM'},
        {'id': 'adm', 'avatar_url': 'x', 'role': 'admin', 'tag': ''},
        {'id': 'dev', 'avatar_url': 'x', 'is_developer': true},
        {'id': 'aktif', 'avatar_url': 'x', 'premium_aktif': true},
        {'id': 'biasa', 'avatar_url': 'x', 'role': 'member', 'tag': ''},
        // Peta clan sendiri tidak boleh tercatat sebagai pengguna Premium.
        {'id': 'clan-9', 'tag': 'PREMIUM', 'name': 'Clan'},
      ]);
      expect(aksesGifAvatar.value['prem'], true);
      expect(aksesGifAvatar.value['adm'], true);
      expect(aksesGifAvatar.value['dev'], true);
      expect(aksesGifAvatar.value['aktif'], true);
      expect(aksesGifAvatar.value['biasa'], false);
      expect(aksesGifAvatar.value.containsKey('clan-9'), false);
    });
  });

  group('GIF Google statis & anti-beku', () {
    test('urlAvatarStatis persis Kotlin', () {
      expect(
        urlAvatarStatis('https://lh3.googleusercontent.com/a/abc=s96-c'),
        'https://lh3.googleusercontent.com/a/abc=s96-c-rj',
      );
      expect(
        urlAvatarStatis('https://lh3.googleusercontent.com/a/abc'),
        'https://lh3.googleusercontent.com/a/abc=s256-c-rj',
      );
      expect(
        urlAvatarStatis('https://lh3.googleusercontent.com/a/abc=s96-c-rj'),
        'https://lh3.googleusercontent.com/a/abc=s96-c-rj',
      );
      expect(
        urlAvatarStatis('https://s.test/media/a.gif'),
        'https://s.test/media/a.gif',
      );
    });

    test('mungkinBeranimasi: gif/google/media tanpa ekstensi statis', () {
      expect(mungkinBeranimasi('https://s.test/media/a.gif?x=1'), true);
      expect(
        mungkinBeranimasi('https://lh3.googleusercontent.com/a/abc=s96-c'),
        true,
      );
      expect(
        mungkinBeranimasi(
          'https://s.test/media/123e4567-e89b-12d3-a456-426614174000',
        ),
        true,
      );
      expect(mungkinBeranimasi('https://s.test/media/a.png'), false);
      expect(mungkinBeranimasi('https://cdn.test/poster.jpg'), false);
    });

    testWidgets('FramedAvatar: non-Premium statis, Premium bergerak', (
      tester,
    ) async {
      const google = 'https://lh3.googleusercontent.com/a/abc=s96-c';
      Future<String> urlTampil(Widget avatar) async {
        await tester.pumpWidget(MaterialApp(home: Center(child: avatar)));
        return tester.widget<Poster>(find.byType(Poster)).url;
      }

      expect(
        await urlTampil(
          const FramedAvatar(url: google, size: 48, bolehGif: false),
        ),
        '$google-rj',
      );
      expect(
        await urlTampil(
          const FramedAvatar(url: google, size: 48, bolehGif: true),
        ),
        google,
      );
      // Tanpa userId/bolehGif: statis (persis Kotlin userId kosong).
      expect(
        await urlTampil(const FramedAvatar(url: google, size: 48)),
        '$google-rj',
      );
      // Pengguna lain yang tercatat Premium: bergerak.
      aksesGifAvatar.value = {'u-prem': true};
      expect(
        await urlTampil(
          const FramedAvatar(url: google, size: 48, userId: 'u-prem'),
        ),
        google,
      );
      // GIF unggahan (bukan Google) selalu bergerak.
      expect(
        await urlTampil(
          const FramedAvatar(url: 'https://s.test/media/a.gif', size: 48),
        ),
        'https://s.test/media/a.gif',
      );
    });
  });

  group('validasi unggahan bergerak', () {
    test('mimeUnggah: isi berkas menang atas nama', () {
      expect(mimeUnggah(_bytes('GIF89a'), 'foto.jpg'), 'image/gif');
      expect(mimeUnggah(_bytes('bukan gambar'), 'a.gif'), 'image/gif');
    });

    test('galatBannerBergerak: gate, ukuran, isi', () {
      expect(
        galatBannerBergerak(
          bytes: _bytes('GIF89a'),
          aksesPremium: false,
          video: false,
        ),
        contains('khusus Premium'),
      );
      expect(
        galatBannerBergerak(
          bytes: _bytes('GIF89a', maksBackgroundByte),
          aksesPremium: true,
          video: false,
        ),
        contains('di bawah 10 MB'),
      );
      expect(
        galatBannerBergerak(
          bytes: _bytes('GIF89a'),
          aksesPremium: true,
          video: true,
        ),
        contains('bukan gambar'),
      );
      expect(
        galatBannerBergerak(
          bytes: _bytes('GIF89a'),
          aksesPremium: true,
          video: false,
        ),
        isNull,
      );
    });

    test('galatLampiranChat: GIF kegedean ditolak, statis dikompres', () {
      final batas = batasMedia('stiker');
      expect(
        galatLampiranChat(
          bytes: _bytes('GIF89a', batas + 1),
          jenis: 'stiker',
          nama: 'a.gif',
        ),
        contains('harus di bawah 5 MB'),
      );
      // JPEG statis kegedean: bukan galat, pemanggil mengompres.
      final jpeg = Uint8List(batas + 1)..setAll(0, const [0xFF, 0xD8, 0xFF]);
      expect(
        galatLampiranChat(bytes: jpeg, jenis: 'chat_global', nama: 'a.jpg'),
        isNull,
      );
      expect(
        galatLampiranChat(
          bytes: _bytes('bukan gambar'),
          jenis: 'chat_global',
          nama: 'a.jpg',
        ),
        contains('bukan gambar'),
      );
    });
  });

  group('badge clan diketuk', () {
    late AppState app;
    final diminta = <String>[];

    CloudApi cloudPalsu() => CloudApi(
      appToken: 'token-test',
      baseUrl: 'https://kyora.test',
      client: MockClient((request) async {
        diminta.add(request.url.path);
        final data = switch (request.url.path) {
          '/clan/clan-1' => {
            'clan': {
              'id': 'clan-1',
              'name': 'Clan Kyora',
              'tag': 'KYR',
              'level': 5,
              'member_count': 3,
              'max_members': 50,
            },
            'viewer': {'is_member': false},
          },
          '/people' => {'id': 'u1', 'clan_id': 'clan-1', 'clan_tag': 'KYR'},
          _ => <String, Object?>{},
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      diminta.clear();
      app = AppState(
        await SharedPreferences.getInstance(),
        cloud: cloudPalsu(),
      );
    });
    tearDown(() => app.dispose());

    Future<void> pumpBadge(WidgetTester tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(
            home: Scaffold(body: Center(child: LencanaClanUser('u1'))),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('ketuk badge membuka detail clan-nya', (tester) async {
      app.user = UserProfile.fromJson({'id': 'saya', 'name': 'Saya'});
      lencanaClan.value = {
        'u1': (tag: 'KYR', tier: '', warna: '', emblem: '', clanId: 'clan-1'),
      };
      await pumpBadge(tester);
      expect(find.text('KYR'), findsOneWidget);
      await tester.tap(find.byType(LencanaClanUser));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Badge memainkan efek ketuk dulu, baru halaman clan dibuka.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ClanDetailScreen), findsOneWidget);
      expect(find.text('Clan Kyora'), findsWidgets);
      expect(diminta, contains('/clan/clan-1'));
    });

    testWidgets('clan_id belum diketahui: diresolusi dari profil publik', (
      tester,
    ) async {
      app.user = UserProfile.fromJson({'id': 'saya', 'name': 'Saya'});
      lencanaClan.value = {
        'u1': (tag: 'KYR', tier: '', warna: '', emblem: '', clanId: ''),
      };
      await pumpBadge(tester);
      await tester.tap(find.byType(LencanaClanUser));
      // Resolusi profil publik (async) lalu navigasi.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(ClanDetailScreen), findsOneWidget);
      expect(diminta, contains('/people'));
      // Hasil resolusi disimpan untuk ketukan berikutnya.
      expect(lencanaClan.value['u1']?.clanId, 'clan-1');
    });

    testWidgets('belum masuk: diarahkan masuk, tidak membuka clan', (
      tester,
    ) async {
      lencanaClan.value = {
        'u1': (tag: 'KYR', tier: '', warna: '', emblem: '', clanId: 'clan-1'),
      };
      await pumpBadge(tester);
      await tester.tap(find.byType(LencanaClanUser));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ClanDetailScreen), findsNothing);
      expect(find.text('Masuk untuk melihat clan.'), findsOneWidget);
    });
  });
}
