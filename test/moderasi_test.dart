import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/moderasi.dart';

void main() {
  group('bolehMutePengguna (gerbang Kotlin UserProfileScreen)', () {
    bool cek({
      bool akuAdmin = false,
      bool akuDeveloper = false,
      bool akuPemilik = false,
      bool targetAdmin = false,
      bool targetDeveloper = false,
      bool targetPemilik = false,
    }) => bolehMutePengguna(
      akuAdmin: akuAdmin,
      akuDeveloper: akuDeveloper,
      akuPemilik: akuPemilik,
      targetAdmin: targetAdmin,
      targetDeveloper: targetDeveloper,
      targetPemilik: targetPemilik,
    );

    test('admin boleh mute member, tidak boleh staf/pemilik', () {
      expect(cek(akuAdmin: true), isTrue);
      expect(cek(akuAdmin: true, targetAdmin: true), isFalse);
      expect(cek(akuAdmin: true, targetDeveloper: true), isFalse);
      expect(cek(akuAdmin: true, targetPemilik: true), isFalse);
    });

    test('developer/pemilik boleh mute staf, tidak boleh pemilik', () {
      expect(cek(akuDeveloper: true, targetAdmin: true), isTrue);
      expect(cek(akuDeveloper: true, targetDeveloper: true), isTrue);
      expect(cek(akuDeveloper: true, targetPemilik: true), isFalse);
      expect(cek(akuPemilik: true, targetAdmin: true), isTrue);
      expect(cek(akuPemilik: true, targetPemilik: true), isFalse);
    });

    test('member biasa tidak boleh mute siapa pun', () {
      expect(cek(), isFalse);
      expect(cek(targetAdmin: true), isFalse);
    });
  });

  group('durasi mute (DialogMutePengguna Kotlin)', () {
    test('batas per satuan', () {
      expect(maksDurasiMute('menit'), 43200);
      expect(maksDurasiMute('jam'), 8760);
      expect(maksDurasiMute('hari'), 365);
      expect(durasiMuteValid(10, 'menit'), isTrue);
      expect(durasiMuteValid(0, 'menit'), isFalse);
      expect(durasiMuteValid(366, 'hari'), isFalse);
      expect(durasiMuteValid(8760, 'jam'), isTrue);
      expect(durasiMuteValid(8761, 'jam'), isFalse);
    });
  });

  group('MuteInfo.formatSisa (port Kotlin)', () {
    MuteInfo sisa(int ms) =>
        MuteInfo.fromJson({'muted': true, 'until_ms': 1000000 + ms});
    test('detik/menit/jam/hari', () {
      expect(sisa(0).formatSisa(1000000), '0 detik');
      expect(sisa(30000).formatSisa(1000000), '30 detik');
      expect(sisa(10 * 60000).formatSisa(1000000), '10 menit');
      expect(sisa(90 * 60000).formatSisa(1000000), '1 jam 30 menit');
      expect(sisa(2 * 3600000).formatSisa(1000000), '2 jam');
      expect(sisa(49 * 3600000).formatSisa(1000000), '2 hari 1 jam');
      expect(sisa(48 * 3600000).formatSisa(1000000), '2 hari');
    });
  });

  test('InboxItem membaca from_email untuk kartu System', () {
    final item = InboxItem.fromJson({
      'id': 'f1',
      'from_name': 'Nakama',
      'from_email': 'nakama@example.test',
      'from_id': '1234567890abcd',
    });
    expect(item.fromEmail, 'nakama@example.test');
    expect(item.copyWith(isRead: true).fromEmail, 'nakama@example.test');
  });
}
