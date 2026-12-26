import 'dart:async';
import 'dart:convert';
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
        if (path.startsWith('/global/') &&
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

  Future<List<CommentItem>> comments(String episodeSlug) async => objectsOf(
    (await call(
      'GET',
      '/comments',
      query: {'episode': episodeSlug},
    ))['data'],
  ).map(CommentItem.fromJson).where((c) => c.id.isNotEmpty).toList();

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

  Future<void> logout() async {
    await call('DELETE', '/session', retry: false);
  }

  void dispose() => _client.close();
}
