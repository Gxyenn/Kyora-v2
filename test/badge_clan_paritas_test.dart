import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/clan_badge_screen.dart';
import 'package:kyora/ui/screens/clan_beranda.dart';
import 'package:kyora/ui/screens/clan_screen.dart';
import 'package:kyora/ui/widgets/chat_ticker.dart';
import 'package:kyora/ui/widgets/clan_badge.dart';
import 'package:kyora/ui/widgets/clan_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyora/ui/widgets/clan_aliran.dart';

CloudApi cloudPalsu(Map<String, Object?> rute) => CloudApi(
  appToken: 'token-test',
  baseUrl: 'https://kyora.test',
  client: MockClient((request) async {
    final data = rute[request.url.path] ?? <String, Object?>{};
    return http.Response(
      jsonEncode({'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

Map<String, Object?> clanJson({
  String id = 'clan-1',
  int level = 230,
  String emblem = '',
  String warna = '',
}) => {
  'id': id,
  'name': 'Clan Kyora',
  'tag': 'KYR',
  'level': level,
  'member_count': 3,
  'max_members': 50,
  'equipped_emblem_icon': emblem,
  'equipped_color_hex': warna,
};

void main() {
  setUpAll(() => DetakClan.aktif = false);

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    lencanaClan.value = {};
    aksesGifAvatar.value = {};
  });

  group('store lencana clan', () {
    test('tier dan emblem disimpan terpisah', () {
      catatLencanaPengguna({
        'user_id': 'u1',
        'clan_tag': 'KYR',
        'clan_tier': 'safir',
        'clan_color': '#FFC933',
        'clan_emblem': 'l_101',
        'clan_id': 'clan-1',
      });
      final l = lencanaClan.value['u1']!;
      expect(l.tier, 'safir');
      expect(l.emblem, 'l_101');
      expect(l.warna, '#FFC933');
      expect(l.clanId, 'clan-1');
    });

    test('balasan sebagian tidak menimpa field yang tidak disebut', () {
      catatLencanaPengguna({
        'user_id': 'u1',
        'clan_tag': 'KYR',
        'clan_tier': 'safir',
        'clan_color': '#FFC933',
        'clan_emblem': 'l_101',
        'clan_id': 'clan-1',
      });
      // Hanya tag: tier/warna/emblem/clanId lama bertahan.
      catatLencanaPengguna({'id': 'u1', 'clan_tag': 'KYR'});
      var l = lencanaClan.value['u1']!;
      expect(l.tier, 'safir');
      expect(l.emblem, 'l_101');
      expect(l.warna, '#FFC933');
      expect(l.clanId, 'clan-1');

      // Field yang disebut kosong tetap menimpa (gacha dilepas),
      // clan_id kosong tidak menghapus id yang dikenal.
      catatLencanaPengguna({
        'id': 'u1',
        'clan_tag': 'KYR',
        'clan_emblem': '',
        'clan_color': '',
        'clan_id': '',
      });
      l = lencanaClan.value['u1']!;
      expect(l.emblem, '');
      expect(l.warna, '');
      expect(l.tier, 'safir');
      expect(l.clanId, 'clan-1');

      catatLencanaPengguna({'id': 'u1', 'clan_tag': ''});
      expect(lencanaClan.value.containsKey('u1'), false);
    });
  });

  group('pemetaan style/peringkat tier', () {
    test('style baru tiap 50 level, peringkat I–V tiap 10 level', () {
      expect(kodeTierClanDariLevel(1), 'bulat');
      expect(kodeTierClanDariLevel(49), 'bulat');
      expect(kodeTierClanDariLevel(50), 'perisai');
      expect(kodeTierClanDariLevel(100), 'bintang');
      expect(kodeTierClanDariLevel(230), 'mahkota');
      expect(kodeTierClanDariLevel(1000), 'abadi');
      expect(namaTierClan[indeksStyleClanDariLevel(230)], 'Imperial');
      expect(peringkatBadgeClanDariLevel(1), 1);
      expect(peringkatBadgeClanDariLevel(49), 5);
      expect(peringkatBadgeClanDariLevel(50), 1);
      expect(peringkatBadgeClanDariLevel(99), 5);
      expect(peringkatBadgeClanDariLevel(1000), 5);
      expect(romawiPeringkatClan(3), 'III');
      expect(levelAwalStyleClan(0), 1);
      expect(levelAwalStyleClan(5), 250);
      expect(indeksStyleClanDariKode('imperial'), 4);
      expect(indeksStyleClanDariKode('safir'), 5);
      expect(indeksStyleClanDariKode('tidak-ada'), 0);
      expect(indeksStyleClanDariKode(''), 0);
    });

    test('ambang mahkota/sayap/permata/kilau per tingkat', () {
      final dasar = ornamenBadgeClan(indeksStyle: 0);
      expect(dasar.kilauPita, false);
      expect(dasar.mahkota, false);
      expect(dasar.permataUjung, false);
      expect(dasar.sayapEmas, false);

      final perisai = ornamenBadgeClan(indeksStyle: 1);
      expect(perisai.kilauPita, false);
      expect(perisai.mahkota, false);

      final bintang = ornamenBadgeClan(indeksStyle: 2);
      expect(bintang.kilauPita, true);
      expect(bintang.mahkota, true);
      expect(bintang.permataUjung, false);
      expect(bintang.sayapEmas, false);

      final kristal = ornamenBadgeClan(indeksStyle: 3);
      expect(kristal.permataUjung, true);
      expect(kristal.sayapEmas, false);
      expect(kristal.cincinBerputar, true);

      final imperial = ornamenBadgeClan(indeksStyle: 4);
      expect(imperial.sayapEmas, true);
      // Style di atas Imperial tetap tingkat 4.
      expect(ornamenBadgeClan(indeksStyle: 19).sayapEmas, true);
      expect(ornamenBadgeClan(indeksStyle: 19).tingkat, 4);
    });

    test('kelangkaan emblem/warna menaikkan ornamen + gradasi mengalir', () {
      final legendaris = ornamenBadgeClan(indeksStyle: 0, emblem: 'l_101');
      expect(legendaris.legendaris, true);
      expect(legendaris.mahkota, true);
      expect(legendaris.permataUjung, true);
      expect(legendaris.sayapEmas, false);
      expect(legendaris.cincinBerputar, true);

      final mythic = ornamenBadgeClan(indeksStyle: 0, emblem: 'm_101');
      expect(mythic.mythic, true);
      expect(mythic.sayapEmas, true);

      final imortal = ornamenBadgeClan(indeksStyle: 0, emblem: 'e_101');
      expect(imortal.imortal, true);
      expect(imortal.sayapEmas, true);

      expect(tingkatGayaWarnaClan('#FFC933'), 'L');
      expect(tingkatGayaWarnaClan('#7b2fff'), 'M');
      expect(tingkatGayaWarnaClan('#123456'), null);
      expect(
        ornamenBadgeClan(indeksStyle: 0, warnaHex: '#FFC933').gradasiMengalir,
        true,
      );
      expect(tingkatEmblemClan('l_105'), 'L');
      expect(tingkatEmblemClan('m_201'), 'M');
      expect(tingkatEmblemClan('bintang'), null);
    });
  });

  group('seeding manual dari data clan', () {
    test('myClan men-seed badge diri sendiri', () async {
      final cloud = cloudPalsu({
        '/clan/me': {
          'clan': clanJson(emblem: 'naga', warna: '#123456'),
          'membership': {'user_id': 'saya', 'role': 'leader'},
        },
      });
      final clan = await cloud.myClan();
      expect(clan?.tag, 'KYR');
      final l = lencanaClan.value['saya']!;
      expect(l.tag, 'KYR');
      expect(l.tier, 'mahkota'); // Lv.230
      expect(l.emblem, 'naga');
      expect(l.warna, '#123456');
      expect(l.clanId, 'clan-1');
    });

    test('detail + anggota men-seed badge semua anggota', () async {
      final cloud = cloudPalsu({
        '/clan/clan-1': {
          'clan': clanJson(level: 260),
          'viewer': {'is_member': true, 'role': 'member'},
        },
        '/clan/clan-1/members': {
          'items': [
            {'user_id': 'u1', 'name': 'Satu'},
            {'user_id': 'u2', 'name': 'Dua'},
          ],
          'next_cursor': '',
        },
      });
      await cloud.clanDetail('clan-1');
      final page = await cloud.clanMembers('clan-1');
      expect(page.items.length, 2);
      expect(lencanaClan.value['u1']?.tier, 'safir'); // Lv.260
      expect(lencanaClan.value['u2']?.tag, 'KYR');
      expect(lencanaClan.value['u2']?.clanId, 'clan-1');
    });

    test('profil clan men-seed badge kontributor teratas', () async {
      final cloud = cloudPalsu({
        '/clan/clan-1/profile': {
          'clan': clanJson(level: 10),
          'progression': {'level': 120, 'xp': 5, 'next_level_xp': 10},
          'top_contributors': [
            {'user_id': 'u9', 'name': 'Sembilan'},
          ],
        },
      });
      await cloud.clanProfile('clan-1');
      // Tier dari level progresi (120 = Bintang), bukan level clan mentah.
      expect(lencanaClan.value['u9']?.tier, 'bintang');
    });
  });

  group('widget badge', () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      app = AppState(
        await SharedPreferences.getInstance(),
        cloud: cloudPalsu({
          '/clan/clan-1': {
            'clan': clanJson(),
            'viewer': {'is_member': false},
          },
          '/global/rooms': [
            {'id': 'room1', 'name': 'Global', 'kind': 'room'},
          ],
          '/global/messages': [
            {
              'id': 'm1',
              'user_id': 'u1',
              'body': 'halo semua',
              'created_at': 1,
              'author': {'name': 'Budi'},
            },
          ],
          '/xp': {'u1': 5000},
        }),
      );
      app.user = UserProfile.fromJson({'id': 'saya', 'name': 'Saya'});
    });
    tearDown(() => app.dispose());

    Widget bungkus(Widget anak) => ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(home: Scaffold(body: anak)),
    );

    testWidgets('chip per-user tinggi 30, tidak meluber di baris sempit', (
      tester,
    ) async {
      lencanaClan.value = {
        'u1': (
          tag: 'KYR',
          tier: 'safir',
          warna: '',
          emblem: '',
          clanId: 'clan-1',
        ),
      };
      await tester.pumpWidget(
        bungkus(
          const SizedBox(
            width: 320,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    'Nama Pengguna Yang Sangat Panjang Sekali',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                SizedBox(width: 6),
                LencanaClanUser('u1'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('KYR'), findsOneWidget);
      expect(tester.getSize(find.byType(PlatClan)).height, 30);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('ketuk badge tetap membuka clan-nya', (tester) async {
      lencanaClan.value = {
        'u1': (
          tag: 'KYR',
          tier: 'safir',
          warna: '#FFC933',
          emblem: 'l_101',
          clanId: 'clan-1',
        ),
      };
      await tester.pumpWidget(
        bungkus(const Center(child: LencanaClanUser('u1'))),
      );
      await tester.pump();
      await tester.tap(find.byType(LencanaClanUser));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ClanDetailScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('badge tampil di ticker Home setinggi 24 sejajar pil level', (
      tester,
    ) async {
      lencanaClan.value = {
        'u1': (
          tag: 'KYR',
          tier: 'bintang',
          warna: '',
          emblem: '',
          clanId: 'clan-1',
        ),
      };
      await tester.pumpWidget(
        bungkus(SizedBox(width: 360, child: ChatTicker(onOpen: () {}))),
      );
      // Muat room + pesan + xp, lalu animasi pergantian ticker.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Budi'), findsOneWidget);
      expect(find.text('KYR'), findsOneWidget);
      expect(tester.getSize(find.byType(PlatClan)).height, 24);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'baris anggota + kontributor sama-sama menampilkan badge clan',
      (tester) async {
        final clan = Clan.fromJson(clanJson());
        seedLencanaAnggotaClan(clan, ['u2']);
        await tester.pumpWidget(
          bungkus(
            SizedBox(
              width: 360,
              child: Column(
                children: [
                  BarisAnggotaClan(
                    member: ClanMember.fromJson({
                      'user_id': 'u1',
                      'name': 'Anggota Satu',
                      'role': 'officer',
                    }),
                    weeklyXp: 10,
                    totalXp: 100,
                    onTap: () {},
                    clan: clan,
                    levelClan: 230,
                  ),
                  BarisKontributorClan(
                    peringkat: 1,
                    kontributor: ClanContributor.fromJson({
                      'user_id': 'u2',
                      'name': 'Kontributor Dua',
                    }),
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        // Baris anggota dan kontributor sama-sama membawa badge clan.
        expect(find.text('KYR'), findsNWidgets(2));
        expect(find.text('OFFICER'), findsOneWidget);
        expect(find.text('#1'), findsOneWidget);
        // Baris anggota dan kontributor sama-sama membawa pil Grade.
        expect(find.text('Grade 0'), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        // Ketuk badge membuka clan.
        await tester.tap(find.byType(PlatClanKetuk).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(ClanDetailScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('preview Kelola Badge memakai tag asli per style/rank', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ClanBadgeScreen(
            level: 230,
            tag: 'KYR',
            emblem: 'l_101',
            warnaHex: '#FFC933',
          ),
        ),
      );
      await tester.pump();
      // Kepala badge aktif + preview style yang terlihat memakai tag asli.
      expect(find.text('KYR'), findsWidgets);
      expect(find.textContaining('Imperial'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('reduced-motion: badge tingkat tinggi diam', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Center(
                child: PlatClan(
                  tag: 'KYR',
                  emblem: 'm_101',
                  warna: Color(0xFF7B2FFF),
                  warnaHex: '#7B2FFF',
                  tier: 'mahkota',
                  level: 230,
                  tinggi: 41,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('KYR'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
