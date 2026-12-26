import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';

ClanChatMessage msg(
  String body, {
  String userId = 'aku',
  bool edited = false,
}) => ClanChatMessage.fromJson({
  'id': 'm1',
  'user_id': userId,
  'name': 'Aku',
  'role': 'officer',
  'body': body,
  'user_tag': 'TAGKU',
  'edited': edited,
  'created_at': '2026-12-27T00:00:00Z',
});

void main() {
  group('edit pesan chat clan', () {
    test('hanya pengirim yang bisa edit, stiker tidak bisa', () {
      expect(msg('halo').canEditBy('aku'), isTrue);
      expect(msg('halo').canEditBy('orang'), isFalse);
      expect(msg('halo').canEditBy(null), isFalse);
      expect(msg('halo').canEditBy(''), isFalse);
      expect(msg('#stk https://x/y.gif').canEditBy('aku'), isFalse);
      // Keterangan foto boleh diedit (Kotlin: draft = caption).
      expect(msg('#imgs https://x/y.jpg\ncap').canEditBy('aku'), isTrue);
      expect(msg('#imgs https://x/y.jpg').canEditBy('aku'), isTrue);
    });

    test('caption: teks biasa, keterangan foto, stiker kosong', () {
      expect(msg('halo dunia').caption, 'halo dunia');
      expect(msg('#imgs https://x/y.jpg\ncap bagus').caption, 'cap bagus');
      expect(msg('#imgs https://x/y.jpg').caption, '');
      expect(msg('#stk https://x/y.gif').caption, '');
    });

    test('editedBody mempertahankan header foto', () {
      expect(msg('lama').editedBody('baru'), 'baru');
      expect(
        msg('#imgs https://x/y.jpg\nlama').editedBody('baru'),
        '#imgs https://x/y.jpg\nbaru',
      );
    });

    test('copyWith menandai diedit tanpa mengubah identitas/tag', () {
      final m = msg('lama').copyWith(body: 'baru', edited: true);
      expect(m.body, 'baru');
      expect(m.edited, isTrue);
      expect(m.userTag, 'TAGKU');
      expect(m.role, 'officer');
      expect(m.id, 'm1');
    });
  });
}
