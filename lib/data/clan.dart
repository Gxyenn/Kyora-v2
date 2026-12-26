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
      maxMembers = intOf(j['max_members']);
  final String id, name, tag, description, logoUrl, membershipType;
  final int level, minLevel, memberCount, maxMembers;
}

class ClanMember {
  ClanMember.fromJson(Json j)
    : userId = textOf(j['user_id']),
      role = textOf(j['role'], 'member'),
      name = textOf(j['username'], textOf(j['name'], 'Pengguna')),
      avatarUrl = textOf(j['avatar_url']),
      avatarFrame = textOf(j['avatar_frame']),
      level = intOf(j['level']) < 1 ? 1 : intOf(j['level']);
  final String userId, role, name, avatarUrl, avatarFrame;
  final int level;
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

  Future<ClanPage<Clan>> clans({String search = '', String cursor = ''}) async {
    final data = await _clan(
      'GET',
      '/clan/list',
      query: {
        'limit': '20',
        'sort': 'new',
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
