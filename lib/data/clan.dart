import 'cache_swr.dart';
import 'cloud_api.dart';
import 'lencana_pengguna.dart';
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
      warnaHex = textOf(j['equipped_color_hex']),
      nameReviewStatus = textOf(j['name_review_status'], 'none'),
      tagReviewStatus = textOf(j['tag_review_status'], 'none'),
      nameChangedAt = textOf(j['name_changed_at']),
      tagChangedAt = textOf(j['tag_changed_at']),
      nameCooldownUntil = textOf(j['name_cooldown_until']),
      tagCooldownUntil = textOf(j['tag_cooldown_until']),
      bannerUrl = textOf(j['banner_url']),
      bulletinText = textOf(j['bulletin_text']),
      bulletinPinned = j['bulletin_pinned'] == true,
      bulletinUpdatedBy = textOf(j['bulletin_updated_by']),
      joinPolicy = textOf(j['join_policy'], switch (textOf(
        j['membership_type'],
        'public',
      )) {
        'approval' => 'approval',
        'invite_only' => 'invite',
        _ => 'open',
      }),
      totalXp = intOf(j['total_xp']),
      unlockAll = j['unlock_all'] == true,
      badgeLevel = intOf(j['badge_level']),
      extraMemberSlots = intOf(j['extra_member_slots']),
      dailyTargetPct = intOf(j['daily_target_pct']),
      ownerId = textOf(j['owner_id']);
  final String id,
      name,
      tag,
      description,
      logoUrl,
      membershipType,
      emblem,
      warnaHex;

  /// Status review + cooldown ganti nama/tag (cerminan `ClanSummary` Kotlin;
  /// kosong bila server mengirim null).
  final String nameReviewStatus, tagReviewStatus;
  final String nameChangedAt, tagChangedAt;
  final String nameCooldownUntil, tagCooldownUntil;
  final int level, minLevel, memberCount, maxMembers;

  /// Cover hero, pengumuman, kebijakan gabung & XP total (`ClanSummary` Kotlin).
  final String bannerUrl, bulletinText, joinPolicy;
  final int totalXp, badgeLevel;
  final bool unlockAll;

  /// Pengumuman disematkan & ID pengubah terakhirnya.
  final bool bulletinPinned;
  final String bulletinUpdatedBy;

  /// Slot dibeli, target donasi harian & pemilik (`ClanSummary` Kotlin).
  final int extraMemberSlots, dailyTargetPct;
  final String ownerId;

  /// Level untuk tampilan badge (pilihan clan terbuka-semua, atau level asli).
  int get levelBadge => badgeLevel > 0 ? badgeLevel : level;
}

/// Biaya ganti nama/tag clan dari kas clan (Kyrstal), sama dengan Kotlin.
const biayaGantiIdentitasClan = 10000;

/// Hasil cek ketersediaan nama/tag (`ClanIdentityCheck` Kotlin).
class ClanIdentityCheck {
  ClanIdentityCheck.fromJson(Json j)
    : nameAvailable = j['name_available'] != false,
      tagAvailable = j['tag_available'] != false,
      nameReason = textOf(j['name_reason']),
      tagReason = textOf(j['tag_reason']);
  final bool nameAvailable, tagAvailable;

  /// Alasan tidak tersedia dari server; kosong bila tersedia/tidak dikirim.
  final String nameReason, tagReason;
}

/// Satu riwayat ganti nama/tag (`ClanIdentityReview` Kotlin).
class ClanIdentityReview {
  ClanIdentityReview.fromJson(Json j)
    : id = textOf(j['id']),
      kind = textOf(j['kind']),
      oldValue = textOf(j['old_value']),
      newValue = textOf(j['new_value']),
      status = textOf(j['status']),
      costKyrstal = intOf(j['cost_kyrstal']),
      createdAt = textOf(j['created_at']);
  final String id, kind, oldValue, newValue, status, createdAt;
  final int costKyrstal;
}

/// Sisa hari cooldown dari timestamp ISO (cerminan `sisaHari` Kotlin:
/// dibulatkan ke atas, 0 bila kosong/tidak valid/sudah lewat).
int sisaHariCooldown(String? iso, {DateTime? sekarang}) {
  if (iso == null || iso.trim().isEmpty) return 0;
  final sampai = DateTime.tryParse(iso);
  if (sampai == null) return 0;
  final diff = sampai.difference(sekarang ?? DateTime.now());
  if (diff <= Duration.zero) return 0;
  return (diff.inMilliseconds / Duration.millisecondsPerDay).ceil();
}

/// Masalah yang memblokir simpan identitas, urutan prioritas persis Kotlin:
/// cooldown nama, cooldown tag, nama tidak tersedia, tag tidak tersedia.
String? masalahIdentitasClan({
  required bool ubahNama,
  required bool ubahTag,
  required int cooldownNama,
  required int cooldownTag,
  ClanIdentityCheck? cek,
}) {
  if (ubahNama && cooldownNama > 0) {
    return 'Nama bisa diganti lagi $cooldownNama hari lagi.';
  }
  if (ubahTag && cooldownTag > 0) {
    return 'Tag bisa diganti lagi $cooldownTag hari lagi.';
  }
  if (ubahNama && cek != null && !cek.nameAvailable) {
    return cek.nameReason.isEmpty ? 'Nama tidak tersedia.' : cek.nameReason;
  }
  if (ubahTag && cek != null && !cek.tagAvailable) {
    return cek.tagReason.isEmpty ? 'Tag tidak tersedia.' : cek.tagReason;
  }
  return null;
}

