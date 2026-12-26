import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/chat_themes.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('chat poll, gift, mention, and photo parse from message body', () {
    final poll = const ChatPoll('Pilih anime?', ['A', 'B']);
    final msg = GlobalMessage.fromJson({
      'id': 'm1',
      'user_id': 'u1',
      'body': poll.toBody(),
      'author': {'name': 'Nakama', 'avatar_frame': 'legendaris'},
      'created_at': 1000,
    });
    expect(msg.poll.valid, true);
    expect(msg.poll.question, 'Pilih anime?');
    expect(msg.poll.options, ['A', 'B']);
    expect(msg.authorAvatarFrame, 'legendaris');
    expect(
      GlobalMessage.fromJson({'id': 'm2', 'body': '#gift g-123'}).giftId,
      'g-123',
    );
    expect(
      GlobalMessage.fromJson({
        'id': 'm3',
        'body': 'Halo @Nakama dan @budi',
      }).mentions,
      ['nakama', 'budi'],
    );
    expect(
      GlobalMessage.fromJson({
        'id': 'm4',
        'body': '#imgs https://x.test/a.jpg\nCaption',
      }).images,
      ['https://x.test/a.jpg'],
    );
    expect(ChatPoll.fromBody('biasa').valid, false);
    final hasil = HasilPoll.fromJson({
      'counts': [3, '2'],
      'mine': 1,
    });
    expect(hasil.counts, [3, 2]);
    expect(hasil.mine, 1);
  });

  test('affinity state and profile parse relationships', () {
    final state = AffinityState.fromJson({
      'public': true,
      'requests_enabled': false,
      'incoming': [
        {
          'id': 'a1',
          'user_id': 'u2',
          'name': 'Teman',
          'kind': 'partner',
          'status': 'pending',
          'from_me': false,
          'created_at': 123,
        },
      ],
      'active': [
        {
          'id': 'a2',
          'user_id': 'u3',
          'name': 'Sahabat',
          'kind': 'friend',
          'status': 'active',
        },
      ],
    });
    expect(state.publicEnabled, true);
    expect(state.requestsEnabled, false);
    expect(state.incoming.single.kind, AffinityKind.partner);
    expect(state.active.single.active, true);
    final profile = AffinityProfile.fromJson({
      'visible': true,
      'can_request': true,
      'requests_enabled': true,
      'is_friend': false,
      'pair': {'id': 'p', 'name': 'Pasangan', 'kind': 'partner'},
      'relationships': [
        {'id': 'r', 'name': 'Saudara', 'kind': 'sibling'},
      ],
    });
    expect(profile.visible, true);
    expect(profile.canRequest, true);
    expect(profile.pair?.kind, AffinityKind.partner);
    expect(profile.relationships.single.kind, AffinityKind.sibling);
  });

  test('kyrstal, premium, remote config and system models parse', () {
    final k = KyrstalInfo.fromJson({
      'saldo': 1200,
      'harga_tarik': 100,
      'harga_tarik_10': 900,
      'pity_sisa': 4,
      'pity_maks': 10,
      'per_level': 250,
      'premium_per_hari': 100,
      'terpasang': 'b1',
      'peluang': [
        {
          'raritas': 'legendaris',
          'persen': 2.5,
          'kembali': 50,
          'kembali_10': 500,
        },
      ],
      'kolam': [
        {'id': 'b1', 'raritas': 'epik', 'jumlah': 1},
      ],
      'warna': {
        'terpasang': 'w1',
        'pity_sisa': 2,
        'kembali': 10,
        'kolam': [
          {'id': 'w1', 'raritas': 'langka', 'jumlah': 2},
        ],
      },
    });
    expect(k.saldo, 1200);
    expect(k.terpasang, 'b1');
    expect(k.peluang.single.raritas.code, 'legendaris');
    expect(k.kolam.single.dimiliki, true);
    expect(k.warna.kolam.single.jumlah, 2);

    final premium = PremiumInfo.fromJson({
      'active': true,
      'price': 15000,
      'days': 30,
      'until': 5000,
      'pending': false,
      'history': [
        {
          'id': 'h1',
          'package_name': 'Bulanan',
          'amount': 15000,
          'status': 'approved',
        },
      ],
    });
    expect(premium.active, true);
    expect(premium.history.single.packageName, 'Bulanan');

    final rc = RemoteConfig.fromJson({
      'maintenance': {'active': true, 'message': 'Istirahat'},
      'broadcast': {
        'id': 'b1',
        'active': true,
        'title': 'Info',
        'message': 'Halo',
      },
      'chat_filter': {
        'enabled': true,
        'extra_words': ['bad'],
      },
      'update': {
        'version': '3.0.4',
        'version_code': 30004,
        'url': 'https://example.test/app.apk',
        'mandatory': true,
      },
      'avatar_icons': ['a', 'b'],
    });
    expect(rc.maintenance.active, true);
    expect(rc.maintenance.message, 'Istirahat');
    expect(rc.broadcast.title, 'Info');
    expect(rc.chatFilterExtra, ['bad']);
    expect(rc.update.versionCode, 30004);
    expect(rc.update.mandatory, true);

    final ban = BanInfo.fromJson({
      'banned': true,
      'reason': 'Spam',
      'until_ms': 99,
    });
    expect(ban.banned, true);
    expect(ban.reason, 'Spam');
    expect(MuteInfo.fromJson({'muted': false}).aktif, false);
    final chapter = ChapterPage.fromJson({
      'slug': 'komik-1',
      'title': 'Bab 1',
      'prev': '',
      'next': 'komik-2',
      'images': ['https://x.test/1.jpg', 'https://x.test/2.jpg'],
    });
    expect(chapter.images.length, 2);
    expect(chapter.next, 'komik-2');
  });

  test('clan chat, hall, gacha, wallet and notification models parse', () {
    final chat = ClanChatMessage.fromJson({
      'id': 'c1',
      'user_id': 'u1',
      'name': 'Anggota',
      'body': 'Halo',
      'role': 'leader',
      'avatar_frame': 'epik',
      'reply_id': 'c0',
      'reply_preview': 'Hai',
      'created_at': '2026-01-01T10:00:00Z',
    });
    expect(chat.body, 'Halo');
    expect(chat.replyPreview, 'Hai');
    expect(chat.avatarFrame, 'epik');

    final room = ClanHallRoom.fromJson({
      'anime_slug': 'a',
      'anime_title': 'Anime',
      'episode_slug': 'a-1',
      'episode_title': 'Ep 1',
      'position_seconds': '42.5',
      'is_playing': true,
    });
    expect(room.positionSeconds, 42.5);
    expect(room.isPlaying, true);

    final item = ClanGachaItem.fromJson({
      'id': 'g1',
      'kind': 'emblem',
      'name': 'Perisai',
      'rarity': 'L',
      'owned': true,
      'equipped': false,
    });
    expect(item.owned, true);
    expect(item.rarity, 'L');

    final wallet = ClanWalletData(const ClanWallet(500, 1000, 500), [
      ClanLedgerItem.fromJson({
        'id': 'l1',
        'tx_type': 'donation',
        'amount': 200,
        'actor_name': 'Nakama',
        'balance_after': 500,
      }),
    ], '');
    expect(wallet.wallet.balance, 500);
    expect(wallet.items.single.txType, 'donation');
    final notif = ClanNotification.fromJson({
      'id': 'n1',
      'title': 'Clan',
      'body': 'Naik level',
      'read_at': '',
    });
    expect(notif.isRead, false);
    expect(
      ClanActivity.fromJson({
        'id': 'a1',
        'action_type': 'clan_created',
        'summary': 'Clan dibuat',
      }).summary,
      'Clan dibuat',
    );
    final pull = ClanGachaResult.fromJson({
      'item_id': 'g1',
      'name': 'Perisai',
      'rarity': 'L',
      'is_duplicate': true,
      'refund_kyrstal': 300,
    });
    expect(pull.isDuplicate, true);
    expect(pull.refundKyrstal, 300);
  });

  test(
    'content mode, saved gifs, chat theme and draft prefs persist',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final app = AppState(prefs);
      addTearDown(app.dispose);
      expect(app.contentMode, 'anime');
      expect(app.appModeLabel, 'Anime');
      await app.setContentMode('manhwa');
      expect(app.contentMode, 'manhwa');
      expect(app.appModeLabel, 'Manhwa');
      expect(app.catalog.mode, 'manhwa');
      expect(app.chatTheme, 'kyora');
      await app.setChatTheme('sakura');
      expect(app.chatTheme, 'sakura');
      expect(chatThemeById('sakura').name, 'Sakura');
      expect(chatThemeById('tidak-ada').id, 'kyora');
      await app.saveGif('https://x.test/a.gif');
      await app.saveGif('https://x.test/b.gif');
      await app.saveGif('https://x.test/a.gif');
      expect(app.savedGifs, ['https://x.test/b.gif', 'https://x.test/a.gif']);
      await app.removeGif('https://x.test/a.gif');
      expect(app.savedGifs, ['https://x.test/b.gif']);
      final raw = jsonDecode(jsonEncode({'ok': true}));
      expect(raw['ok'], true);
    },
  );
}
