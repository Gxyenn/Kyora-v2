import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/ui/screens/clan_beranda.dart';

ClanMember anggota(
  String id,
  String role, {
  String joined = '2026-01-01T00:00:00Z',
  bool online = false,
}) => ClanMember.fromJson({
  'user_id': id,
  'role': role,
  'name': 'Nama $id',
  'username': 'user$id',
  'joined_at': joined,
  'online': online,
  'level': 7,
  'role_global': 'member',
  'tag': 'TAG$id',
  'bio': 'halo',
});

void main() {
  group('parsing beranda', () {
    test('ClanProfile: cover, kontributor, mingguan, progress', () {
      final p = ClanProfile.fromJson({
        'clan': {
          'id': 'c1',
          'name': 'Clan Uji',
          'tag': 'UJI',
          'banner_url': 'https://x/cover.png',
          'bulletin_text': 'Pengumuman',
          'membership_type': 'approval',
          'member_count': 9,
          'max_members': 30,
          'level': 12,
          'total_xp': 5000,
        },
        'member_count': 10,
        'progression': {
          'level': 12,
          'xp': 5000,
          'next_level_xp': 6000,
          'progress': 0.5,
        },
        'wallet': {'balance': 1234},
        'top_contributors': [
          {
            'user_id': 'u1',
            'name': 'Satu',
            'total_xp': 900,
            'weekly_xp': 100,
            'total_donated': 90,
            'tag': 'DEV',
            'role_global': 'admin',
            'premium_aktif': true,
          },
        ],
        'badge_tier': 'bulat',
        'next_badge_level': 50,
        'weekly_xp': 777,
        'weekly_rank': 3,
      });
      expect(p.clan.bannerUrl, 'https://x/cover.png');
      expect(p.clan.joinPolicy, 'approval');
      expect(p.memberCount, 10);
      expect(p.weeklyXp, 777);
      expect(p.weeklyRank, 3);
      expect(p.progress, 0.5);
      expect(p.topContributors.single.totalDonated, 90);
      expect(p.topContributors.single.tag, 'DEV');
      expect(p.topContributors.single.premium, isTrue);
    });

    test('weekly_rank null dan progress di luar 0..1 diamankan', () {
      final p = ClanProfile.fromJson({
        'clan': {'id': 'c', 'name': 'X', 'tag': 'XX'},
        'progression': {'level': 1, 'progress': 2},
        'wallet': <String, dynamic>{},
        'weekly_rank': null,
      });
      expect(p.weeklyRank, isNull);
      expect(p.progress, 1);
      expect(p.topContributors, isEmpty);
    });

    test('ClanMember: nama tampil, username, gabung, online, bio', () {
      final m = anggota('1', 'vice', online: true);
      expect(m.name, 'Nama 1');
      expect(m.username, 'user1');
      expect(m.joinedAt, contains('2026'));
      expect(m.online, isTrue);
      expect(m.bio, 'halo');
    });

    test('laporan donasi: baris per anggota + target', () {
      final r = ClanDonationReport(50, [
        ClanDonationRow.fromJson({
          'user_id': 'u1',
          'name': 'Satu',
          'role': 'officer',
          'grade': 2,
          'today_donated': 10,
          'week_donated': 70,
          'total_donated': 300,
          'target_kyrstal': 20,
          'target_met': false,
        }),
      ]);
      expect(r.dailyTargetPct, 50);
      expect(r.untuk('u1')?.weekDonated, 70);
      expect(r.untuk('u1')?.targetMet, isFalse);
      expect(r.untuk('lain'), isNull);
    });
  });

  group('urutan anggota', () {
    test('jabatan → XP minggu → total XP → tanggal gabung', () {
      final daftar = [
        anggota('m1', 'member'),
        anggota('lead', 'leader'),
        anggota('off2', 'officer', joined: '2026-02-01T00:00:00Z'),
        anggota('off1', 'officer', joined: '2026-01-01T00:00:00Z'),
        anggota('vice', 'vice'),
        anggota('adm', 'admiral'),
        anggota('m2', 'member', online: true),
      ];
      final kontribusi = {
        'm1': const ClanContribution(weeklyXp: 5, totalXp: 999),
        'm2': const ClanContribution(weeklyXp: 50, totalXp: 1),
        'off1': const ClanContribution(weeklyXp: 10, totalXp: 10),
        'off2': const ClanContribution(weeklyXp: 10, totalXp: 20),
      };
      expect(urutAnggotaClan(daftar, kontribusi).map((m) => m.userId), [
        'lead',
        'vice',
        'adm',
        'off2',
        'off1',
        'm2',
        'm1',
      ]);
    });

    test('peringkat & label peran persis Kotlin', () {
      expect(peringkatJabatanClan('leader'), 50);
      expect(peringkatJabatanClan('vice'), 40);
      expect(peringkatJabatanClan('admiral'), 30);
      expect(peringkatJabatanClan('officer'), 20);
      expect(peringkatJabatanClan('member'), 10);
      expect(peringkatJabatanClan('asing'), 0);
      expect(labelRoleClan('vice'), 'Vice Leader');
      expect(labelRoleClan(null), 'Member');
    });
  });

  group('aktivitas', () {
    final items = [
      ClanActivity.fromJson({
        'id': '1',
        'action_type': 'wallet_donation',
        'actor_name': 'Sari',
        'summary': 'donasi 100',
        'category': 'ekonomi',
        'created_at': '2026-12-27T00:00:00Z',
      }),
      ClanActivity.fromJson({
        'id': '2',
        'action_type': 'member_joined',
        'actor_name': 'Budi',
        'summary': 'bergabung',
        'category': 'member',
        'created_at': '2026-12-27T00:00:00Z',
      }),
      ClanActivity.fromJson({
        'id': '3',
        'action_type': 'role_changed',
        'actor_name': 'Sari',
        'summary': 'jadi Officer',
        'category': 'pengaturan',
        'created_at': '2026-12-27T00:00:00Z',
      }),
    ];

    test('label Indonesia, bukan label mentah', () {
      expect(labelAktivitasClan('wallet_donation'), 'DONASI');
      expect(labelAktivitasClan('member_joined'), 'GABUNG');
      expect(labelAktivitasClan('bulletin_updated'), 'PENGUMUMAN');
      expect(labelAktivitasClan('chat_muted'), 'MODERASI');
      expect(labelAktivitasClan('aneh_baru'), 'ANEH BARU');
    });

    test('filter kategori + pencarian pelaku/label', () {
      expect(saringAktivitasClan(items, kategori: 'ekonomi').single.id, '1');
      expect(saringAktivitasClan(items, query: 'sari').length, 2);
      expect(saringAktivitasClan(items, query: 'donasi').single.id, '1');
      expect(
        saringAktivitasClan(items, kategori: 'member', query: 'sari'),
        isEmpty,
      );
      expect(kategoriAktivitasClan.map((k) => k.$2), [
        'Semua',
        'Ekonomi',
        'Member',
        'Pengaturan',
      ]);
    });
  });

  group('buat clan & donasi', () {
    test('validasi nama/tag/deskripsi/min_level persis Kotlin', () {
      String? v({
        String name = 'Clan Uji',
        String tag = 'UJI',
        String desc = '',
        int min = 1,
      }) => validasiBuatClan(
        name: name,
        tag: tag,
        description: desc,
        minLevel: min,
      );
      expect(v(), isNull);
      expect(v(name: 'ab'), isNotNull);
      expect(v(name: 'a' * 25), isNotNull);
      expect(v(tag: 'a'), isNotNull);
      expect(v(tag: 'abcdef'), isNotNull);
      expect(v(desc: 'a' * 301), isNotNull);
      expect(v(min: 0), isNotNull);
      expect(v(min: 100000), isNotNull);
      expect(v(min: 99999), isNull);
    });

    test('saringan tag: alnum, besar, maks 5', () {
      expect(saringTagClan('ab-cd!efg'), 'ABCDE');
      expect(saringTagClan('a1'), 'A1');
    });

    test('donasi: saldo, tak terbatas, pratinjau XP, batas digit', () {
      expect(donasiClanSah(100, 100), isTrue);
      expect(donasiClanSah(101, 100), isFalse);
      expect(donasiClanKurang(101, 100), isTrue);
      expect(donasiClanSah(999999, 0, takTerbatas: true), isTrue);
      expect(donasiClanSah(0, 100), isFalse);
      expect(xpDonasiClan(25), 250);
      expect(saringJumlahDonasiClan('12a345678901234'), '123456789012');
    });
  });

  test('ringkas angka & tingkat & waktu relatif', () {
    expect(ringkasAngkaClan(411442), '411,4K');
    expect(ringkasAngkaClan(6581170), '6,6M');
    expect(ringkasAngkaClan(2434), '2.434');
    expect(namaTingkatClanDariLevel(1), 'Dasar');
    expect(namaTingkatClanDariLevel(50), 'Perisai');
    expect(namaTingkatClanDariLevel(1000), 'Abadi');
    final kini = DateTime.utc(2026, 12, 27, 12);
    expect(
      waktuRelatifClan('2026-12-27T10:00:00Z', sekarang: kini),
      '2 jam lalu',
    );
    expect(tanggalClan('2026-12-27T10:00:00Z'), contains('2026'));
  });
}