/// Izin belanja kas clan: hanya pemegang `manage_wallet` (Leader).
bool bolehBelanjaKasClan(Set<String> permissions) =>
    permissions.contains('manage_wallet');

class ClanMember {
  ClanMember.fromJson(Json j)
    : userId = textOf(j['user_id']),
      role = textOf(j['role'], 'member'),
      name = textOf(j['name'], textOf(j['username'], 'Pengguna')),
      username = textOf(j['username']),
      joinedAt = textOf(j['joined_at']),
      online = j['online'] == true,
      publicId = textOf(j['public_id']) == 'null' ? '' : textOf(j['public_id']),
      bio = textOf(j['bio']),
      avatarUrl = textOf(j['avatar_url']),
      avatarFrame = textOf(j['avatar_frame']),
      level = intOf(j['level']) < 1 ? 1 : intOf(j['level']),
      userRole = textOf(j['role_global'], 'member'),
      tag = textOf(j['tag']),
      isDeveloper = j['is_developer'] == true,
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      premium = j['premium_aktif'] == true,
      premiumStyle = textOf(j['premium_tag_style']),
      levelRank = intOf(j['leader_level_rank']),
      donorRank = intOf(j['leader_donor_rank']),
      giveawayRank = intOf(j['leader_giveaway_rank']);
  final String userId, role, name, avatarUrl, avatarFrame;

  /// Username, tanggal gabung, status online, ID publik & bio (`ClanMemberItem`).
  final String username, joinedAt, publicId, bio, premiumStyle;
  final bool online;
  final int levelRank, donorRank, giveawayRank;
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

/// Clan terakhir yang dimuat per id, supaya daftar anggota (payload-nya
/// tidak membawa tag/warna/emblem clan) tetap bisa men-seed badge anggotanya.
final _clanTerakhir = <String, ({Clan clan, int levelTier})>{};

void _bersihkanClanTerakhir() => _clanTerakhir.clear();

void _ingatClan(Clan clan, {int? levelTier}) {
  if (clan.id.isEmpty) return;
  CacheStatisAkun.daftarkan(_bersihkanClanTerakhir);
  _clanTerakhir.remove(clan.id);
  _clanTerakhir[clan.id] = (
    clan: clan,
    levelTier: levelTier ?? clan.levelBadge,
  );
  while (_clanTerakhir.length > 32) {
    _clanTerakhir.remove(_clanTerakhir.keys.first);
  }
}

/// Seed badge clan untuk [userIds] dari data clan yang sudah dimuat
/// (seeding manual Kotlin di ClanBeranda/ClanScreens): tag, tier dari
/// [level] (bawaan `levelBadge` clan), warna/emblem gacha terpasang, dan
/// clanId supaya badge bisa diketuk. Tanpa ini badge di chat clan kosong
/// selama payload chat tidak membawa field clan anggota lain.
void seedLencanaAnggotaClan(Clan clan, Iterable<String> userIds, {int? level}) {
  if (clan.tag.trim().isEmpty) return;
  final lencana = (
    tag: clan.tag.trim(),
    tier: kodeTierClanDariLevel(level ?? clan.levelBadge),
    warna: clan.warnaHex,
    emblem: clan.emblem,
    clanId: clan.id,
  );
  for (final userId in userIds) {
    catatLencanaClanManual(userId, lencana);
  }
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
    final data = await _clan('GET', '/clan/me');
    final clanJson = objectOf(data['clan']);
    final clan = clanJson.isEmpty ? null : Clan.fromJson(clanJson);
    // Seed badge diri sendiri (persis `getMyClan` Kotlin) dari
    // membership.user_id, supaya badge chat tidak kosong sebelum payload
    // lain menyebut field clan pengguna.
    final userId = textOf(objectOf(data['membership'])['user_id']);
    if (clan == null) {
      if (userId.isNotEmpty) catatLencanaClanManual(userId, null);
    } else {
      _ingatClan(clan);
      if (userId.isNotEmpty) seedLencanaAnggotaClan(clan, [userId]);
    }
    return clan;
  }

  /// Status clan saya lengkap (`getMyClan`/`ClanMeData` Kotlin): clan,
  /// role, izin, pemilik, dan jumlah permintaan menunggu.
  Future<ClanMe> myClanMe() async {
    final data = await _clan('GET', '/clan/me');
    final me = ClanMe.fromJson(data);
    final clan = me.clan;
    if (clan != null) {
      _ingatClan(clan);
      if (me.userId.isNotEmpty) seedLencanaAnggotaClan(clan, [me.userId]);
    } else if (me.userId.isNotEmpty) {
      catatLencanaClanManual(me.userId, null);
    }
    return me;
  }

