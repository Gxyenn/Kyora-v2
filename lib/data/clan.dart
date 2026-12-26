import 'cloud_api.dart';
import 'models.dart';

/// Kontrak rute `/clan` sama dengan `ClanApi` Kyora Kotlin.
class Clan {
  Clan.fromJson(Json j)
    : id = textOf(j['id']),
      name = textOf(j['name']),
      tag = textOf(j['tag']),
      description = textOf(j['description']),
      logoUrl = textOf(j['logo_url']),
      membershipType = textOf(j['membership_type'], 'public'),
      level = intOf(j['level']) < 1 ? 1 : intOf(j['level']),
      minLevel = intOf(j['min_level']) < 1 ? 1 : intOf(j['min_level']),
      memberCount = intOf(j['member_count']),
      maxMembers = intOf(j['max_members']),
      emblem = textOf(j['equipped_emblem_icon']),
      warnaHex = textOf(j['equipped_color_hex']);
  final String id,
      name,
      tag,
      description,
      logoUrl,
      membershipType,
      emblem,
      warnaHex;
  final int level, minLevel, memberCount, maxMembers;
}

class ClanMember {
  ClanMember.fromJson(Json j)
    : userId = textOf(j['user_id']),
      role = textOf(j['role'], 'member'),
      name = textOf(j['username'], textOf(j['name'], 'Pengguna')),
      avatarUrl = textOf(j['avatar_url']),
      avatarFrame = textOf(j['avatar_frame']),
      level = intOf(j['level']) < 1 ? 1 : intOf(j['level']),
      userRole = textOf(j['role_global'], 'member'),
      tag = textOf(j['tag']),
      isDeveloper = j['is_developer'] == true,
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      premium = j['premium_aktif'] == true;
  final String userId, role, name, avatarUrl, avatarFrame;
  final int level;

  /// Peran global + gaya tag (payload sama dengan `ClanMemberItem` Kotlin).
  final String userRole, tag, devTagStyle, adminTagStyle;
  final bool isDeveloper, premium;
}

class ClanView {
  ClanView(
    this.clan, {
    this.isMember = false,
    this.pendingRequestId = '',
    this.pendingInviteId = '',
    this.role = '',
    this.permissions = const {},
  });
  final Clan clan;
  final bool isMember;
  final String pendingRequestId, pendingInviteId, role;
  final Set<String> permissions;
}

class ClanPage<T> {
  const ClanPage(this.items, this.nextCursor);
  final List<T> items;
  final String nextCursor;
}

extension ClanApi on CloudApi {
  Future<Json> _clan(
    String method,
    String path, {
    Json? body,
    Map<String, String> query = const {},
  }) async =>
      objectOf((await call(method, path, body: body, query: query))['data']);

  /// `null` bila pengguna belum punya clan.
  Future<Clan?> myClan() async {
    final clan = objectOf((await _clan('GET', '/clan/me'))['clan']);
    return clan.isEmpty ? null : Clan.fromJson(clan);
  }

  Future<ClanPage<Clan>> clans({
    String search = '',
    String cursor = '',
    String filter = 'level',
  }) async {
    final data = await _clan(
      'GET',
      '/clan/list',
      query: {
        'limit': '20',
        'sort': filter == 'open' ? 'level' : filter,
        if (filter == 'open') 'membership_type': 'open',
        if (search.isNotEmpty) 'q': search,
        if (cursor.isNotEmpty) 'cursor': cursor,
      },
    );
    return ClanPage(
      objectsOf(data['items']).map(Clan.fromJson).toList(),
      textOf(data['next_cursor']),
    );
  }

  Future<ClanView> clanDetail(String id) async {
    final data = await _clan('GET', '/clan/$id');
    final viewer = objectOf(data['viewer']);
    return ClanView(
      Clan.fromJson(objectOf(data['clan'])),
      isMember: viewer['is_member'] == true,
      pendingRequestId: textOf(viewer['pending_request_id']),
      pendingInviteId: textOf(viewer['pending_invite_id']),
      role: textOf(viewer['role']),
      permissions: {
        if (viewer['permissions'] case final List<dynamic> list)
          for (final p in list) '$p',
      },
    );
  }

