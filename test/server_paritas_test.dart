import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/ui/screens/clan_beranda.dart';
import 'package:kyora/ui/screens/clan_screen.dart';
import 'package:kyora/ui/screens/profile_settings_screen.dart';
import 'package:kyora/ui/widgets/chat_bubble.dart';

const _base = 'https://kyora-backend.test/functions/v1/kyora';

CloudApi _api(List<http.Request> requests, Object? data) => CloudApi(
  baseUrl: _base,
  appToken: 'test',
  client: MockClient((r) async {
    requests.add(r);
    return http.Response(jsonEncode({'data': data}), 200);
  }),
);

void main() {
  group('saran @mention (/handle/cari)', () {
    test('data array dibaca jadi id+handle+nama+avatar', () {
      final saran = parseSaranTag([
        {
          'id': 'u1',
          'handle': 'budi',
          'nama': 'Budi Santoso',
          'avatar_url': 'https://img/budi.png',
        },
        {'id': 'u2', 'handle': '', 'nama': 'Tanpa Handle'},
        {'id': 'u3', 'handle': 'budiman', 'nama': '', 'avatar_url': null},
      ]);
      expect(saran, hasLength(2));
      expect(saran.first.id, 'u1');
      expect(saran.first.handle, 'budi');
      expect(saran.first.nama, 'Budi Santoso');
      expect(saran.first.avatarUrl, 'https://img/budi.png');
      expect(saran.last.handle, 'budiman');
    });

    test('bentuk lama {saran: [...]} tetap diterima, kosong aman', () {
      expect(
        parseSaranTag({
          'saran': [
            {'id': 'u1', 'handle': 'budi'},
          ],
        }).single.handle,
        'budi',
      );
      expect(parseSaranTag(null), isEmpty);
      expect(parseSaranTag([]), isEmpty);
    });

    test('mentionSuggestions meminta /handle/cari?q=&clan=', () async {
      final requests = <http.Request>[];
      final api = _api(requests, [
        {'id': 'u1', 'handle': 'budi', 'nama': 'Budi', 'avatar_url': ''},
      ]);
      final saran = await api.mentionSuggestions('bu', clanId: 'c1');
      expect(saran.single.handle, 'budi');
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, endsWith('/handle/cari'));
      expect(requests.single.url.queryParameters, {'q': 'bu', 'clan': 'c1'});
      api.dispose();
    });
  });

  group('ketuk @mention (/handle/id)', () {
    test('parse id dan null', () {
      expect(parseIdHandle({'id': 'u1', 'handle': 'budi'}), 'u1');
      expect(parseIdHandle(null), isNull);
      expect(parseIdHandle({'id': ''}), isNull);
    });

    test('handleId menormalkan @ dan huruf besar', () async {
      final requests = <http.Request>[];
      final api = _api(requests, {'id': 'u9', 'handle': 'budi'});
      expect(await api.handleId('@Budi'), 'u9');
      expect(requests.single.url.path, endsWith('/handle/id'));
      expect(requests.single.url.queryParameters, {'h': 'budi'});
      api.dispose();
    });

    test('mentionDiTeks: bukan email/URL, titik akhir dibuang', () {
      expect(mentionDiTeks('halo @budi_1, apa kabar @sari.'), [
        'budi_1',
        'sari',
      ]);
      expect(mentionDiTeks('email a@budi.com dan x/@sari'), isEmpty);
      expect(mentionDiTeks('tanpa mention'), isEmpty);
    });

    testWidgets('TeksMention diketuk memanggil onMention', (tester) async {
      String? diketuk;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeksMention(
              'halo @budi_1 apa kabar',
              onMention: (h) => diketuk = h,
            ),
          ),
        ),
      );
      await tester.tapOnText(find.textRange.ofSubstring('@budi_1'));
      expect(diketuk, 'budi_1');
    });
  });

  test('deleteChatThread: DELETE /inbox/thread {with}', () async {
    final requests = <http.Request>[];
    final api = _api(requests, {'ok': true, 'with': 'u2'});
    await api.deleteChatThread('u2');
    expect(requests.single.method, 'DELETE');
    expect(requests.single.url.path, endsWith('/inbox/thread'));
    expect(jsonDecode(requests.single.body), {'with': 'u2'});
    api.dispose();
  });

  group('header DM segar (/inbox/peer)', () {
    test('enrich nama/avatar/frame/tag/rank/premium', () {
      final peer = parseChatPeer({
        'id': 'u2',
        'public_id': '123',
        'name': 'Budi Google',
        'username': 'Budi',
        'avatar_url': 'https://img/budi.png',
        'role': 'admin',
        'tag': 'Moderator',
        'avatar_frame': 'emas',
        'is_developer': false,
        'dev_tag_style': '',
        'admin_tag_style': 'azure',
        'leader_level_rank': 1,
        'leader_donor_rank': 2,
        'leader_giveaway_rank': 0,
        'premium_aktif': true,
        'premium_tag_style': 'amber',
      })!;
      expect(peer.person.name, 'Budi');
      expect(peer.person.avatar, 'https://img/budi.png');
      expect(peer.person.avatarFrame, 'emas');
      expect(peer.person.tag, 'Moderator');
      expect(peer.person.role, 'admin');
      expect(peer.levelRank, 1);
      expect(peer.donorRank, 2);
      expect(peer.giveawayRank, 0);
      expect(peer.premium, isTrue);
      expect(peer.premiumTagStyle, 'amber');
    });

    test('chatPeer meminta /inbox/peer?id=, kosong jadi null', () async {
      final requests = <http.Request>[];
      final api = _api(requests, {'id': 'u2', 'name': 'Budi'});
      expect((await api.chatPeer('u2'))!.person.id, 'u2');
      expect(requests.single.url.path, endsWith('/inbox/peer'));
      expect(requests.single.url.queryParameters, {'id': 'u2'});
      api.dispose();
      expect(parseChatPeer({}), isNull);
    });
  });

  group('hadiah harian clan reward_xp', () {
    test('tampil +X Kyrstal · +Y XP', () {
      expect(
        teksHadiahHarianClan({'reward_kyrstal': 25, 'reward_xp': 80}),
        'Klaim harian +25 Kyrstal · +80 XP',
      );
    });

    test('server lama tanpa reward_xp tidak menampilkan XP', () {
      expect(
        teksHadiahHarianClan({'reward_kyrstal': 10}),
        'Klaim harian +10 Kyrstal',
      );
    });
  });

  group('state gabung detail clan', () {
    AksiGabungClan aksi({
      bool isMember = false,
      bool isOwner = false,
      bool diClanLain = false,
      bool penuh = false,
      String invite = '',
      String request = '',
      String type = 'public',
    }) => aksiGabungClan(
      isMember: isMember,
      isOwner: isOwner,
      diClanLain: diClanLain,
      penuh: penuh,
      pendingInviteId: invite,
      pendingRequestId: request,
      membershipType: type,
    );

    test('clan penuh mengunci tombol gabung', () {
      expect(aksi(penuh: true), AksiGabungClan.penuh);
      expect(aksi(penuh: true, type: 'approval'), AksiGabungClan.penuh);
    });

    test('sudah di clan lain mengunci, sebelum penuh/undangan', () {
      expect(aksi(diClanLain: true), AksiGabungClan.clanLain);
      expect(
        aksi(diClanLain: true, penuh: true, invite: 'i1'),
        AksiGabungClan.clanLain,
      );
    });

    test('undangan tetap bisa diterima walau clan penuh', () {
      expect(aksi(penuh: true, invite: 'i1'), AksiGabungClan.terimaUndangan);
    });

    test('pemilik melihat Hapus Clan, anggota lain Keluar', () {
      expect(aksi(isMember: true, isOwner: true), AksiGabungClan.hapus);
      expect(aksi(isMember: true), AksiGabungClan.keluar);
    });

    test('kebijakan gabung lain tidak berubah', () {
      expect(aksi(), AksiGabungClan.gabung);
      expect(aksi(type: 'approval'), AksiGabungClan.mintaGabung);
      expect(
        aksi(type: 'approval', request: 'r1'),
        AksiGabungClan.batalkanPermintaan,
      );
      expect(aksi(type: 'invite_only'), AksiGabungClan.hanyaUndangan);
    });

    test('clanPenuh butuh batas anggota yang diketahui', () {
      Clan clan(int anggota, int maks) => Clan.fromJson({
        'id': 'c1',
        'member_count': anggota,
        'max_members': maks,
      });
      expect(clanPenuh(clan(50, 50)), isTrue);
      expect(clanPenuh(clan(49, 50)), isFalse);
      expect(clanPenuh(clan(50, 0)), isFalse);
    });
  });

  group('cooldown ganti handle/nama', () {
    const sekarang = 1700000000000;
    test('sisa jeda tampil hari/jam/menit', () {
      expect(
        teksSisaJedaProfil(
          sekarang + 2 * 86400000 + 3 * 3600000,
          sekarang: sekarang,
        ),
        'Bisa diganti lagi dalam 2 hari 3 jam',
      );
      expect(
        teksSisaJedaProfil(sekarang + 5 * 3600000, sekarang: sekarang),
        'Bisa diganti lagi dalam 5 jam',
      );
      expect(
        teksSisaJedaProfil(sekarang + 30 * 60000, sekarang: sekarang),
        'Bisa diganti lagi dalam 30 menit',
      );
    });

    test('sudah lewat / belum pernah diganti / pemilik (0) kosong', () {
      expect(teksSisaJedaProfil(sekarang - 1, sekarang: sekarang), '');
      expect(teksSisaJedaProfil(604800000, sekarang: sekarang), '');
      expect(teksSisaJedaProfil(0, sekarang: sekarang), '');
    });
  });
}
