import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../core/config.dart';
import 'models.dart';

class CloudApi {
  CloudApi({
    http.Client? client,
    String appToken = AppConfig.cloudToken,
    String? baseUrl,
  }) : _client = client ?? http.Client(),
       _appToken = appToken,
       _baseUrl = baseUrl;
  final http.Client _client;
  final String _appToken;
  final String? _baseUrl;
  String? session;
  String? idToken;
  Future<bool> Function()? refreshSession;
  Future<bool>? _refreshing;

  String get _base {
    var v = (_baseUrl ?? AppConfig.cloudBase).trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  Future<Json> call(
    String method,
    String path, {
    Json? body,
    Map<String, String> query = const {},
    bool retry = true,
  }) async {
    if (_base.isEmpty) {
      throw const AppFailure(
        'Alamat server Kyora belum disertakan saat build aplikasi.',
      );
    }
    if (_appToken.isEmpty) {
      throw const AppFailure(
        'Konfigurasi backend belum disertakan saat build aplikasi.',
      );
    }
    try {
      final request = http.Request(
        method,
        Uri.parse(
          '$_base$path',
        ).replace(queryParameters: query.isEmpty ? null : query),
      );
      request.headers.addAll({
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'x-kyora-token': _appToken,
        if (session?.isNotEmpty ?? false) 'x-kyora-session': session!,
        if (idToken?.isNotEmpty ?? false) 'x-google-id-token': idToken!,
      });
      if (method != 'GET') request.body = jsonEncode(body ?? {});
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 25)),
      ).timeout(const Duration(seconds: 25));
      Json result;
      try {
        result = objectOf(jsonDecode(response.body));
      } catch (_) {
        throw const AppFailure('Balasan server belum bisa dibaca. Coba lagi.');
      }
      if (response.statusCode == 401 &&
          path != '/session' &&
          retry &&
          textOf(result['error']) != 'Token tidak valid' &&
          refreshSession != null) {
        _refreshing ??= refreshSession!();
        bool restored;
        try {
          restored = await _refreshing!;
        } finally {
          _refreshing = null;
        }
        if (restored) {
          return await call(
            method,
            path,
            body: body,
            query: query,
            retry: false,
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        // Penolakan chat (jeda, mute, kata kasar) berisi alasan yang perlu
        // dibaca pengguna. Pesan lain dari server tidak diteruskan.
        final reason = textOf(result['error']);
        if ((path.startsWith('/global/') ||
                path.startsWith('/inbox/') ||
                path.startsWith('/friends') ||
                path.startsWith('/comments') ||
                path.startsWith('/profile') ||
                path.startsWith('/clan') ||
                path == '/feedback') &&
            const [400, 403, 409, 429].contains(response.statusCode) &&
            reason.isNotEmpty &&
            reason.length <= 160 &&
            !reason.contains('://')) {
          throw AppFailure(reason, status: response.statusCode);
        }
        // Do not expose arbitrary upstream messages (which can contain URLs/tokens).
        throw AppFailure(switch (response.statusCode) {
          401 => 'Sesi perlu diperbarui. Silakan masuk kembali.',
          403 => 'Akses ditolak. Periksa status akun Kyora kamu.',
          409 =>
            'Perubahan belum bisa disimpan. Coba nama lain atau tunggu jeda perubahan.',
          429 => 'Terlalu banyak permintaan. Tunggu sebentar lalu coba lagi.',
          _ => 'Server belum bisa memproses permintaan. Coba lagi nanti.',
        }, status: response.statusCode);
      }
      return result;
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(
        'Belum bisa terhubung ke akun. Periksa internet lalu coba lagi.',
      );
    }
  }

  Future<String> createSession(String googleToken) async {
    final previous = session;
    idToken = googleToken;
    session = null;
    try {
      final result = await call('POST', '/session', retry: false);
      final token = textOf(objectOf(result['data'])['token']);
      if (token.isEmpty) {
        throw const AppFailure('Sesi tidak terbentuk. Silakan masuk kembali.');
      }
      session = token;
      return token;
    } catch (_) {
      session = previous;
      rethrow;
    }
  }