  Future<ClanPage<ClanMember>> clanMembers(
    String id, {
    String cursor = '',
  }) async {
    final data = await _clan(
      'GET',
      '/clan/$id/members',
      query: {'limit': '25', if (cursor.isNotEmpty) 'cursor': cursor},
    );
    return ClanPage(
      objectsOf(data['items']).map(ClanMember.fromJson).toList(),
      textOf(data['next_cursor']),
    );
  }

  /// Biaya (Kyrstal) dan level minimal untuk membuat clan.
  Future<(int, int)> clanCreateRule() async {
    final data = await _clan('GET', '/clan/config');
    return (
      intOf(data['create_cost_kyrstal']),
      intOf(data['create_min_level']),
    );
  }

  Future<Clan> createClan({
    required String name,
    required String tag,
    required String description,
    required String membershipType,
  }) async {
    final data = await _clan(
      'POST',
      '/clan',
      body: {
        'name': name,
        'tag': tag,
        'description': description,
        'membership_type': membershipType,
      },
    );
    return Clan.fromJson(objectOf(data['clan']));
  }

  Future<void> joinClan(String id) => _clan('POST', '/clan/$id/join');
  Future<void> requestClan(String id) =>
      _clan('POST', '/clan/$id/request', body: {'message': ''});
  Future<void> cancelClanRequest(String requestId) =>
      _clan('POST', '/clan/requests/$requestId/cancel');
  Future<void> leaveClan(String id) => _clan('POST', '/clan/$id/leave');
}

/// Satu entri permintaan gabung, permintaan kick, kandidat, atau undangan.
class ClanEntry {
  const ClanEntry(this.id, this.name, this.avatarUrl, [this.note = '']);
  final String id, name, avatarUrl, note;
}

extension ClanManageApi on CloudApi {
  Future<List<Json>> _items(String path, [String cursor = '']) async {
    final data = await _clan(
      'GET',
      path,
      query: {if (cursor.isNotEmpty) 'cursor': cursor},
    );
    return objectsOf(data['items']).toList();
  }

  Future<List<ClanEntry>> clanJoinRequests(String id) async => [
    for (final j in await _items('/clan/$id/requests'))
      ClanEntry(
        textOf(j['id']),
        textOf(j['username'], textOf(j['name'], 'Pengguna')),
        textOf(j['avatar_url']),
        textOf(j['message']),
      ),
  ];

  Future<void> decideClanRequest(String id, String requestId, bool approve) =>
      _clan(
        'POST',
        '/clan/$id/requests/$requestId/decide',
        body: {'approve': approve},
      );

  Future<List<ClanEntry>> clanKickRequests(String id) async => [
    for (final j in await _items('/clan/$id/kick-requests'))
      ClanEntry(
        textOf(j['id']),
        textOf(j['target_name'], 'Pengguna'),
        textOf(j['target_avatar']),
        'Diajukan ${textOf(j['requester_name'], 'Officer')}',
      ),
  ];

  Future<void> reviewClanKick(String id, String requestId, bool approve) =>
      _clan(
        'POST',
        '/clan/$id/kick-requests/$requestId',
        body: {'approve': approve},
      );

  /// Teman yang belum punya clan.
  Future<List<ClanEntry>> clanCandidates() async => [
    for (final j in await _items('/clan/invite-candidates'))
      ClanEntry(
        textOf(j['user_id']),
        textOf(j['username'], textOf(j['name'], 'Pengguna')),
        textOf(j['avatar_url']),
      ),
  ];

  Future<void> inviteToClan(String id, String userId) =>
      _clan('POST', '/clan/$id/invite', body: {'user_id': userId});

  Future<List<ClanEntry>> myClanInvites() async => [
    for (final j in await _items('/clan/invites/me'))
      ClanEntry(
        textOf(j['id']),
        textOf(objectOf(j['clan'])['name'], 'Clan'),
        textOf(objectOf(j['clan'])['logo_url']),
        textOf(j['clan_id']),
      ),
  ];

  Future<void> respondClanInvite(String inviteId, bool accept) => _clan(
    'POST',
    '/clan/invites/$inviteId/respond',
    body: {'accept': accept},
  );