  /// Konfigurasi clan (`getConfig`/`ClanConfig` Kotlin) dengan bawaan
  /// yang sama bila field tidak dikirim server.
  Future<ClanConfigData> clanConfig() async =>
      ClanConfigData.fromJson(await _clan('GET', '/clan/config'));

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
    final items = objectsOf(data['items']).map(Clan.fromJson).toList();
    items.forEach(_ingatClan);
    return ClanPage(items, textOf(data['next_cursor']));
  }

  Future<ClanView> clanDetail(String id) async {
    final data = await _clan('GET', '/clan/$id');
    final viewer = objectOf(data['viewer']);
    final clan = Clan.fromJson(objectOf(data['clan']));
    _ingatClan(clan);
    return ClanView(
      clan,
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
      query: {
        'limit': cursor.isEmpty ? '50' : '30',
        if (cursor.isNotEmpty) 'cursor': cursor,
      },
    );
    final items = objectsOf(data['items']).map(ClanMember.fromJson).toList();
    // Seed badge semua anggota dari clan yang sudah dimuat (detail/profil/
    // clan sendiri biasanya dimuat sebelum daftar anggota).
    final dikenal = _clanTerakhir[id];
    if (dikenal != null) {
      seedLencanaAnggotaClan(
        dikenal.clan,
        items.map((m) => m.userId),
        level: dikenal.levelTier,
      );
    }
    return ClanPage(items, textOf(data['next_cursor']));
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
    int minLevel = 1,
  }) async {
    final data = await _clan(
      'POST',
      '/clan',
      body: {
        'min_level': minLevel.clamp(1, 99999),
        'name': name,
        'tag': tag,
        'description': description,
        'membership_type': membershipType,
      },
    );
    final clan = Clan.fromJson(objectOf(data['clan']));
    _ingatClan(clan);
    return clan;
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
  const ClanEntry(
    this.id,
    this.name,
    this.avatarUrl, [
    this.note = '',
    this.username = '',
    this.createdAt = '',
    this.clanTag = '',
    this.inviterName = '',
    this.requesterName = '',
    this.targetAvatar = '',
    this.frame = '',
  ]);
  final String id, name, avatarUrl, note;

  /// Field tampilan persis Kotlin: username & waktu permintaan gabung,
  /// tag + pengundang undangan masuk, pengaju permintaan kick.
  final String username, createdAt, clanTag, inviterName, requesterName;
  final String targetAvatar;

  /// Kode bingkai avatar, pembawa warna nama (`nc=…`).
  final String frame;
}

/// Status clan saya (`ClanMeData` Kotlin).
class ClanMe {
  ClanMe.fromJson(Json j)
    : clan = objectOf(j['clan']).isEmpty
          ? null
          : Clan.fromJson(objectOf(j['clan'])),
      role = textOf(objectOf(j['membership'])['role']),
      userId = textOf(objectOf(j['membership'])['user_id']),
      isOwner = objectOf(j['membership'])['is_owner'] == true,
      pendingRequestsCount = intOf(j['pending_requests_count']),
      permissions = {
        if (j['permissions'] case final List<dynamic> list)
          for (final p in list) '$p',
      };
  const ClanMe({
    this.clan,
    this.role = '',
    this.userId = '',
    this.isOwner = false,
    this.pendingRequestsCount = 0,
    this.permissions = const {},
  });
  final Clan? clan;
  final String role, userId;
  final bool isOwner;
  final int pendingRequestsCount;
  final Set<String> permissions;
}

