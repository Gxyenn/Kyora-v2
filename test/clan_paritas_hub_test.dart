import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';

Clan _clan(String id, {int level = 1, int members = 0, int xp = 0}) =>
    Clan.fromJson({
      'id': id,
      'name': id,
      'tag': id.toUpperCase(),
      'level': level,
      'member_count': members,
      'total_xp': xp,
    });

void main() {
  group('tab Kelola mengikuti izin (ClanKelola.kt)', () {
    test('member biasa hanya Badge/Aktivitas/Lainnya', () {
      final tab = tabKelolaClan(permissions: const {}, role: 'member');
      expect(tab.map((t) => t.$2), ['Badge', 'Aktivitas', 'Lainnya']);
    });

    test('leader pemilik melihat semua tab berurutan', () {
      final tab = tabKelolaClan(
        permissions: const {
          'edit_clan',
          'edit_settings',
          'review_requests',
          'change_role',
          'manage_wallet',
          'invite_member',
          'kick_member',
        },
        role: 'leader',
      );
      expect(tab.map((t) => t.$2), [
        'Badge',
        'Aktivitas',
        'Profil',
        'Join',
        'Persetujuan',
        'Peran',
        'Slot',
        'Tinjauan',
        'Undang',
        'Daftar Blokir',
        'Lainnya',
      ]);
    });

    test('edit_settings saja membuka Join tanpa Profil', () {
      final tab = tabKelolaClan(
        permissions: const {'edit_settings'},
        role: 'officer',
      );
      expect(tab.map((t) => t.$1), contains('join'));
      expect(tab.map((t) => t.$1), isNot(contains('profil')));
    });

    test('Tinjauan hanya role leader, bukan izin', () {
      final tab = tabKelolaClan(
        permissions: const {'kick_member'},
        role: 'vice',
      );
      expect(tab.map((t) => t.$1), isNot(contains('tinjauan')));
    });
  });

  group('urut daftar clan (ClanScreens.kt)', () {
    final a = _clan('a', level: 10, members: 5, xp: 100);
    final b = _clan('b', level: 10, members: 9, xp: 50);
    final c = _clan('c', level: 20, members: 1, xp: 10);

    test('level: level desc lalu totalXp desc', () {
      expect(urutDaftarClan([a, b, c], 'level').map((x) => x.id), [
        'c',
        'a',
        'b',
      ]);
    });

    test('anggota: memberCount desc lalu level desc', () {
      expect(urutDaftarClan([a, b, c], 'members').map((x) => x.id), [
        'b',
        'a',
        'c',
      ]);
    });

    test('baru: urutan server dipertahankan', () {
      expect(urutDaftarClan([a, b, c], 'new').map((x) => x.id), [
        'a',
        'b',
        'c',
      ]);
    });
  });

  group('kuota & kapasitas', () {
    test('kapasitas anggota dari level', () {
      expect(kapasitasAnggotaClan(1), 10);
      expect(kapasitasAnggotaClan(5), 11);
      expect(kapasitasAnggotaClan(1000), 210);
      expect(kapasitasAnggotaClan(5000), 210);
    });

    test('kuota jabatan', () {
      expect(kuotaOfficerClan(1), 2);
      expect(kuotaOfficerClan(100), 22);
      expect(kuotaViceClan(1), 1);
      expect(kuotaViceClan(100), 3);
      expect(kuotaAdmiralClan(1), 1);
      expect(kuotaAdmiralClan(100), 11);
      expect(slotLeaderClan, 2);
    });
  });

  group('role yang bisa diberikan', () {
    test('officer hanya member', () {
      expect(roleBisaDiberikanClan('officer'), ['member']);
    });

    test('vice bisa sampai admiral', () {
      expect(roleBisaDiberikanClan('vice'), ['member', 'officer', 'admiral']);
    });

    test('leader bukan pemilik tidak bisa memberi leader', () {
      expect(roleBisaDiberikanClan('leader'), isNot(contains('leader')));
    });

    test('pemilik yang leader bisa memberi leader', () {
      expect(
        roleBisaDiberikanClan('leader', pemilik: true),
        contains('leader'),
      );
    });

    test('member tidak bisa memberi apa pun', () {
      expect(roleBisaDiberikanClan('member'), isEmpty);
    });
  });

  test('teks sisa waktu klaim', () {
    expect(teksSisaWaktuKlaimClan(0), '1 menit');
    expect(teksSisaWaktuKlaimClan(20 * 60), '20 menit');
    expect(teksSisaWaktuKlaimClan(5 * 3600 + 12 * 60), '5 jam 12 menit');
  });

  test('label tipe transaksi kas', () {
    expect(labelTxTypeClan('donation'), 'Donasi');
    expect(labelTxTypeClan('gacha_pull'), 'Gacha Emblem');
    expect(labelTxTypeClan(''), 'Transaksi');
    expect(labelTxTypeClan('lain'), 'lain');
  });

  group('parser payload kaya', () {
    test('ClanMe membaca clan/role/izin/pemilik', () {
      final me = ClanMe.fromJson({
        'clan': {'id': 'c1', 'name': 'Alpha', 'tag': 'ALP', 'level': 7},
        'membership': {'role': 'leader', 'user_id': 'u1', 'is_owner': true},
        'pending_requests_count': 3,
        'permissions': ['edit_clan', 'kick_member'],
      });
      expect(me.clan?.id, 'c1');
      expect(me.role, 'leader');
      expect(me.userId, 'u1');
      expect(me.isOwner, isTrue);
      expect(me.pendingRequestsCount, 3);
      expect(me.permissions, {'edit_clan', 'kick_member'});
    });

    test('ClanMe tanpa clan', () {
      final me = ClanMe.fromJson(const {});
      expect(me.clan, isNull);
      expect(me.permissions, isEmpty);
    });

    test('ClanConfigData default Kotlin bila kosong', () {
      final cfg = ClanConfigData.fromJson(const {});
      expect(cfg.createCostKyrstal, 1000);
      expect(cfg.createMinLevel, 20);
      expect(cfg.memberSlotPrice, 5000);
      expect(cfg.memberSlotMaxExtra, 1000);
      expect(cfg.leaderSlots, 2);
    });

    test('Clan membaca slot tambahan & pemilik', () {
      final clan = Clan.fromJson({
        'id': 'c1',
        'name': 'Alpha',
        'tag': 'ALP',
        'extra_member_slots': 12,
        'daily_target_pct': 40,
        'owner_id': 'u9',
      });
      expect(clan.extraMemberSlots, 12);
      expect(clan.dailyTargetPct, 40);
      expect(clan.ownerId, 'u9');
    });
  });
}
