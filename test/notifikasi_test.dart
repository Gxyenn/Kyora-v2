import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/notifikasi_lokal.dart';
import 'package:kyora/data/push_payload.dart';
import 'package:shared_preferences/shared_preferences.dart';

PushPayload p(Map<String, String> d) => PushPayload(d);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('javaHashCode', () {
    test('nilai Java yang dikenal', () {
      expect(javaHashCode(''), 0);
      expect(javaHashCode('a'), 97);
      expect(javaHashCode('abc'), 96354);
      // Overflow 32-bit bertanda.
      expect(javaHashCode('chat|pengguna-123456789'), isNegative);
    });
  });

  group('PushPayload', () {
    test('clan_leader_transfer dari kunci type', () {
      final payload = p({'type': 'clan_leader_transfer'});
      expect(payload.jenis, 'clan_leader_transfer');
      expect(tujuanUntuk(payload, isOwner: false), PushTujuan.clan);
    });

    test('channel, ikon, subText, warna sosial', () {
      expect(p({'jenis': 'friend'}).channelId, 'kyora_sosial');
      expect(p({'jenis': 'chat'}).channelId, 'kyora_updates');
      expect(p({'jenis': 'komentar'}).ikon, 'ic_stat_reply');
      expect(p({'jenis': 'pengumuman'}).ikon, 'ic_stat_announce');
      expect(
        p({'jenis': 'tag_chat', 'lokasi': 'clan'}).subText,
        'Kamu di-tag di Chat Clan',
      );
      expect(p({'jenis': 'friend'}).warnaSosial, 0xFF4FC3F7);
      expect(
        p({'jenis': 'afinitas', 'kind': 'partner'}).warnaSosial,
        0xFFFF6B9D,
      );
    });

    test('notifId stabil per percakapan/permintaan', () {
      final chat1 = p({'jenis': 'chat', 'dari': 'u1', 'pesan': 'm1'});
      final chat2 = p({'jenis': 'chat', 'dari': 'u1', 'pesan': 'm2'});
      expect(chat1.notifId(), chat2.notifId());
      expect(chat1.notifId(), javaHashCode('chat|u1'));

      final req = p({
        'jenis': 'afinitas',
        'aksi': 'request',
        'relasi': 'r1',
        'event_id': 'e1',
      });
      expect(req.notifId(), javaHashCode('afinitas|req|r1'));

      final global = p({
        'jenis': 'balasan_global',
        'room': 'room1',
        'event_id': 'e9',
      });
      expect(global.notifId(), javaHashCode('balasan_global|room1'));
    });

    test('notifId inti umum berurutan event>komentar>slug#episode', () {
      expect(
        p({'jenis': 'anime', 'event_id': 'e1', 'komentar': 'k1'}).notifId(),
        javaHashCode('anime|e1'),
      );
      expect(
        p({'jenis': 'komentar', 'komentar': 'k1'}).notifId(),
        javaHashCode('komentar|k1'),
      );
      expect(
        p({'jenis': 'anime', 'slug': 's', 'episode': 'ep1'}).notifId(),
        javaHashCode('anime|s#ep1'),
      );
      // Tanpa inti: milidetik sebagai Int Kotlin (bertanda).
      expect(p({'jenis': 'test'}).notifId(sekarangMs: 0xFFFFFFFF), -1);
    });

    test('routing tap', () {
      expect(
        tujuanUntuk(p({'jenis': 'komentar', 'episode': 'ep1'}), isOwner: false),
        PushTujuan.episodeKomentar,
      );
      expect(
        tujuanUntuk(p({'jenis': 'komentar'}), isOwner: false),
        PushTujuan.tidakAda,
      );
      expect(
        tujuanUntuk(p({'jenis': 'premium_trx'}), isOwner: true),
        PushTujuan.panelTransaksi,
      );
      expect(
        tujuanUntuk(p({'jenis': 'premium_trx'}), isOwner: false),
        PushTujuan.premium,
      );
      expect(
        tujuanUntuk(p({'jenis': 'tag_chat', 'lokasi': 'clan'}), isOwner: false),
        PushTujuan.clan,
      );
      expect(
        tujuanUntuk(p({'jenis': 'tag_chat', 'room': 'r'}), isOwner: false),
        PushTujuan.globalRoom,
      );
      expect(
        tujuanUntuk(p({'jenis': 'ajak_catur'}), isOwner: false),
        PushTujuan.game,
      );
      expect(
        tujuanUntuk(p({'jenis': 'staff_request'}), isOwner: false),
        PushTujuan.tidakAda,
      );
      expect(pesanTujuan(p({'dibalas': 'm1'})), 'm1');
      expect(pesanTujuan(p({'pesan': 'm2', 'dibalas': 'm1'})), 'm2');
    });
  });

  group('NotifikasiLokal', () {
    late SharedPreferences prefs;
    late NotifikasiLokal kotak;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      kotak = NotifikasiLokal(prefs);
    });

    Future<void> balas(String id) => kotak.tambah(
      judul: 'A membalas komentarmu',
      isi: 'isi $id',
      slugEpisode: 'ep1',
      komentarId: id,
      dariId: 'u1',
      dariNama: 'A',
      dariAvatar: '',
      dariPeran: 'member',
      dariFrame: '',
    );

    test('balasan dedup, termasuk setelah dihapus', () async {
      await balas('k1');
      await balas('k1');
      expect(kotak.muat(), hasLength(1));
      expect(kotak.belumDibaca, 1);
      await kotak.hapus(kotak.muat().first.id);
      await balas('k1');
      expect(kotak.muat(), isEmpty);
    });

    test('permintaan pertama terlihat vs ulangan', () async {
      Future<List<InboxItem>?> minta() => kotak.tambahPermintaan(
        kind: 'friend',
        eventId: 'r1',
        refId: 'r1',
        judul: 'Permintaan teman baru',
        isi: 'A ingin berteman',
        dariId: 'u1',
        dariNama: 'A',
        dariAvatar: '',
        dariPeran: 'member',
        dariFrame: '',
      );
      expect(await minta(), isNotNull);
      expect(await minta(), isNull);
      expect(kotak.muat().single.id, 'lokal-friend-r1');
    });

    test('maks 80, tandai dibaca & semua', () async {
      for (var i = 0; i < 85; i++) {
        await balas('k$i');
      }
      expect(kotak.muat(), hasLength(80));
      await kotak.tandaiDibaca(kotak.muat().first.id);
      expect(kotak.belumDibaca, 79);
      await kotak.tandaiSemuaDibaca();
      expect(kotak.belumDibaca, 0);
    });

    test('impor legacy dedup', () async {
      const lama = [
        InboxItem(id: 'srv1', kind: 'reply', title: 'x', createdAt: 2),
        InboxItem(id: 'srv2', kind: 'reply', title: 'y', createdAt: 1),
      ];
      await kotak.imporLama(lama);
      await kotak.imporLama(lama);
      expect(kotak.muat(), hasLength(2));
      expect(kotak.imporSelesai, isFalse);
      await kotak.tandaiImporSelesai();
      expect(kotak.imporSelesai, isTrue);
    });

    test('watermark balasan', () async {
      expect(kotak.balasanSejak, isNull);
      await kotak.simpanBalasanSejak(12345);
      expect(kotak.balasanSejak, 12345);
    });
  });
}