  /// `true` bila kick dari Officer masih menunggu persetujuan Leader.
  Future<bool> kickClanMember(String id, String userId) async =>
      (await _clan(
        'POST',
        '/clan/$id/kick',
        body: {'user_id': userId},
      ))['pending'] ==
      true;

  Future<void> setClanRole(String id, String userId, String role) => _clan(
    'POST',
    '/clan/$id/members/${Uri.encodeComponent(userId)}/role',
    body: {'role': role},
  );
}

// ---------------------------------------------------------------------------
// Chat clan, Clan Hall, gacha emblem/warna, wallet bersama, aktivitas & notifikasi
// ---------------------------------------------------------------------------

class ClanChatMessage {
  ClanChatMessage.fromJson(Json j)
    : id = textOf(j['id']),
      userId = textOf(j['user_id']),
      name = textOf(j['name'], 'Pengguna'),
      avatarUrl = textOf(j['avatar_url']),
      avatarFrame = textOf(j['avatar_frame']),
      role = textOf(j['role'], 'member'),
      body = textOf(j['body']),
      publicId = textOf(j['public_id']),
      userRole = textOf(j['user_role'], 'member'),
      userTag = textOf(j['user_tag']),
      isDeveloper = j['is_developer'] == true,
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      online = j['online'] == true,
      replyId = textOf(j['reply_id']),
      replyName = textOf(j['reply_name']),
      replyPreview = textOf(j['reply_preview']),
      replyIsPhoto = j['reply_is_foto'] == true,
      edited = j['edited'] == true,
      createdAt = textOf(j['created_at']);
  final String id, userId, name, avatarUrl, avatarFrame, role, body;
  final String publicId, userRole, userTag, replyId, replyName, replyPreview;
  final String devTagStyle, adminTagStyle;
  final bool isDeveloper, online, replyIsPhoto, edited;
  final String createdAt;
}

class ClanChatPage {
  const ClanChatPage(this.items, this.nextCursor, this.onlineCount);
  final List<ClanChatMessage> items;
  final String nextCursor;
  final int onlineCount;
}

class ClanHallRoom {
  ClanHallRoom.fromJson(Json j)
    : animeSlug = textOf(j['anime_slug']),
      animeTitle = textOf(j['anime_title']),
      episodeSlug = textOf(j['episode_slug']),
      episodeTitle = textOf(j['episode_title']),
      positionSeconds = double.tryParse('${j['position_seconds']}') ?? 0,
      isPlaying = j['is_playing'] == true,
      hostId = textOf(j['host_id']),
      updatedAt = textOf(j['updated_at']);
  final String animeSlug,
      animeTitle,
      episodeSlug,
      episodeTitle,
      hostId,
      updatedAt;
  final double positionSeconds;
  final bool isPlaying;
}

class ClanHallViewer {
  const ClanHallViewer(
    this.userId,
    this.name,
    this.avatarUrl, {
    this.avatarFrame = '',
    this.tag = '',
    this.userRole = 'member',
    this.isDeveloper = false,
    this.devTagStyle = '',
    this.adminTagStyle = '',
  });
  final String userId, name, avatarUrl, avatarFrame, tag, userRole;
  final String devTagStyle, adminTagStyle;
  final bool isDeveloper;
}

class ClanHallMessage {
  const ClanHallMessage(
    this.id,
    this.userId,
    this.name,
    this.avatarUrl,
    this.body,
    this.createdAt, {
    this.avatarFrame = '',
    this.tag = '',
    this.userRole = 'member',
    this.isDeveloper = false,
    this.devTagStyle = '',
    this.adminTagStyle = '',
  });
  final String id, userId, name, avatarUrl, body, createdAt;
  final String avatarFrame, tag, userRole, devTagStyle, adminTagStyle;
  final bool isDeveloper;
}

class ClanHallData {
  const ClanHallData({
    required this.room,
    required this.serverTime,
    required this.viewers,
    required this.messages,
  });
  final ClanHallRoom room;
  final String serverTime;
  final List<ClanHallViewer> viewers;
  final List<ClanHallMessage> messages;
}

