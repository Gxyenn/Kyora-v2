import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/cache_swr.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/download_service.dart';
import 'package:kyora/data/lencana_pengguna.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/clan_subscreens.dart';
import 'package:kyora/ui/screens/global_chat_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/screens/chat_manager_screen.dart';
import 'package:kyora/ui/widgets/floating_chat.dart';
import 'package:kyora/ui/widgets/level.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Json _pesan(String id, String body, {int at = 1000}) => {
  'id': id,
  'user_id': 'orang-$id',
  'body': body,
  'created_at': at,
  'author': {'name': 'Nakama'},
};

CloudApi _cloudDari(Map<String, Object?> Function(Uri) balas) => CloudApi(
  baseUrl: 'https://cloud.test',
  appToken: 'token-test',
  client: MockClient((request) async {
    return http.Response(jsonEncode(balas(request.url)), 200);
  }),
);

class _CloudPopup extends CloudApi {
  @override
  Future<int> chatUnread() async => 3;
  @override
  Future<List<GlobalRoom>> globalRooms() async => [
    GlobalRoom.fromJson({'id': 'umum', 'name': 'Umum', 'kind': 'room'}),
  ];
  @override
  Future<List<ChatPerson>> chatThreads() async => const [];
  @override
  Future<FriendState> friends() async => const FriendState();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CacheLru + gabungPerId', () {
    test('LRU membuang paling lama, sentuhan memperbarui urutan', () {
      final c = CacheLru<String, int>(maksEntri: 2);
      c.simpan('a', 1);
      c.simpan('b', 2);
      expect(c.ambil('a'), 1);
      c.simpan('c', 3);
      expect(c.ambil('b'), isNull);
      expect(c.ambil('a'), 1);
      expect(c.ambil('c'), 3);
      expect(c.panjang, 2);
    });

    test('TTL kedaluwarsa tidak disajikan', () {
      var kini = DateTime(2026);
      final c = CacheLru<String, int>(
        maksEntri: 4,
        ttl: const Duration(minutes: 30),
        sekarang: () => kini,
      );
      c.simpan('x', 1);
      kini = kini.add(const Duration(minutes: 29));
      expect(c.ambil('x'), 1);
      kini = kini.add(const Duration(minutes: 1));
      expect(c.ambil('x'), isNull);
    });