/// Konfigurasi clan (`ClanConfig` Kotlin).
class ClanConfigData {
  ClanConfigData.fromJson(Json j)
    : createCostKyrstal = intOf(j['create_cost_kyrstal'], 1000),
      createMinLevel = intOf(j['create_min_level'], 20),
      memberSlotPrice = intOf(j['member_slot_price'], 5000),
      memberSlotMaxExtra = intOf(j['member_slot_max_extra'], 1000),
      leaderSlots = intOf(j['leader_slots'], 1);
  const ClanConfigData({
    this.createCostKyrstal = 1000,
    this.createMinLevel = 20,
    this.memberSlotPrice = 5000,
    this.memberSlotMaxExtra = 1000,
    this.leaderSlots = 1,
  });
  final int createCostKyrstal, createMinLevel;
  final int memberSlotPrice, memberSlotMaxExtra, leaderSlots;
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
        textOf(j['name'], textOf(j['username'], 'Pengguna')),
        textOf(j['avatar_url']),
        textOf(j['message']),
        textOf(j['username']),
        textOf(j['created_at']),
        '',
        '',
        '',
        '',
        textOf(j['avatar_frame']),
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
        '',
        '',
        textOf(j['created_at']),
        '',
        '',
        textOf(j['requester_name']),
        textOf(j['target_avatar']),
        textOf(j['target_avatar_frame']),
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
        textOf(j['name'], textOf(j['username'], 'Pengguna')),
        textOf(j['avatar_url']),
        '',
        textOf(j['username']),
        '',
        '',
        '',
        '',
        '',
        textOf(j['avatar_frame']),
      ),
  ];

  Future<void> inviteToClan(String id, String userId) =>
      _clan('POST', '/clan/$id/invite', body: {'user_id': userId});

  Future<List<ClanEntry>> myClanInvites() async => [
    for (final j in await _items('/clan/invites/me'))
      ClanEntry(
        textOf(j['id']),
        textOf(objectOf(j['clan'])['name'], textOf(j['clan_name'], 'Clan')),
        textOf(objectOf(j['clan'])['logo_url']),
        textOf(j['clan_id']),
        '',
        textOf(j['created_at']),
        textOf(objectOf(j['clan'])['tag'], textOf(j['clan_tag'])),
        textOf(j['inviter_name']),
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

  /// Cek ketersediaan nama/tag secara live (`checkIdentity` Kotlin).
  /// Nilai kosong berarti sisi itu tidak diubah.
  Future<ClanIdentityCheck> checkClanIdentity({
    String? clanId,
    required String name,
    required String tag,
  }) async => ClanIdentityCheck.fromJson(
    await _clan(
      'GET',
      '/clan/identity/check',
      query: {
        'name': name,
        'tag': tag,
        if (clanId != null && clanId.isNotEmpty) 'clan_id': clanId,
      },
    ),
  );

  /// Ganti nama/tag berbayar dari kas clan (`changeIdentity` Kotlin):
  /// POST identity, lalu muat ulang clan. Hanya field yang diubah dikirim.
  Future<Clan> changeClanIdentity(
    String id, {
    String? name,
    String? tag,
  }) async {
    await _clan(
      'POST',
      '/clan/$id/identity',
      body: {'name': ?name, 'tag': ?tag},
    );
    final data = await _clan('GET', '/clan/$id');
    return Clan.fromJson(objectOf(data['clan']));
  }

  /// Riwayat ganti nama/tag (`getIdentityReviews` Kotlin).
  Future<List<ClanIdentityReview>> clanIdentityReviews(String id) async => [
    for (final j in await _items('/clan/$id/identity/reviews'))
      ClanIdentityReview.fromJson(j),
  ];

  /// PATCH profil clan TANPA nama/tag: deskripsi, cara bergabung, level
  /// minimal. Nama/tag wajib lewat [changeClanIdentity] yang berbayar.
  Future<void> updateClanProfile(
    String id, {
    String? description,
    String? membershipType,
    int? minLevel,
  }) => _clan(
    'PATCH',
    '/clan/$id',
    body: {
      'description': ?description,
      'membership_type': ?membershipType,
      'min_level': ?minLevel,
    },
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

  bool get isSticker => body.trim().startsWith('#stk ');
  bool get isPhoto => body.trim().startsWith('#imgs ');

  /// Teks tampil: keterangan foto, atau isi pesan biasa (stiker kosong).
  /// Sama dengan `caption` ClanChatMsg Kotlin.
  String get caption {
    final t = body.trim();
    if (isPhoto) return t.split('\n').skip(1).join('\n').trim();
    if (isSticker) return '';
    return t;
  }

  /// Hanya pengirim yang bisa mengedit, dan stiker tidak bisa (server menolak).
  bool canEditBy(String? meId) =>
      meId != null && meId.isNotEmpty && userId == meId && !isSticker;

  /// Badan pesan sesudah edit: header foto dipertahankan, hanya keterangan
  /// yang berubah — persis perilaku PATCH server/Kotlin.
  String editedBody(String text) =>
      isPhoto ? '${body.trim().split('\n').first}\n$text' : text;

  ClanChatMessage copyWith({String? body, bool? edited}) =>
      ClanChatMessage.fromJson({
        'id': id,
        'user_id': userId,
        'name': name,
        'avatar_url': avatarUrl,
        'avatar_frame': avatarFrame,
        'role': role,
        'body': body ?? this.body,
        'public_id': publicId,
        'user_role': userRole,
        'user_tag': userTag,
        'is_developer': isDeveloper,
        'dev_tag_style': devTagStyle,
        'admin_tag_style': adminTagStyle,
        'online': online,
        'reply_id': replyId,
        'reply_name': replyName,
        'reply_preview': replyPreview,
        'reply_is_foto': replyIsPhoto,
        'edited': edited ?? this.edited,
        'created_at': createdAt,
      });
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
  final Map<String, num> rates;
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
      createdAt = textOf(j['created_at']),
      category = textOf(j['category'], 'umum');
  final String id, actionType, actorName, summary, createdAt, category;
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

/// Dua salinan pesan clan yang sama persis — instance lama dipertahankan
/// saat merge SWR.
bool pesanClanSama(ClanChatMessage a, ClanChatMessage b) =>
    a.id == b.id &&
    a.userId == b.userId &&
    a.name == b.name &&
    a.avatarUrl == b.avatarUrl &&
    a.avatarFrame == b.avatarFrame &&
    a.role == b.role &&
    a.body == b.body &&
    a.publicId == b.publicId &&
    a.userRole == b.userRole &&
    a.userTag == b.userTag &&
    a.isDeveloper == b.isDeveloper &&
    a.devTagStyle == b.devTagStyle &&
    a.adminTagStyle == b.adminTagStyle &&
    a.online == b.online &&
    a.replyId == b.replyId &&
    a.replyName == b.replyName &&
    a.replyPreview == b.replyPreview &&
    a.replyIsPhoto == b.replyIsPhoto &&
    a.edited == b.edited &&
    a.createdAt == b.createdAt;

extension ClanChatApi on CloudApi {
  /// Salinan cache halaman pertama chat clan (cache-first), `null` bila
  /// belum pernah dimuat di ruang akun ini.
  ClanChatPage? cacheClanChatPage(String id) {
    final memori = cacheClanChat.ambil(id) as ClanChatPage?;
    if (memori != null) return memori;
    final isi = cacheDisk.baca('c:$id');
    if (isi is! Map) return null;
    // Chat clan reset tiap 1 hari: salinan lama tidak ditampilkan lagi.
    final batas = DateTime.now().subtract(const Duration(hours: 24));
    final pesan = objectsOf(isi['items']).where((r) {
      final waktu = DateTime.tryParse(textOf(r['created_at']));
      return waktu == null || waktu.isAfter(batas);
    });
    return ClanChatPage(
      pesan.map(ClanChatMessage.fromJson).toList(),
      textOf(isi['next_cursor']),
      0,
    );
  }

  Future<ClanChatPage> clanChat(
    String id, {
    String cursor = '',
    String after = '',
  }) async {
    final uid = cacheUid;
    final generasi = cacheGenerasi;
    final data = await _clan(
      'GET',
      '/clan/$id/chat',
      query: {
        'limit': '30',
        if (cursor.isNotEmpty) 'cursor': cursor,
        if (after.isNotEmpty) 'after': after,
      },
    );
    final segar = ClanChatPage(
      objectsOf(
        data['items'],
      ).map(ClanChatMessage.fromJson).where((m) => m.id.isNotEmpty).toList(),
      textOf(data['next_cursor']),
      intOf(data['online_count']),
    );
    // Hanya halaman pertama yang di-cache/digabung; halaman cursor adalah
    // jendela lain dan tidak boleh menimpa cache halaman pertama.
    if (cursor.isNotEmpty || after.isNotEmpty) return segar;
    if (!ruangCacheSama(uid, generasi)) return segar;
    final lama = cacheClanChat.intip(id) as ClanChatPage?;
    final gabung = ClanChatPage(
      gabungPerId(
        lama?.items ?? const <ClanChatMessage>[],
        segar.items,
        id: (m) => m.id,
        sama: pesanClanSama,
      ),
      segar.nextCursor,
      segar.onlineCount,
    );
    cacheClanChat.simpan(id, gabung);
    cacheDisk.tulis('c:$id', {
      'items': objectsOf(data['items']),
      'next_cursor': data['next_cursor'],
    });
    return gabung;
  }

  Future<void> sendClanChat(String id, String body, {String replyId = ''}) =>
      _clan(
        'POST',
        '/clan/$id/chat',
        body: {'body': body, if (replyId.isNotEmpty) 'reply_id': replyId},
      );

  Future<void> editClanChat(String id, String msgId, String body) async {
    await _clan('PATCH', '/clan/$id/chat/$msgId', body: {'body': body});
    cacheClanChat.hapus(id);
    cacheDisk.hapus('c:$id');
  }

  Future<void> deleteClanChat(String id, String msgId) async {
    await _clan('DELETE', '/clan/$id/chat/$msgId');
    cacheClanChat.hapus(id);
    cacheDisk.hapus('c:$id');
  }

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
        for (final e in objectOf(d['rates']).entries) e.key: num.tryParse('${e.value}') ?? 0,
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

  Future<List<ClanActivity>> clanActivity(
    String id, {
    String category = '',
    String query = '',
  }) async {
    final d = await _clan(
      'GET',
      '/clan/$id/activity',
      query: {
        'limit': '30',
        if (category.isNotEmpty) 'category': category,
        if (query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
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

// ---------------------------------------------------------------------------
// Beranda clan: profil/kontributor/mingguan, kontribusi, laporan donasi,
// aktivitas berfilter, dan aturan murni (validasi buat clan & donasi).
// Cerminan ClanProfileData/ClanContributor/ClanContributionInfo/
// ClanDonationReport + labelAktivitas/peringkatJabatan Kyora Kotlin.
// ---------------------------------------------------------------------------

class ClanContributor {
  ClanContributor.fromJson(Json j)
    : userId = textOf(j['user_id']),
      name = textOf(j['name'], 'Pengguna'),
      avatarUrl = textOf(j['avatar_url']),
      avatarFrame = textOf(j['avatar_frame']),
      totalXp = intOf(j['total_xp']),
      dailyXp = intOf(j['daily_xp']),
      weeklyXp = intOf(j['weekly_xp']),
      totalDonated = intOf(j['total_donated']),
      dailyDonated = intOf(j['daily_donated']),
      userRole = textOf(j['role_global'], 'member'),
      tag = textOf(j['tag']),
      isDeveloper = j['is_developer'] == true,
      devTagStyle = textOf(j['dev_tag_style']),
      adminTagStyle = textOf(j['admin_tag_style']),
      premium = j['premium_aktif'] == true,
      premiumStyle = textOf(j['premium_tag_style']),
      levelRank = intOf(j['leader_level_rank']),
      donorRank = intOf(j['leader_donor_rank']),
      giveawayRank = intOf(j['leader_giveaway_rank']);
  final String userId, name, avatarUrl, avatarFrame;
  final int totalXp, dailyXp, weeklyXp, totalDonated, dailyDonated;
  final String userRole, tag, devTagStyle, adminTagStyle, premiumStyle;
  final bool isDeveloper, premium;
  final int levelRank, donorRank, giveawayRank;
}

/// Profil beranda clan dari `GET /clan/:id/profile`.
class ClanProfile {
  const ClanProfile({
    required this.clan,
    this.memberCount = 0,
    this.level = 1,
    this.xp = 0,
    this.nextLevelXp = 0,
    this.progress = 0,
    this.walletBalance = 0,
    this.topContributors = const [],
    this.badgeTier = 'bulat',
    this.nextBadgeLevel,
    this.weeklyXp = 0,
    this.weeklyRank,
  });

  ClanProfile.fromJson(Json j)
    : clan = Clan.fromJson(objectOf(j['clan'])),
      memberCount = intOf(
        j['member_count'],
        intOf(objectOf(j['clan'])['member_count']),
      ),
      level = intOf(objectOf(j['progression'])['level'], 1) < 1
          ? 1
          : intOf(objectOf(j['progression'])['level'], 1),
      xp = intOf(objectOf(j['progression'])['xp']),
      nextLevelXp = intOf(objectOf(j['progression'])['next_level_xp']),
      progress =
          (double.tryParse('${objectOf(j['progression'])['progress']}') ?? 0)
              .clamp(0.0, 1.0),
      walletBalance = intOf(objectOf(j['wallet'])['balance']),
      topContributors = objectsOf(
        j['top_contributors'],
      ).map(ClanContributor.fromJson).toList(),
      badgeTier = textOf(j['badge_tier'], 'bulat'),
      nextBadgeLevel = j['next_badge_level'] == null
          ? null
          : intOf(j['next_badge_level']),
      weeklyXp = intOf(j['weekly_xp']),
      weeklyRank = j['weekly_rank'] == null ? null : intOf(j['weekly_rank']);
  final Clan clan;
  final int memberCount, level, xp, nextLevelXp, walletBalance;
  final double progress;
  final List<ClanContributor> topContributors;
  final String badgeTier;
  final int? nextBadgeLevel, weeklyRank;
  final int weeklyXp;
}

/// XP kontribusi satu anggota (`ClanContributionInfo` Kotlin).
class ClanContribution {
  ClanContribution.fromJson(Json j)
    : totalXp = intOf(j['total_xp']),
      weeklyXp = intOf(j['weekly_xp']),
      dailyXp = intOf(j['daily_xp']),
      totalDonated = intOf(j['total_donated']);
  const ClanContribution({
    this.totalXp = 0,
    this.weeklyXp = 0,
    this.dailyXp = 0,
    this.totalDonated = 0,
  });
  final int totalXp, weeklyXp, dailyXp, totalDonated;
}

/// Satu baris laporan donasi anggota (`ClanDonationRow` Kotlin).
class ClanDonationRow {
  ClanDonationRow.fromJson(Json j)
    : userId = textOf(j['user_id']),
      name = textOf(j['name'], 'Pengguna'),
      username = textOf(j['username']),
      avatarUrl = textOf(j['avatar_url']),
      role = textOf(j['role'], 'member'),
      grade = intOf(j['grade']),
      todayDonated = intOf(j['today_donated']),
      weekDonated = intOf(j['week_donated']),
      totalDonated = intOf(j['total_donated']),
      targetKyrstal = intOf(j['target_kyrstal']),
      targetMet = j['target_met'] != false;
  final String userId, name, username, avatarUrl, role;
  final int grade, todayDonated, weekDonated, totalDonated, targetKyrstal;
  final bool targetMet;
}

class ClanDonationReport {
  const ClanDonationReport(this.dailyTargetPct, this.items);
  final int dailyTargetPct;
  final List<ClanDonationRow> items;
  ClanDonationRow? untuk(String userId) {
    for (final r in items) {
      if (r.userId == userId) return r;
    }
    return null;
  }
}

extension ClanBerandaApi on CloudApi {
  Future<ClanProfile> clanProfile(String id) async {
    final profil = ClanProfile.fromJson(
      await _clan('GET', '/clan/$id/profile'),
    );
    // Tier dari level progresi, kecuali clan terbuka-semua yang memilih
    // tampilan badge sendiri (persis seeding ClanBeranda Kotlin).
    final levelTier = profil.clan.unlockAll
        ? profil.clan.levelBadge
        : profil.level;
    _ingatClan(profil.clan, levelTier: levelTier);
    seedLencanaAnggotaClan(
      profil.clan,
      profil.topContributors.map((k) => k.userId),
      level: levelTier,
    );
    return profil;
  }

  /// Kontribusi XP per anggota: userId → info (`getContributionsInfo`).
  Future<Map<String, ClanContribution>> clanKontribusiAnggota(String id) async {
    final d = await _clan(
      'GET',
      '/clan/$id/contributions',
      query: {'limit': '50'},
    );
    return {
      for (final j in objectsOf(d['items']))
        textOf(j['user_id']): ClanContribution.fromJson(j),
    };
  }

  /// Laporan donasi anggota (`getDonations` Kotlin, `GET /clan/:id/donations`).
  Future<ClanDonationReport> clanDonations(
    String id, {
    String filter = '',
  }) async {
    final d = await _clan(
      'GET',
      '/clan/$id/donations',
      query: {if (filter.isNotEmpty) 'filter': filter},
    );
    return ClanDonationReport(
      intOf(d['daily_target_pct']),
      objectsOf(d['items']).map(ClanDonationRow.fromJson).toList(),
    );
  }
}

/// Peringkat jabatan clan (`peringkatJabatan` Kotlin).
int peringkatJabatanClan(String? role) => switch (role?.toLowerCase()) {
  'leader' => 50,
  'vice' => 40,
  'admiral' => 30,
  'officer' => 20,
  'member' => 10,
  _ => 0,
};

/// Label peran clan (`labelRoleClan` Kotlin).
String labelRoleClan(String? role) => switch (role?.toLowerCase()) {
  'leader' => 'Leader',
  'vice' => 'Vice Leader',
  'admiral' => 'Admiral',
  'officer' => 'Officer',
  _ => 'Member',
};

/// Urutan anggota beranda: jabatan → XP minggu → total XP → tanggal gabung.
/// Status online hanya penanda titik hijau, bukan kunci urutan (Kotlin).
List<ClanMember> urutAnggotaClan(
  List<ClanMember> anggota,
  Map<String, ClanContribution> kontribusi,
) {
  final urut = [...anggota];
  urut.sort((a, b) {
    var c = peringkatJabatanClan(
      b.role,
    ).compareTo(peringkatJabatanClan(a.role));
    if (c != 0) return c;
    c = (kontribusi[b.userId]?.weeklyXp ?? 0).compareTo(
      kontribusi[a.userId]?.weeklyXp ?? 0,
    );
    if (c != 0) return c;
    c = (kontribusi[b.userId]?.totalXp ?? 0).compareTo(
      kontribusi[a.userId]?.totalXp ?? 0,
    );
    if (c != 0) return c;
    return a.joinedAt.compareTo(b.joinedAt);
  });
  return urut;
}

/// Kategori filter aktivitas (`ActivityLogPanel` Kotlin): kode → label.
const kategoriAktivitasClan = <(String, String)>[
  ('', 'Semua'),
  ('ekonomi', 'Ekonomi'),
  ('member', 'Member'),
  ('pengaturan', 'Pengaturan'),
];

/// Label Indonesia tipe aktivitas (`labelAktivitas` Kotlin).
String labelAktivitasClan(String actionType) => switch (actionType) {
  'clan_created' => 'DIBUAT',
  'member_joined' => 'GABUNG',
  'member_left' => 'KELUAR',
  'member_kicked' => 'DIKELUARKAN',
  'role_changed' => 'ROLE',
  'leader_transferred' => 'PINDAH LEADER',
  'identity_changed' => 'IDENTITAS',
  'tag_changed' => 'TAG',
  'announcement_posted' ||
  'announcement_pinned' ||
  'announcement_unpinned' ||
  'bulletin_updated' => 'PENGUMUMAN',
  'request_created' => 'MINTA JOIN',
  'request_approved' => 'DITERIMA',
  'request_rejected' => 'DITOLAK',
  'recruitment_changed' => 'REKRUTMEN',
  'wallet_donation' => 'DONASI',
  'wallet_spend' => 'PENGELUARAN',
  'level_up' => 'NAIK LEVEL',
  'cosmetic_bought' => 'KOSMETIK',
  'season_reward' => 'HADIAH SEASON',
  'chat_muted' => 'MODERASI',
  _ => actionType.toUpperCase().replaceAll('_', ' '),
};

/// Saring aktivitas di klien (kategori + kata kunci pelaku/ringkasan/label).
List<ClanActivity> saringAktivitasClan(
  List<ClanActivity> items, {
  String kategori = '',
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  return [
    for (final a in items)
      if ((kategori.isEmpty || a.category == kategori) &&
          (q.isEmpty ||
              a.actorName.toLowerCase().contains(q) ||
              a.summary.toLowerCase().contains(q) ||
              labelAktivitasClan(a.actionType).toLowerCase().contains(q)))
        a,
  ];
}

/// Nama tingkat badge dari level (`namaTingkatLevelClan` Kotlin, style/50 lv).
String namaTingkatClanDariLevel(int level) {
  const nama = [
    'Dasar',
    'Perisai',
    'Bintang',
    'Kristal',
    'Imperial',
    'Safir',
    'Zamrud',
    'Rubi',
    'Topaz',
    'Opal',
    'Kobalt',
    'Giok',
    'Amber',
    'Obsidian',
    'Aurora',
    'Nova',
    'Galaksi',
    'Petir',
    'Fajar',
    'Abadi',
  ];
  final i = ((level < 1 ? 1 : level) ~/ 50).clamp(0, nama.length - 1);
  return nama[i];
}

/// 411442 → "411,4K", 6581170 → "6,6M" (`ringkasAngka` Kotlin).
String ringkasAngkaClan(int n) {
  String satu(double v, String akhir) =>
      '${v.toStringAsFixed(1).replaceAll('.', ',')}$akhir';
  if (n >= 1000000) return satu(n / 1000000, 'M');
  if (n >= 10000) return satu(n / 1000, 'K');
  return '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
}

/// Saringan kolom tag buat clan: huruf/angka saja, huruf besar, maks 5.
String saringTagClan(String input) => input
    .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
    .toUpperCase()
    .substring(
      0,
      input.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length.clamp(0, 5),
    );

/// Validasi buat clan persis `CreateClanDialog` Kotlin; `null` = sah.
/// Nama 3–24, tag 2–5, deskripsi maks 300, min_level 1–99999.
String? validasiBuatClan({
  required String name,
  required String tag,
  required String description,
  required int minLevel,
}) {
  if (name.trim().length < 3 || name.trim().length > 24) {
    return 'Nama clan harus 3–24 karakter.';
  }
  if (tag.trim().length < 2 || tag.trim().length > 5) {
    return 'Tag harus 2–5 huruf/angka.';
  }
  if (description.length > 300) return 'Deskripsi maksimal 300 karakter.';
  if (minLevel < 1 || minLevel > 99999) {
    return 'Syarat level minimal harus 1–99999.';
  }
  return null;
}

/// Aturan donasi persis `DonasiDialog` Kotlin: >0, maks 12 digit, saldo cukup
/// (kecuali tak terbatas), pratinjau 1 Kyrstal = 10 XP.
bool donasiClanKurang(int jumlah, int? saldo, {bool takTerbatas = false}) =>
    saldo != null && !takTerbatas && jumlah > saldo;

bool donasiClanSah(int jumlah, int? saldo, {bool takTerbatas = false}) =>
    jumlah > 0 && !donasiClanKurang(jumlah, saldo, takTerbatas: takTerbatas);

int xpDonasiClan(int jumlah) => jumlah * 10;

/// Saringan kolom jumlah donasi: digit saja, maks 12.
String saringJumlahDonasiClan(String input) {
  final digit = input.replaceAll(RegExp(r'\D'), '');
  return digit.length <= 12 ? digit : digit.substring(0, 12);
}

/// Urutan daftar clan persis `ClanBerandaTab` Kotlin: filter Anggota =
/// anggota lalu level; Baru = urutan server; selain itu level lalu total XP.
List<Clan> urutDaftarClan(List<Clan> items, String filter) {
  final urut = [...items];
  switch (filter) {
    case 'members':
      urut.sort((a, b) {
        final c = b.memberCount.compareTo(a.memberCount);
        return c != 0 ? c : b.level.compareTo(a.level);
      });
    case 'new':
      break;
    default:
      urut.sort((a, b) {
        final c = b.level.compareTo(a.level);
        return c != 0 ? c : b.totalXp.compareTo(a.totalXp);
      });
  }
  return urut;
}

/// Kapasitas anggota dari level (`kapasitasAnggotaClan` Kotlin).
int kapasitasAnggotaClan(int level) => 10 + (level.clamp(1, 1000) ~/ 5);

/// Kuota jabatan clan tetap, tidak naik mengikuti level: Leader 1,
/// Vice Leader 10, Admiral 15, Officer 20. Sama dengan
/// `kyora_clan_role_quota` di SQL; parameter level dipertahankan supaya
/// pemanggil lama tidak berubah.
int kuotaOfficerClan(int _) => 20;
int kuotaViceClan(int _) => 10;
int kuotaAdmiralClan(int _) => 15;

/// Slot Leader per clan: hanya 1, yaitu Pemilik. Leader berpindah lewat
/// transfer kepemimpinan, bukan diangkat sebagai Leader tambahan.
const slotLeaderClan = 1;

/// Role yang boleh diberikan: di bawah pelaku. Leader tidak pernah
/// diberikan lewat ganti role karena slotnya hanya untuk Pemilik.
List<String> roleBisaDiberikanClan(String? roleSaya) => [
  for (final r in const ['member', 'officer', 'admiral', 'vice'])
    if (peringkatJabatanClan(roleSaya) > peringkatJabatanClan(r)) r,
];

/// Grade personal dari total donasi Kyrstal, sama dengan
/// `kyora_clan_grade_for_donation`: grade n butuh 50·n² kumulatif,
/// maksimal 30 (XXX).
int gradeClanDariDonasi(int totalDonated) {
  var grade = 0;
  while (grade < 30 && totalDonated >= 50 * (grade + 1) * (grade + 1)) {
    grade++;
  }
  return grade;
}

/// Angka romawi grade 0–30 untuk label "Grade XIX".
String romawiGradeClan(int grade) {
  const puluhan = ['', 'X', 'XX', 'XXX'];
  const satuan = ['', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX'];
  final g = grade.clamp(0, 30);
  return g == 0 ? '0' : '${puluhan[g ~/ 10]}${satuan[g % 10]}';
}

/// Tab Kelola Clan mengikuti izin (`KelolaClanTab` Kotlin), urutan tetap:
/// Badge, Aktivitas, Profil, Join, Persetujuan, Role, Slot, Tinjauan,
/// Undang, Blacklist, Lainnya.
List<(String, String)> tabKelolaClan({
  required Set<String> permissions,
  required String role,
}) => [
  ('badge', 'Badge'),
  ('aktivitas', 'Aktivitas'),
  if (permissions.contains('edit_clan')) ('profil', 'Profil'),
  if (permissions.contains('edit_clan') ||
      permissions.contains('edit_settings'))
    ('join', 'Join'),
  if (permissions.contains('review_requests')) ('persetujuan', 'Persetujuan'),
  if (permissions.contains('change_role')) ('role', 'Role'),
  if (permissions.contains('manage_wallet')) ('slot', 'Slot'),
  if (role == 'leader') ('tinjauan', 'Tinjauan'),
  if (permissions.contains('invite_member')) ('undang', 'Undang'),
  if (permissions.contains('kick_member')) ('blacklist', 'Blacklist'),
  ('lainnya', 'Lainnya'),
];

/// "5 jam 12 menit" / "20 menit" dari sisa detik (`teksSisaWaktuKlaim`).
String teksSisaWaktuKlaimClan(int detik) {
  final jam = detik ~/ 3600;
  final menit = ((detik % 3600) + 59) ~/ 60;
  return jam > 0 ? '$jam jam $menit menit' : '${menit < 1 ? 1 : menit} menit';
}

/// Label Indonesia tipe transaksi kas (`labelTxType` Kotlin).
String labelTxTypeClan(String txType) => switch (txType) {
  'donation' => 'Donasi',
  'spend' => 'Pengeluaran',
  'level_up_reward' => 'Bonus Naik Level',
  'season_reward' => 'Hadiah Season',
  'cosmetic_purchase' => 'Beli Kosmetik',
  'gacha_pull' => 'Gacha Emblem',
  'gacha_refund' => 'Refund Duplikat',
  'identity_change' => 'Ganti Identitas',
  _ => txType.isEmpty ? 'Transaksi' : txType,
};