class ClanGachaItem {
  ClanGachaItem.fromJson(Json j)
    : id = textOf(j['id']),
      kind = textOf(j['kind']),
      name = textOf(j['name'], 'Item'),
      description = textOf(j['description']),
      rarity = textOf(j['rarity'], 'C'),
      colorHex = textOf(j['color_hex'], '#8B5CF6'),
      symbol = textOf(j['symbol']),
      owned = j['owned'] == true,
      equipped = j['equipped'] == true,
      icon = textOf(j['icon']),
      weight = intOf(j['weight'], 1);
  final String id, kind, name, description, rarity, colorHex, symbol, icon;
  final bool owned, equipped;
  final int weight;
}

class ClanGachaHistory {
  ClanGachaHistory.fromJson(Json j)
    : id = textOf(j['id']),
      itemId = textOf(j['item_id']),
      itemName = textOf(j['item_name']),
      kind = textOf(j['kind']),
      rarity = textOf(j['rarity'], 'C'),
      colorHex = textOf(j['color_hex'], '#8B5CF6'),
      isDuplicate = j['is_duplicate'] == true,
      refundKyrstal = intOf(j['refund_kyrstal']),
      actorName = textOf(j['actor_name']),
      actorAvatar = textOf(j['actor_avatar']),
      createdAt = textOf(j['created_at']),
      batchSize = intOf(j['batch_size'], 1),
      icon = textOf(j['icon']);
  final String id, itemId, itemName, kind, rarity, colorHex, icon;
  final bool isDuplicate;
  final int refundKyrstal, batchSize;
  final String actorName, actorAvatar, createdAt;
}

class ClanGachaInfo {
  const ClanGachaInfo({
    required this.items,
    required this.history,
    required this.pullsSinceLegendary,
    required this.pullsSinceMythic,
    required this.totalPulls,
    required this.costSingle,
    required this.costTen,
    required this.refunds,
    this.rates = const {},
  });
  final List<ClanGachaItem> items;
  final List<ClanGachaHistory> history;
  final int pullsSinceLegendary, pullsSinceMythic, totalPulls;
  final int costSingle, costTen;
  final Map<String, int> refunds;

  /// Peluang per tingkat raritas (persen) dari server.
  final Map<String, int> rates;
}

class ClanGachaResult {
  ClanGachaResult.fromJson(Json j)
    : itemId = textOf(j['item_id']),
      name = textOf(j['name'], 'Item'),
      kind = textOf(j['kind']),
      rarity = textOf(j['rarity'], 'C'),
      colorHex = textOf(j['color_hex'], '#8B5CF6'),
      isDuplicate = j['is_duplicate'] == true,
      refundKyrstal = intOf(j['refund_kyrstal']),
      icon = textOf(j['icon']);
  final String itemId, name, kind, rarity, colorHex, icon;
  final bool isDuplicate;
  final int refundKyrstal;
}

class ClanGachaPull {
  const ClanGachaPull(
    this.cost,
    this.refundTotal,
    this.balanceAfter,
    this.results,
  );
  final int cost, refundTotal, balanceAfter;
  final List<ClanGachaResult> results;
}

class ClanWallet {
  const ClanWallet(this.balance, this.totalIn, this.totalOut);
  final int balance, totalIn, totalOut;
}

class ClanLedgerItem {
  ClanLedgerItem.fromJson(Json j)
    : id = textOf(j['id']),
      txType = textOf(j['tx_type']),
      amount = intOf(j['amount']),
      actorName = textOf(j['actor_name']),
      note = textOf(j['note']),
      balanceAfter = intOf(j['balance_after']),
      createdAt = textOf(j['created_at']);
  final String id, txType, actorName, note, createdAt;
  final int amount, balanceAfter;
}

class ClanWalletData {
  const ClanWalletData(this.wallet, this.items, this.nextCursor);
  final ClanWallet wallet;
  final List<ClanLedgerItem> items;
  final String nextCursor;
}

class ClanActivity {
  ClanActivity.fromJson(Json j)
    : id = textOf(j['id']),
      actionType = textOf(j['action_type']),
      actorName = textOf(j['actor_name']),
      summary = textOf(j['summary']),
      createdAt = textOf(j['created_at']);
  final String id, actionType, actorName, summary, createdAt;
}

