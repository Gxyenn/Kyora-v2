import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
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
    final trx = PremiumHistory.fromJson({
      'id': 'h2',
      'user_id': 'u1',
      'name': 'Nakama',
      'username': 'nakama',
      'package_name': '1 Bulan',
      'amount': 12000,
      'status': 'pending',
      'source': 'midtrans',
      'order_id': 'ord-1',
      'midtrans_status': 'settlement',
      'duration_days': 30,
    });
    expect(trx.isMidtrans, true);
    expect(trx.isPending, true);
    expect(trx.name, 'Nakama');
    expect(trx.durationDays, 30);
    final sub = PremiumSubscriber.fromJson({
      'user_id': 'u1',
      'name': 'Nakama',
      'package_name': '1 Bulan',
      'until': 9000,
      'remaining_days': 12,
      'active': true,
    });
    expect(sub.active, true);
    expect(sub.remainingDays, 12);

    final rc = RemoteConfig.fromJson({
      'maintenance': {
        'enabled': true,
        'title': 'Istirahat',
        'message': 'Sabar',
        'until_ms': 9999999999999,
      },
      'broadcast': {
        'id': 'b1',
        'enabled': true,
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
    expect(rc.maintenance.enabled, true);
    expect(rc.maintenance.active, true);
    expect(rc.maintenance.title, 'Istirahat');
    expect(rc.maintenance.message, 'Sabar');
    expect(rc.maintenance.untilMs, 9999999999999);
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
      'navigation': {'prev_chapter': null, 'next_chapter': 'komik-2'},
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

  test('chat person, inbox affinity and premium expiry parse', () {
    final person = ChatPerson.fromJson({
      'id': 'u1',
      'username': 'Nakama',
      'name': 'Nama Lama',
      'avatar_frame': 'mythic',
      'role': 'admin',
      'tag': 'Staff',
      'dev_tag_style': 'neon',
      'admin_tag_style': 'gold',
      'is_developer': true,
      'is_owner': true,
      'email': 'a@example.test',
      'premium_aktif': true,
      'is_friend': true,
    });
    expect(person.name, 'Nakama');
    expect(person.avatarFrame, 'mythic');
    expect(person.isDeveloper, true);
    expect(person.isOwner, true);
    expect(person.premium, true);
    expect(person.isFriend, true);
    final friend = ChatPerson.friend({
      'id': 'req-1',
      'user_id': 'u2',
      'username': 'Teman',
      'avatar_frame': 'emas',
    });
    expect(friend.id, 'u2');
    expect(friend.requestId, 'req-1');
    expect(friend.avatarFrame, 'emas');
    final inbox = InboxItem.fromJson({
      'id': 'i1',
      'kind': 'affinity',
      'from_name': 'Teman',
      'from_avatar_frame': 'emas',
      'reply_id': 'r1',
      'reply_preview': 'Halo',
    });
    expect(inbox.isAffinity, true);
    expect(inbox.isFriend, false);
    expect(inbox.isChat, false);
    expect(inbox.replyId, 'r1');
    expect(inbox.fromAvatarFrame, 'emas');
    final premium = UserProfile.fromJson({
      'id': 'u1',
      'premium_until': 1700000000,
    });
    expect(premium.premiumUntil, 1700000000);
  });

  test('content mode, saved gifs and draft prefs persist', () async {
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
    await app.saveGif('https://x.test/a.gif');
    await app.saveGif('https://x.test/b.gif');
    await app.saveGif('https://x.test/a.gif');
    expect(app.savedGifs, ['https://x.test/b.gif', 'https://x.test/a.gif']);
    await app.removeGif('https://x.test/a.gif');
    expect(app.savedGifs, ['https://x.test/b.gif']);
    final raw = jsonDecode(jsonEncode({'ok': true}));
    expect(raw['ok'], true);
  });
}