  Future<UserProfile> me() async {
    final user = UserProfile.fromJson(
      objectOf((await call('GET', '/me'))['data']),
    );
    if (user.id.isEmpty) {
      throw const AppFailure(
        'Profil akun belum tersedia. Silakan masuk kembali.',
      );
    }
    return user;
  }

  Future<UserProfile> saveProfile(Json payload) async => UserProfile.fromJson(
    objectOf((await call('PUT', '/profile', body: payload))['data']),
  );

  /// Unggah media mentah ke `POST /media` (header `X-Jenis` + Content-Type).
  Future<String> uploadMedia(
    Uint8List bytes,
    String mime,
    String jenis, {
    bool retry = true,
  }) async {
    if (_base.isEmpty) {
      throw const AppFailure(
        'Alamat server Kyora belum disertakan saat build aplikasi.',
      );
    }
    if (_appToken.isEmpty) {
      throw const AppFailure(
        'Konfigurasi backend belum disertakan saat build aplikasi.',
      );
    }
    try {
      final request = http.Request('POST', Uri.parse('$_base/media'))
        ..headers.addAll({
          'Accept': 'application/json',
          'Content-Type': mime,
          'x-jenis': jenis,
          'x-kyora-token': _appToken,
          if (session?.isNotEmpty ?? false) 'x-kyora-session': session!,
          if (idToken?.isNotEmpty ?? false) 'x-google-id-token': idToken!,
        })
        ..bodyBytes = bytes;
      final response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 120)),
      ).timeout(const Duration(seconds: 120));
      Json result;
      try {
        result = objectOf(jsonDecode(response.body));
      } catch (_) {
        throw const AppFailure('Balasan server belum bisa dibaca. Coba lagi.');
      }
      if (response.statusCode == 401 &&
          retry &&
          textOf(result['error']) != 'Token tidak valid' &&
          refreshSession != null) {
        _refreshing ??= refreshSession!();
        bool restored;
        try {
          restored = await _refreshing!;
        } finally {
          _refreshing = null;
        }
        if (restored) {
          return await uploadMedia(bytes, mime, jenis, retry: false);
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final reason = textOf(result['error']);
        if (const [400, 403, 413, 429].contains(response.statusCode) &&
            reason.isNotEmpty &&
            reason.length <= 160 &&
            !reason.contains('://')) {
          throw AppFailure(reason, status: response.statusCode);
        }
        throw AppFailure(switch (response.statusCode) {
          413 => 'Ukuran berkas melebihi batas unggahan.',
          429 => 'Batas unggah hari ini sudah habis. Coba lagi besok.',
          _ => 'Berkas belum bisa diunggah. Coba lagi.',
        }, status: response.statusCode);
      }
      final data = objectOf(result['data']);
      var url = textOf(data['url']);
      if (url.startsWith('/')) {
        final origin = Uri.parse(_base);
        url = '${origin.scheme}://${origin.authority}$url';
      }
      if (url.isEmpty) {
        throw const AppFailure('Server tidak mengembalikan tautan media.');
      }
      return url;
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(
        'Belum bisa mengunggah berkas. Periksa internet lalu coba lagi.',
      );
    }
  }

  Future<void> setAvatarFrame(String style) async {
    await call('POST', '/profile/avatar-frame', body: {'style': style});
  }

  Future<void> setTagStyle(String style, {bool premium = false}) async {
    await call(
      'POST',
      '/profile/dev-tag-style',
      body: {'style': style, if (premium) 'target': 'premium'},
    );
  }

  Future<PublicProfile> publicProfile(String id) async =>
      PublicProfile.fromJson(
        objectOf((await call('GET', '/people', query: {'id': id}))['data']),
      );

  Future<ProfileActivity> profileActivity(String id) async =>
      ProfileActivity.fromJson(
        objectOf(
          (await call('GET', '/people/activity', query: {'id': id}))['data'],
        ),
      );

  Future<void> setActivityPublic(bool value) async {
    await call('POST', '/profile/activity-visibility', body: {'public': value});
  }

  Future<Json> remoteSettings() async =>
      objectOf((await call('GET', '/settings'))['data']);

  Future<InboxState> inbox({int limit = 100}) async => InboxState.fromJson(
    objectOf((await call('GET', '/inbox', query: {'limit': '$limit'}))['data']),
  );

  Future<void> markInboxRead({
    List<String> ids = const [],
    bool all = false,
  }) async {
    await call(
      'POST',
      '/inbox/read',
      body: {'all': all, if (ids.isNotEmpty) 'ids': ids},
    );
  }

  Future<void> deleteInbox(String id) async {
    await call('DELETE', '/inbox', body: {'id': id});
  }

  Future<List<Anime>> bookmarks(String sub) async => objectsOf(
    (await call('GET', '/bookmarks', query: {'sub': sub}))['data'],
  ).map(Anime.fromJson).toList();
  Future<void> bookmark(String sub, Anime anime, bool add) async {
    await call(
      add ? 'POST' : 'DELETE',
      '/bookmarks',
      body: {
        'sub': sub,
        if (add) 'anime': anime.toJson() else 'slug': anime.slug,
      },
    );
  }

  Future<List<WatchEntry>> history(String sub) async => objectsOf(
    (await call(
      'GET',
      '/history',
      query: {'sub': sub, 'limit': '200'},
    ))['data'],
  ).map(WatchEntry.fromJson).toList();
  Future<void> progress(String sub, WatchEntry entry) async {
    await call('POST', '/history', body: {'sub': sub, 'entry': entry.toJson()});
  }

  Future<void> deleteHistoryAnime(String sub, String animeSlug) async {
    await call(
      'DELETE',
      '/history',
      body: {'sub': sub, 'anime_slug': animeSlug},
    );
  }

  Future<void> deleteHistoryEpisode(String sub, String episodeSlug) async {
    await call(
      'DELETE',
      '/history',
      body: {'sub': sub, 'episode_slug': episodeSlug},
    );
  }

  Future<void> clearHistory(String sub) async {
    await call('DELETE', '/history', body: {'sub': sub});
  }

  Future<String> saveHandle(String sub, String handle) async {
    final data = objectOf(
      (await call(
        'PUT',
        '/profile/handle',
        body: {'sub': sub, 'handle': handle},
      ))['data'],
    );
    return textOf(data['handle'], handle);
  }

  Future<int?> fetchXp(String userId) async {
    if (userId.isEmpty) return null;
    final data = objectOf(
      (await call('GET', '/xp', query: {'ids': userId}))['data'],
    );
    if (!data.containsKey(userId)) return null;
    return intOf(data[userId]);
  }

  Future<XpGain> xpAdd(int seconds) async {
    final data = objectOf(
      (await call('POST', '/xp/add', body: {'seconds': seconds}))['data'],
    );
    return XpGain.fromJson(data);
  }

  Future<SkipTimes> skipTimes({
    required String anime,
    required String episode,
    String title = '',
    int durationSeconds = 0,
  }) async {
    final data = objectOf(
      (await call(
        'GET',
        '/skip',
        query: {
          'anime': anime,
          'episode': episode,
          'judul': title,
          'panjang': '${durationSeconds < 0 ? 0 : durationSeconds}',
        },
      ))['data'],
    );
    return SkipTimes.fromJson(data);
  }

  Future<void> skipSample({
    required String anime,
    required String episode,
    required double from,
    required double to,
  }) async {
    await call(
      'POST',
      '/skip/sample',
      body: {'anime': anime, 'episode': episode, 'dari': from, 'ke': to},
    );
  }

  Future<Map<String, int>> fetchXpBanyak(List<String> userIds) async {
    final data = objectOf(
      (await call('GET', '/xp', query: {'ids': userIds.join(',')}))['data'],
    );
    return {
      for (final id in userIds)
        if (data.containsKey(id)) id: intOf(data[id]),
    };
  }

  Future<List<CommentItem>> comments(String episodeSlug, {String? sub}) async {
    final rows = objectsOf(
      (await call(
        'GET',
        '/comments',
        query: {'episode': episodeSlug, 'sub': ?sub},
      ))['data'],
    );
    // Server sudah mengirim pohon; parser rekursif di model menangani cabang.
    return rows
        .map(CommentItem.fromJson)
        .where((c) => c.id.isNotEmpty)
        .toList();
  }

  Future<int> likeComment(
    String commentId,
    bool liked, {
    required String sub,
  }) async {
    final data = objectOf(
      (await call(
        'POST',
        '/comments/like',
        body: {'comment_id': commentId, 'liked': liked, 'sub': sub},
      ))['data'],
    );
    return intOf(data['likes']);
  }

  Future<void> deleteComment(
    String id, {
    required String sub,
    String email = '',
  }) async {
    await call(
      'DELETE',
      '/comments',
      body: {'id': id, 'sub': sub, 'email': email},
    );
  }

  Future<void> postComment({
    required String episodeSlug,
    required String animeSlug,
    required String body,
    required Json author,
    String? parentId,
  }) async {
    await call(
      'POST',
      '/comments',
      body: {
        'episode_slug': episodeSlug,
        'anime_slug': animeSlug,
        'parent_id': parentId ?? '',
        'body': body,
        'author': author,
      },
    );
  }

  Future<List<GlobalRoom>> globalRooms() async => objectsOf(
    (await call('GET', '/global/rooms'))['data'],
  ).map(GlobalRoom.fromJson).where((r) => r.id.isNotEmpty).toList();

  Future<List<GlobalMessage>> globalMessages(String roomId) async => objectsOf(
    (await call(
      'GET',
      '/global/messages',
      query: {'room': roomId, 'limit': '50'},
    ))['data'],
  ).map(GlobalMessage.fromJson).where((m) => m.id.isNotEmpty).toList();

  Future<void> sendGlobalMessage(
    String roomId,
    String body, {
    String? replyId,
  }) async {
    await call(
      'POST',
      '/global/messages',
      body: {'room': roomId, 'body': body, 'reply_id': ?replyId},
    );
  }

  Future<void> editGlobalMessage(String id, String text) async {
    await call('PUT', '/global/messages', body: {'id': id, 'text': text});
  }

  Future<void> deleteGlobalMessage(String id) async {
    await call('DELETE', '/global/messages', body: {'id': id});
  }

  Future<void> purgeGlobalRoom(String roomId) async {
    await call(
      'DELETE',
      '/global/messages',
      body: {'all': true, 'room': roomId},
    );
  }

  Future<void> markGlobalRead(String roomId) async {
    await call('POST', '/global/read', body: {'room': roomId});
  }

  /// Jumlah belum dibaca untuk ikon Chat: pribadi + pengumuman + global.
  Future<int> chatUnread() async {
    final data = objectOf((await call('GET', '/chat/unread'))['data']);
    return intOf(data['dm']) +
        intOf(data['announcement'] ?? data['global']) +
        intOf(data['global_chat']);
  }

  Future<List<ChatPerson>> chatThreads() async => objectsOf(
    (await call('GET', '/chat/threads'))['data'],
  ).map(ChatPerson.fromJson).where((p) => p.id.isNotEmpty).toList();

  Future<List<ChatPerson>> searchPeople(String query) async => objectsOf(
    (await call('GET', '/chat/search', query: {'q': query}))['data'],
  ).map(ChatPerson.fromJson).where((p) => p.id.isNotEmpty).toList();

  Future<FriendState> friends() async =>
      FriendState.fromJson(objectOf((await call('GET', '/friends'))['data']));

  Future<void> requestFriend(String userId) async {
    await call('POST', '/friends/request', body: {'target_id': userId});
  }

  Future<void> decideFriend(String requestId, bool accept) async {
    await call(
      'POST',
      '/friends/decision',
      body: {'id': requestId, 'accept': accept},
    );
  }

  Future<void> cancelFriend(String requestId) async {
    await call('POST', '/friends/cancel', body: {'id': requestId});
  }

  Future<void> removeFriend(String requestId) async {
    await call('POST', '/friends/remove', body: {'id': requestId});
  }

  /// Percakapan pribadi, dibentuk seperti [GlobalMessage] supaya satu layar
  /// chat bisa dipakai untuk keduanya. Pesan yang belum dibaca ditandai.
  Future<List<GlobalMessage>> directMessages(String userId) async {
    final rows = objectsOf(
      (await call('GET', '/inbox/thread', query: {'with': userId}))['data'],
    );
    final unread = [
      for (final r in rows)
        if (r['from_id'] == userId && r['is_read'] != true) textOf(r['id']),
    ];
    if (unread.isNotEmpty) {
      unawaited(
        call(
          'POST',
          '/inbox/read',
          body: {'ids': unread},
        ).then((_) {}, onError: (_) {}),
      );
    }
    return [
      for (final r in rows)
        GlobalMessage.fromJson({
          ...r,
          'user_id': r['from_id'],
          'author': {'name': r['from_name'], 'avatar_url': r['from_avatar']},
        }),
    ];
  }

  Future<void> sendDirectMessage(
    String userId,
    String body, {
    String? replyId,
    String? replyPreview,
  }) async {
    await call(
      'POST',
      '/inbox/chat',
      body: {
        'to': userId,
        'body': body,
        'reply_id': ?replyId,
        'reply_preview': ?replyPreview,
      },
    );
  }

  Future<void> editDirectMessage(String id, String text) async {
    await call('PUT', '/inbox/chat', body: {'id': id, 'text': text});
  }

  Future<void> deleteDirectMessage(String id) async {
    await call('DELETE', '/inbox', body: {'id': id});
  }

  Future<void> sendFeedback({
    required String sub,
    required String body,
    required String category,
    String email = '',
    String name = '',
    String avatar = '',
    String device = '',
    String appVersion = '',
    List<String> images = const [],
  }) async {
    await call(
      'POST',
      '/feedback',
      body: {
        'sub': sub,
        'email': email,
        'name': name,
        'avatar_url': avatar,
        'body': body,
        'kategori': category,
        'device': device,
        'app_version': appVersion,
        if (images.isNotEmpty) 'images': images,
      },
    );
  }

  Future<List<LeaderLevelEntry>> leaderboardLevel({int limit = 100}) async {
    final data = objectOf(
      (await call(
        'GET',
        '/leaderboard/level',
        query: {'limit': '$limit'},
      ))['data'],
    );
    return objectsOf(data['entries']).map(LeaderLevelEntry.fromJson).toList();
  }

  Future<List<GiveawayLeaderEntry>> leaderboardGiveaway({
    int limit = 100,
  }) async {
    final data = objectOf(
      (await call(
        'GET',
        '/leaderboard/giveaway',
        query: {'limit': '$limit'},
      ))['data'],
    );
    return objectsOf(
      data['entries'],
    ).map(GiveawayLeaderEntry.fromJson).toList();
  }

  Future<List<ClanLeaderEntry>> leaderboardClan({
    String metric = 'xp',
    String period = 'all',
    int limit = 50,
  }) async {
    final data = objectOf(
      (await call(
        'GET',
        '/clan/leaderboard',
        query: {
          'metric': metric,
          'period': period,
          'limit': '$limit',
          'offset': '0',
        },
      ))['data'],
    );
    return objectsOf(data['items']).map(ClanLeaderEntry.fromJson).toList();
  }

  Future<void> logout() async {
    await call('DELETE', '/session', retry: false);
  }

  void dispose() => _client.close();
}