class ClanNotification {
  ClanNotification.fromJson(Json j)
    : id = textOf(j['id']),
      title = textOf(j['title']),
      body = textOf(j['body']),
      readAt = textOf(j['read_at']),
      createdAt = textOf(j['created_at']);
  final String id, title, body, readAt, createdAt;
  bool get isRead => readAt.isNotEmpty;
}

extension ClanChatApi on CloudApi {
  Future<ClanChatPage> clanChat(
    String id, {
    String cursor = '',
    String after = '',
  }) async {
    final data = await _clan(
      'GET',
      '/clan/$id/chat',
      query: {
        'limit': '30',
        if (cursor.isNotEmpty) 'cursor': cursor,
        if (after.isNotEmpty) 'after': after,
      },
    );
    return ClanChatPage(
      objectsOf(data['items']).map(ClanChatMessage.fromJson).toList(),
      textOf(data['next_cursor']),
      intOf(data['online_count']),
    );
  }

  Future<void> sendClanChat(String id, String body, {String replyId = ''}) =>
      _clan(
        'POST',
        '/clan/$id/chat',
        body: {'body': body, if (replyId.isNotEmpty) 'reply_id': replyId},
      );

  Future<void> editClanChat(String id, String msgId, String body) =>
      _clan('PATCH', '/clan/$id/chat/$msgId', body: {'body': body});

  Future<void> deleteClanChat(String id, String msgId) =>
      _clan('DELETE', '/clan/$id/chat/$msgId');

  Future<void> muteClanMember(
    String id,
    String userId, {
    int minutes = 30,
    String reason = '',
  }) => _clan(
    'POST',
    '/clan/$id/chat/mute',
    body: {'user_id': userId, 'minutes': minutes, 'reason': reason},
  );

  Future<void> unmuteClanMember(String id, String userId) =>
      _clan('POST', '/clan/$id/chat/unmute', body: {'user_id': userId});

  Future<ClanHallData> clanHall(String id) async {
    final d = await _clan('GET', '/clan/$id/hall');
    return ClanHallData(
      room: ClanHallRoom.fromJson(objectOf(d['room'])),
      serverTime: textOf(d['server_time']),
      viewers: [
        for (final v in objectsOf(d['viewers']))
          ClanHallViewer(
            textOf(v['user_id']),
            textOf(v['name'], 'Pengguna'),
            textOf(v['avatar_url']),
            avatarFrame: textOf(v['avatar_frame']),
            tag: textOf(v['tag'], textOf(v['user_tag'])),
            userRole: textOf(v['user_role'], textOf(v['role'], 'member')),
            isDeveloper: v['is_developer'] == true,
            devTagStyle: textOf(v['dev_tag_style']),
            adminTagStyle: textOf(v['admin_tag_style']),
          ),
      ],
      messages: [
        for (final m in objectsOf(d['messages']))
          ClanHallMessage(
            textOf(m['id']),
            textOf(m['user_id']),
            textOf(m['name'], 'Pengguna'),
            textOf(m['avatar_url']),
            textOf(m['body']),
            textOf(m['created_at']),
            avatarFrame: textOf(m['avatar_frame']),
            tag: textOf(m['tag'], textOf(m['user_tag'])),
            userRole: textOf(m['user_role'], textOf(m['role'], 'member')),
            isDeveloper: m['is_developer'] == true,
            devTagStyle: textOf(m['dev_tag_style']),
            adminTagStyle: textOf(m['admin_tag_style']),
          ),
      ],
    );
  }

  Future<void> updateClanHall(
    String id, {
    required String animeSlug,
    required String animeTitle,
    required String episodeSlug,
    required String episodeTitle,
    required double positionSeconds,
    required bool isPlaying,
  }) => _clan(
    'POST',
    '/clan/$id/hall/update',
    body: {
      'anime_slug': animeSlug,
      'anime_title': animeTitle,
      'episode_slug': episodeSlug,
      'episode_title': episodeTitle,
      'position_seconds': positionSeconds,
      'is_playing': isPlaying,
    },
  );