    test(
      'merge per-id: instance lama dipertahankan, baru masuk, hapus hilang',
      () {
        final lama = [
          GlobalMessage.fromJson(_pesan('1', 'satu')),
          GlobalMessage.fromJson(_pesan('2', 'dua')),
          GlobalMessage.fromJson(_pesan('3', 'tiga')),
        ];
        final segar = [
          GlobalMessage.fromJson(_pesan('1', 'satu')),
          GlobalMessage.fromJson(_pesan('2', 'dua (edit)')),
          GlobalMessage.fromJson(_pesan('4', 'empat')),
        ];
        final gabung = gabungPerId(
          lama,
          segar,
          id: (m) => m.id,
          sama: pesanGlobalSama,
        );
        expect(gabung.map((m) => m.id), ['1', '2', '4']);
        expect(identical(gabung[0], lama[0]), isTrue);
        expect(identical(gabung[1], lama[1]), isFalse);
        expect(gabung[1].body, 'dua (edit)');
        expect(daftarIdentik(lama, lama), isTrue);
        expect(daftarIdentik(lama, gabung), isFalse);
      },
    );
  });

  group('cache chat CloudApi', () {
    test('global cache-first + merge identitas + batas 8 room', () async {
      var putaran = 0;
      final cloud = _cloudDari((url) {
        putaran++;
        final room = url.queryParameters['room'];
        return {
          'data': [
            _pesan('$room-1', 'halo'),
            if (putaran > 1) _pesan('$room-2', 'baru', at: 2000),
          ],
        };
      });
      cloud.aturRuangCache('user-a', 1);
      final pertama = await cloud.globalMessages('umum');
      expect(cloud.cachePesanGlobal('umum')!.single.id, 'umum-1');
      final kedua = await cloud.globalMessages('umum');
      expect(kedua.map((m) => m.id), ['umum-1', 'umum-2']);
      expect(identical(kedua.first, pertama.first), isTrue);
      // 8 room terakhir: room ke-9 membuang yang paling lama disentuh.
      for (var i = 0; i < 9; i++) {
        await cloud.globalMessages('room-$i');
      }
      expect(cloud.cachePesanGlobal('umum'), isNull);
      expect(cloud.cachePesanGlobal('room-8'), isNotNull);
    });

    test('DM batas 16 + clan batas 8, keduanya cache-first', () async {
      final cloud = _cloudDari((url) {
        if (url.path.contains('/clan/')) {
          return {
            'data': {
              'items': [
                {
                  'id': 'c1',
                  'user_id': 'u1',
                  'body': 'clan halo',
                  'created_at': '2026-01-01T00:00:00Z',
                },
              ],
              'next_cursor': '',
              'online_count': 2,
            },
          };
        }
        return {
          'data': [
            {
              'id': 'd1',
              'from_id': url.queryParameters['with'],
              'body': 'dm halo',
              'created_at': 1000,
              'is_read': true,
            },
          ],
        };
      });
      cloud.aturRuangCache('user-a', 1);
      for (var i = 0; i < 17; i++) {
        await cloud.directMessages('peer-$i');
      }
      expect(cloud.cachePesanDm('peer-0'), isNull);
      expect(cloud.cachePesanDm('peer-16')!.single.body, 'dm halo');
      for (var i = 0; i < 9; i++) {
        await cloud.clanChat('clan-$i');
      }
      expect(cloud.cacheClanChatPage('clan-0'), isNull);
      expect(cloud.cacheClanChatPage('clan-8')!.items.single.body, 'clan halo');
    });

    test(
      'ganti uid/generasi membuang cache; jawaban ruang lama tidak disimpan',
      () async {
        final penahan = Completer<void>();
        var tahan = false;
        final cloud = CloudApi(
          baseUrl: 'https://cloud.test',
          appToken: 'token-test',
          client: MockClient((request) async {
            if (tahan) await penahan.future;
            return http.Response(
              jsonEncode({
                'data': [_pesan('1', 'rahasia akun lama')],
              }),
              200,
            );
          }),
        );
        cloud.aturRuangCache('user-a', 1);
        await cloud.globalMessages('umum');
        expect(cloud.cachePesanGlobal('umum'), isNotNull);
        // Generasi sama, uid beda -> bersih.
        cloud.aturRuangCache('user-b', 1);
        expect(cloud.cachePesanGlobal('umum'), isNull);
        // Uid sama, generasi beda (masuk ulang) -> bersih.
        await cloud.globalMessages('umum');
        cloud.aturRuangCache('user-b', 2);
        expect(cloud.cachePesanGlobal('umum'), isNull);
        // Permintaan berangkat dari ruang lama, selesai di ruang baru.
        tahan = true;
        final berjalan = cloud.globalMessages('umum');
        cloud.aturRuangCache('user-c', 3);
        penahan.complete();
        await berjalan;
        expect(cloud.cachePesanGlobal('umum'), isNull);
      },
    );

    test('rooms/threads cache-first untuk Chat Manager', () async {
      final cloud = _cloudDari((url) {
        if (url.path.endsWith('/global/rooms')) {
          return {
            'data': [
              {'id': 'umum', 'name': 'Umum', 'kind': 'room', 'unread': 1},
            ],
          };
        }
        return {
          'data': [
            {'id': 'peer', 'name': 'Teman', 'last': 'hai', 'unread': 2},
          ],
        };
      });
      cloud.aturRuangCache('user-a', 1);
      expect(cloud.cacheDaftarRoom(), isNull);
      await cloud.globalRooms();
      await cloud.chatThreads();
      expect(cloud.cacheDaftarRoom()!.single.unread, 1);
      expect(cloud.cacheDaftarChat()!.single.last, 'hai');
      cloud.aturRuangCache(null, 2);
      expect(cloud.cacheDaftarRoom(), isNull);
      expect(cloud.cacheDaftarChat(), isNull);
    });
  });

  group('katalog detail/stream', () {
    late SharedPreferences prefs;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    test('detail cache-first 3 menit, lewat itu refresh upstream', () async {
      var kini = DateTime(2026);
      final permintaan = <Uri>[];
      final api = CatalogApi(
        prefs,
        baseUrl: 'https://katalog.test/anime',
        appToken: 'token-test',
        sekarang: () => kini,
        client: MockClient((request) async {
          permintaan.add(request.url);
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'slug': 'frieren', 'title': 'Frieren'},
            }),
            200,
          );
        }),
      );
      await api.detail('frieren');
      await api.detail('frieren');
      expect(permintaan, hasLength(1));
      kini = kini.add(const Duration(minutes: 2, seconds: 59));
      await api.detail('frieren');
      expect(permintaan, hasLength(1));
      kini = kini.add(const Duration(seconds: 2));
      await api.detail('frieren');
      expect(permintaan, hasLength(2));
      expect(permintaan.last.queryParameters['refresh'], 'true');
      api.dispose();
    });

    test(
      'stream maks 30 menit memori saja, paksa segar melewati cache',
      () async {
        var kini = DateTime(2026);
        var panggilan = 0;
        final api = CatalogApi(
          prefs,
          baseUrl: 'https://katalog.test/anime',
          appToken: 'token-test',
          sekarang: () => kini,
          client: MockClient((request) async {
            panggilan++;
            return http.Response(
              jsonEncode({
                'data': {
                  'streams': [
                    {'url': 'https://video.test/$panggilan.m3u8'},
                  ],
                },
              }),
              200,
            );
          }),
        );
        final a = await api.episode('ep-1');
        final b = await api.episode('ep-1');
        expect(panggilan, 1);
        expect(identical(a, b), isTrue);
        // Tidak pernah ke disk.
        expect(prefs.getKeys().where((k) => k.contains('episode')), isEmpty);
        kini = kini.add(const Duration(minutes: 29));
        await api.episode('ep-1');
        expect(panggilan, 1);
        // Pemulihan error: URL mati tidak disajikan lagi.
        final segar = await api.episode('ep-1', paksaSegar: true);
        expect(panggilan, 2);
        expect(segar.streams.single.url, contains('/2.'));
        kini = kini.add(const Duration(minutes: 31));
        await api.episode('ep-1');
        expect(panggilan, 3);
        // Ganti ruang akun membuang cache stream.
        api.aturRuangCache('user-b', 9);
        await api.episode('ep-1');
        expect(panggilan, 4);
        api.dispose();
      },
    );
  });

  group('sumber unduhan expiry', () {
    test('sumber kedaluwarsa/legacy tidak diserialkan ke disk', () {
      final kini = DateTime.now();
      final segar = DownloadSource(
        quality: '720p',
        host: 'h',
        url: 'https://video.test/a.mp4?token=rahasia',
        diambilPadaMs: kini.millisecondsSinceEpoch,
      );
      final basi = segar.denganCapWaktu(
        kini.subtract(const Duration(minutes: 31)).millisecondsSinceEpoch,
      );
      const legacy = DownloadSource(
        quality: '720p',
        host: 'h',
        url: 'https://video.test/lama.mp4',
      );
      expect(segar.kedaluwarsaPada(kini), isFalse);
      expect(basi.kedaluwarsaPada(kini), isTrue);
      expect(legacy.kedaluwarsaPada(kini), isTrue);
      final tugas = DownloadTask(
        episodeSlug: 'ep',
        animeSlug: 'anime',
        animeTitle: 'Anime',
        episodeTitle: 'Ep 1',
        poster: '',
        sources: [segar, basi, legacy],
        directory: '/tmp/x',
      );
      final json = tugas.toJson();
      expect((json['sources'] as List), hasLength(1));
      tugas.status = 'done';
      expect(tugas.toJson()['sources'], isEmpty);
    });
  });

  group('cache statis akun', () {
    test('registri membersihkan XP + lencana', () {
      XpStore.minta(_CloudPopup(), 'user-x');
      XpStore.data.value = {'user-x': 5000};
      catatLencanaPengguna({
        'id': 'user-x',
        'clan_tag': 'ABC',
        'premium_aktif': true,
      });
      expect(lencanaClan.value, isNotEmpty);
      CacheStatisAkun.bersihkanSemua();
      expect(XpStore.data.value, isEmpty);
      expect(lencanaClan.value, isEmpty);
      expect(aksesGifAvatar.value, isEmpty);
    });
  });

  group('layar chat cache-first', () {
    Future<AppState> buatAppCloud(CloudApi cloud) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final app = AppState(prefs, cloud: cloud);
      app.user = UserProfile.fromJson({'id': 'user-a'});
      cloud.aturRuangCache('user-a', 1);
      return app;
    }

    Widget bungkusLayar(AppState app, Widget anak) =>
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            home: KyoraDimensScope(
              dimens: KyoraDimens.hitung(400),
              child: Scaffold(body: anak),
            ),
          ),
        );

    testWidgets('global: buka ulang langsung dari cache, refresh di latar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var tahan = false;
      final penahan = Completer<void>();
      final cloud = CloudApi(
        baseUrl: 'https://cloud.test',
        appToken: 'token-test',
        client: MockClient((request) async {
          if (tahan &&
              (request.url.path.endsWith('/global/messages') ||
                  request.url.path.endsWith('/global/rooms'))) {
            await penahan.future;
          }
          final data = switch (request.url.path) {
            '/global/rooms' => [
              {'id': 'umum', 'name': 'Umum', 'kind': 'room'},
            ],
            '/global/messages' => [_pesan('1', 'halo dari cache')],
            '/clan/me' => {'clan': null},
            _ => <String, Object?>{},
          };
          return http.Response(jsonEncode({'data': data}), 200);
        }),
      );
      final app = await buatAppCloud(cloud);
      addTearDown(app.dispose);
      await tester.pumpWidget(bungkusLayar(app, const GlobalChatScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('halo dari cache'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      tahan = true;
      await tester.pumpWidget(bungkusLayar(app, const GlobalChatScreen()));
      await tester.pump();
      // Cache tampil seketika walau jaringan belum menjawab.
      expect(find.text('halo dari cache'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      penahan.complete();
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('clan: buka ulang langsung dari cache', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var tahan = false;
      final penahan = Completer<void>();
      final cloud = CloudApi(
        baseUrl: 'https://cloud.test',
        appToken: 'token-test',
        client: MockClient((request) async {
          if (tahan && request.url.path.contains('/chat')) {
            await penahan.future;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'items': [
                  {
                    'id': 'c1',
                    'user_id': 'u1',
                    'name': 'Nakama',
                    'body': 'halo clan cache',
                    'created_at': '2026-01-01T00:00:00Z',
                  },
                ],
                'next_cursor': '',
                'online_count': 1,
              },
            }),
            200,
          );
        }),
      );
      final app = await buatAppCloud(cloud);
      addTearDown(app.dispose);
      const layar = ClanChatScreen(clanId: 'clan-1', clanName: 'Clan');
      await tester.pumpWidget(bungkusLayar(app, layar));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('halo clan cache'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      tahan = true;
      await tester.pumpWidget(bungkusLayar(app, layar));
      await tester.pump();
      expect(find.text('halo clan cache'), findsOneWidget);
      penahan.complete();
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('signOut membersihkan cache statis + chat', () async {
      final cloud = _cloudDari(
        (_) => {
          'data': [_pesan('1', 'isi akun lama')],
        },
      );
      final app = await buatAppCloud(cloud);
      addTearDown(app.dispose);
      await cloud.globalMessages('umum');
      XpStore.data.value = {'user-a': 1234};
      catatLencanaPengguna({'id': 'user-a', 'clan_tag': 'ABC'});
      expect(cloud.cachePesanGlobal('umum'), isNotNull);
      await app.signOut();
      expect(app.user, isNull);
      expect(cloud.cachePesanGlobal('umum'), isNull);
      expect(XpStore.data.value, isEmpty);
      expect(lencanaClan.value, isEmpty);
    });
  });

  group('popup chat', () {
    test('ukuran jendela 220-252 x 200-300 + skala isi', () {
      expect(
        ukuranJendelaPopupChat(const Size(400, 800), clearanceBawah: 80),
        const Size(252, 300),
      );
      expect(
        ukuranJendelaPopupChat(const Size(320, 560), clearanceBawah: 90),
        const Size(224, 224),
      );
      final kecil = ukuranJendelaPopupChat(
        const Size(300, 480),
        clearanceBawah: 200,
      );
      expect(kecil.width, inInclusiveRange(220, 252));
      expect(kecil.height, inInclusiveRange(200, 300));
      expect(skalaIsiPopupChat(252), closeTo(0.663, 0.001));
      expect(skalaIsiPopupChat(220), 0.6);
    });

    test('clearance mini player dinamis', () {
      expect(
        clearancePopupChat(
          dasar: 80,
          miniTampil: false,
          geserMini: Offset.zero,
          fraksiX: 1,
        ),
        80,
      );
      expect(
        clearancePopupChat(
          dasar: 80,
          miniTampil: true,
          geserMini: Offset.zero,
          fraksiX: 1,
        ),
        195,
      );
      // Mini diseret ke atas 40 -> clearance naik 40.
      expect(
        clearancePopupChat(
          dasar: 80,
          miniTampil: true,
          geserMini: const Offset(0, -40),
          fraksiX: 1,
        ),
        235,
      );
      // Popup di kiri / mini jauh di kiri -> tidak bertumpuk.
      expect(
        clearancePopupChat(
          dasar: 80,
          miniTampil: true,
          geserMini: Offset.zero,
          fraksiX: 0,
        ),
        80,
      );
      expect(
        clearancePopupChat(
          dasar: 80,
          miniTampil: true,
          geserMini: const Offset(-300, 0),
          fraksiX: 1,
        ),
        80,
      );
    });

    Future<AppState> buatApp() async {
      SharedPreferences.setMockInitialValues({
        'chat_popup': true,
        'chat_ikon_disembunyi': false,
      });
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final app = AppState(prefs, cloud: _CloudPopup());
      app.user = UserProfile.fromJson({'id': 'user-a', 'premium_aktif': true});
      return app;
    }

    Widget bungkus(AppState app, {double keyboard = 0}) =>
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            theme: K.theme,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(400, 800),
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: KyoraDimensScope(
                dimens: KyoraDimens.hitung(400),
                child: const Scaffold(
                  body: Stack(children: [FloatingChatButton(bottom: 80)]),
                ),
              ),
            ),
          ),
        );

    testWidgets('jendela kecil bisa diseret gagang + snap + fraksi persisten', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = await buatApp();
      addTearDown(app.dispose);
      await tester.pumpWidget(bungkus(app));
      await tester.pump();
      expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
      await tester.tap(find.byKey(const Key('gelembung-popup-chat')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final jendela = find.byKey(const Key('jendela-popup-chat'));
      // Isi harus mengisi penuh lebar jendela (dikurangi border 2px).
      final isi = find.byType(ChatManagerScreen);
      expect(
        tester.getRect(isi).width,
        closeTo(tester.getSize(jendela).width - 2, .5),
      );
      expect(jendela, findsOneWidget);
      expect(tester.getSize(jendela), const Size(252, 300));
      // Seret gagang jauh ke kiri -> snap tepi kiri + fraksi tersimpan.
      await tester.drag(
        find.byKey(const Key('gagang-popup-chat')),
        const Offset(-300, -100),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getTopLeft(jendela).dx, 12);
      expect(app.posisiFraksiPopupChat(jendela: true)!.x, 0);
      // Ketuk latar menutup jendela.
      await tester.tapAt(const Offset(390, 60));
      await tester.pump();
      expect(find.byKey(const Key('jendela-popup-chat')), findsNothing);
      expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
      // Bersihkan timer auto-hide sebelum test selesai.
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('gelembung diseret snap tepi + fraksi persisten', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = await buatApp();
      addTearDown(app.dispose);
      await tester.pumpWidget(bungkus(app));
      await tester.pump();
      await tester.drag(
        find.byKey(const Key('gelembung-popup-chat')),
        const Offset(-320, -200),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.getTopLeft(find.byKey(const Key('gelembung-popup-chat'))).dx,
        12,
      );
      final fraksi = app.posisiFraksiPopupChat(jendela: false)!;
      expect(fraksi.x, 0);
      expect(fraksi.y, lessThan(1));
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('auto-hide ikon 8 dtk, tab memunculkan lagi', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = await buatApp();
      addTearDown(app.dispose);
      await tester.pumpWidget(bungkus(app));
      await tester.pump();
      expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byKey(const Key('gelembung-popup-chat')), findsNothing);
      expect(find.byKey(const Key('tab-popup-chat')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tab-popup-chat')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'jendela auto-tutup 30 dtk lalu ikon 8 dtk; sentuhan mengulang',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = await buatApp();
        addTearDown(app.dispose);
        await tester.pumpWidget(bungkus(app));
        await tester.pump();
        await tester.tap(find.byKey(const Key('gelembung-popup-chat')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 29));
        expect(find.byKey(const Key('jendela-popup-chat')), findsOneWidget);
        // Sentuh jendela -> hitungan 30 detik mulai lagi.
        await tester.tap(find.byKey(const Key('gagang-popup-chat')));
        await tester.pump(const Duration(seconds: 29));
        expect(find.byKey(const Key('jendela-popup-chat')), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        expect(find.byKey(const Key('jendela-popup-chat')), findsNothing);
        expect(find.byKey(const Key('gelembung-popup-chat')), findsOneWidget);
        await tester.pump(const Duration(seconds: 9));
        await tester.pump();
        expect(find.byKey(const Key('tab-popup-chat')), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('keyboard terbuka menahan auto-tutup jendela', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = await buatApp();
      addTearDown(app.dispose);
      await tester.pumpWidget(bungkus(app));
      await tester.pump();
      await tester.tap(find.byKey(const Key('gelembung-popup-chat')));
      await tester.pump();
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpWidget(bungkus(app, keyboard: 300));
      await tester.pump();
      await tester.pump(const Duration(seconds: 45));
      expect(find.byKey(const Key('jendela-popup-chat')), findsOneWidget);
      // Keyboard tutup -> hitungan jalan lagi.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(bungkus(app));
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await tester.pump();
      expect(find.byKey(const Key('jendela-popup-chat')), findsNothing);
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
