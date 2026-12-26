import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';

void main() {
  group('parsing identitas clan', () {
    test('Clan membaca cooldown/review nama & tag terpisah', () {
      final clan = Clan.fromJson({
        'id': 'c1',
        'name': 'Kyora',
        'tag': 'KYR',
        'name_review_status': 'approved',
        'tag_review_status': 'pending',
        'name_changed_at': '2026-12-20T00:00:00Z',
        'tag_changed_at': null,
        'name_cooldown_until': '2027-01-19T00:00:00Z',
        'tag_cooldown_until': null,
      });
      expect(clan.nameReviewStatus, 'approved');
      expect(clan.tagReviewStatus, 'pending');
      expect(clan.nameChangedAt, '2026-12-20T00:00:00Z');
      expect(clan.tagChangedAt, '');
      expect(clan.nameCooldownUntil, '2027-01-19T00:00:00Z');
      expect(clan.tagCooldownUntil, '');
    });

    test('Clan tanpa field identitas memakai bawaan Kotlin', () {
      final clan = Clan.fromJson({'id': 'c1', 'name': 'Kyora', 'tag': 'KYR'});
      expect(clan.nameReviewStatus, 'none');
      expect(clan.tagReviewStatus, 'none');
      expect(clan.nameCooldownUntil, '');
      expect(clan.tagCooldownUntil, '');
    });

    test('ClanIdentityCheck: bawaan tersedia, alasan terbaca', () {
      final kosong = ClanIdentityCheck.fromJson({});
      expect(kosong.nameAvailable, isTrue);
      expect(kosong.tagAvailable, isTrue);
      expect(kosong.nameReason, '');

      final cek = ClanIdentityCheck.fromJson({
        'name_available': false,
        'tag_available': true,
        'name_reason': 'Nama sudah dipakai clan lain.',
        'tag_reason': null,
      });
      expect(cek.nameAvailable, isFalse);
      expect(cek.tagAvailable, isTrue);
      expect(cek.nameReason, 'Nama sudah dipakai clan lain.');
      expect(cek.tagReason, '');
    });

    test('ClanIdentityReview membaca riwayat + biaya', () {
      final r = ClanIdentityReview.fromJson({
        'id': 'r1',
        'kind': 'tag',
        'old_value': 'OLD',
        'new_value': 'KYR',
        'status': 'approved',
        'cost_kyrstal': 10000,
        'created_at': '2026-12-27T00:00:00Z',
      });
      expect(r.kind, 'tag');
      expect(r.oldValue, 'OLD');
      expect(r.newValue, 'KYR');
      expect(r.status, 'approved');
      expect(r.costKyrstal, biayaGantiIdentitasClan);
      expect(biayaGantiIdentitasClan, 10000);
    });
  });

  group('cooldown identitas', () {
    final sekarang = DateTime.utc(2026, 12, 27);

    test('kosong/null/tidak valid/sudah lewat = 0 hari', () {
      expect(sisaHariCooldown(null, sekarang: sekarang), 0);
      expect(sisaHariCooldown('', sekarang: sekarang), 0);
      expect(sisaHariCooldown('bukan-tanggal', sekarang: sekarang), 0);
      expect(sisaHariCooldown('2026-12-26T00:00:00Z', sekarang: sekarang), 0);
      expect(sisaHariCooldown('2026-12-27T00:00:00Z', sekarang: sekarang), 0);
    });

    test('sisa hari dibulatkan ke atas seperti sisaHari Kotlin', () {
      expect(sisaHariCooldown('2026-12-27T12:00:00Z', sekarang: sekarang), 1);
      expect(sisaHariCooldown('2026-12-30T00:00:00Z', sekarang: sekarang), 3);
      expect(sisaHariCooldown('2027-01-26T00:00:01Z', sekarang: sekarang), 31);
    });
  });

  group('masalahIdentitasClan', () {
    test('cooldown nama memblokir dan didahulukan dari tag', () {
      expect(
        masalahIdentitasClan(
          ubahNama: true,
          ubahTag: true,
          cooldownNama: 5,
          cooldownTag: 2,
        ),
        'Nama bisa diganti lagi 5 hari lagi.',
      );
    });

    test('cooldown tag terpisah dari nama', () {
      expect(
        masalahIdentitasClan(
          ubahNama: false,
          ubahTag: true,
          cooldownNama: 5,
          cooldownTag: 2,
        ),
        'Tag bisa diganti lagi 2 hari lagi.',
      );
      // Nama tidak diubah: cooldown nama tidak memblokir ganti tag.
      expect(
        masalahIdentitasClan(
          ubahNama: false,
          ubahTag: true,
          cooldownNama: 5,
          cooldownTag: 0,
        ),
        isNull,
      );
    });

    test('ketersediaan live: alasan server, atau bawaan bila kosong', () {
      final cek = ClanIdentityCheck.fromJson({
        'name_available': false,
        'name_reason': 'Nama sudah dipakai clan lain.',
        'tag_available': false,
      });
      expect(
        masalahIdentitasClan(
          ubahNama: true,
          ubahTag: true,
          cooldownNama: 0,
          cooldownTag: 0,
          cek: cek,
        ),
        'Nama sudah dipakai clan lain.',
      );
      expect(
        masalahIdentitasClan(
          ubahNama: false,
          ubahTag: true,
          cooldownNama: 0,
          cooldownTag: 0,
          cek: cek,
        ),
        'Tag tidak tersedia.',
      );
    });

    test('tidak ada perubahan / tersedia = tidak ada masalah', () {
      expect(
        masalahIdentitasClan(
          ubahNama: false,
          ubahTag: false,
          cooldownNama: 9,
          cooldownTag: 9,
        ),
        isNull,
      );
      expect(
        masalahIdentitasClan(
          ubahNama: true,
          ubahTag: true,
          cooldownNama: 0,
          cooldownTag: 0,
          cek: ClanIdentityCheck.fromJson({
            'name_available': true,
            'tag_available': true,
          }),
        ),
        isNull,
      );
    });
  });

  group('izin belanja kas', () {
    test('hanya manage_wallet (Leader) yang boleh belanja kas', () {
      expect(bolehBelanjaKasClan({'manage_wallet'}), isTrue);
      expect(
        bolehBelanjaKasClan({'edit_clan', 'invite_member', 'kick_member'}),
        isFalse,
      );
      expect(bolehBelanjaKasClan(const {}), isFalse);
    });
  });
}