  Future<void> clanHallHeartbeat(String id) =>
      _clan('POST', '/clan/$id/hall/heartbeat');

  Future<void> sendClanHallChat(String id, String body) =>
      _clan('POST', '/clan/$id/hall/chat', body: {'body': body});

  Future<ClanGachaInfo> clanGacha(String id) async {
    final d = await _clan('GET', '/clan/$id/gacha');
    final pity = objectOf(d['pity']);
    final costs = objectOf(d['costs']);
    final refundsRaw = objectOf(d['refunds']);
    return ClanGachaInfo(
      items: objectsOf(d['items']).map(ClanGachaItem.fromJson).toList(),
      history: objectsOf(d['history']).map(ClanGachaHistory.fromJson).toList(),
      pullsSinceLegendary: intOf(pity['pulls_since_legendary']),
      pullsSinceMythic: intOf(pity['pulls_since_mythic']),
      totalPulls: intOf(pity['total_pulls']),
      costSingle: intOf(costs['single'], 500),
      costTen: intOf(costs['ten'], 5000),
      refunds: {
        for (final k in ['C', 'R', 'E', 'L', 'M', 'I']) k: intOf(refundsRaw[k]),
      },
      rates: {
        for (final e in objectOf(d['rates']).entries) e.key: intOf(e.value),
      },
    );
  }

  Future<ClanGachaPull> clanGachaPull(String id, int count) async {
    final d = await _clan(
      'POST',
      '/clan/$id/gacha/pull',
      body: {'count': count},
    );
    return ClanGachaPull(
      intOf(d['cost']),
      intOf(d['refund_total']),
      intOf(d['balance_after']),
      objectsOf(d['results']).map(ClanGachaResult.fromJson).toList(),
    );
  }

  Future<void> clanGachaEquip(String id, String itemId) =>
      _clan('POST', '/clan/$id/gacha/equip', body: {'item_id': itemId});

  /// Batas pity gacha clan (Legendaris, Mythic) dari `/clan/config`.
  Future<(int, int)> clanGachaPity() async {
    final data = await _clan('GET', '/clan/config');
    return (intOf(data['pity_legendary'], 50), intOf(data['pity_mythic'], 100));
  }

  Future<ClanWalletData> clanWallet(String id, {String cursor = ''}) async {
    final d = await _clan(
      'GET',
      '/clan/$id/wallet',
      query: {'limit': '20', if (cursor.isNotEmpty) 'cursor': cursor},
    );
    final w = objectOf(d['wallet']);
    return ClanWalletData(
      ClanWallet(
        intOf(w['balance']),
        intOf(w['total_in']),
        intOf(w['total_out']),
      ),
      objectsOf(d['items']).map(ClanLedgerItem.fromJson).toList(),
      textOf(d['next_cursor']),
    );
  }

  Future<void> donateClan(String id, int amount, {String note = ''}) => _clan(
    'POST',
    '/clan/$id/donate',
    body: {
      'amount': amount,
      'note': note,
      'idempotency_key': '${DateTime.now().microsecondsSinceEpoch}-$id-$amount',
    },
  );

  Future<void> spendClanWallet(String id, int amount, {required String note}) =>
      _clan(
        'POST',
        '/clan/$id/wallet/spend',
        body: {
          'amount': amount,
          'note': note,
          'idempotency_key':
              '${DateTime.now().microsecondsSinceEpoch}-$id-spend',
        },
      );

  Future<void> buyClanSlots(String id, int amount) =>
      _clan('POST', '/clan/$id/member-slots', body: {'amount': amount});

  Future<List<ClanActivity>> clanActivity(String id) async {
    final d = await _clan('GET', '/clan/$id/activity', query: {'limit': '30'});
    return objectsOf(d['items']).map(ClanActivity.fromJson).toList();
  }

  Future<(List<ClanNotification>, int)> clanNotifications() async {
    final d = await _clan('GET', '/clan/notifications', query: {'limit': '30'});
    return (
      objectsOf(d['items']).map(ClanNotification.fromJson).toList(),
      intOf(d['unread']),
    );
  }

  Future<void> markClanNotificationsRead() =>
      _clan('POST', '/clan/notifications/read');
}
