import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/config.dart';
import 'cache_disk.dart';
import 'cache_swr.dart';
import 'models.dart';
import 'lencana_pengguna.dart';
import 'extra_models.dart';
import 'game_models.dart';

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

  /* ------------------------------------------------ cache chat SWR ---- */

  /// Ruang cache saat ini: uid + generasi akun dari AppState. Cache chat
  /// hanya sah untuk ruang ini; begitu uid/generasi berubah (logout,
  /// ganti akun, masuk ulang) seluruhnya dibuang, dan jawaban jaringan
  /// yang berangkat dari ruang lama tidak disimpan ke ruang baru.
  String? _cacheUid;
  int _cacheGenerasi = -1;

  String? get cacheUid => _cacheUid;
  int get cacheGenerasi => _cacheGenerasi;

  void aturRuangCache(String? uid, int generasi) {
    if (uid == _cacheUid && generasi == _cacheGenerasi) return;
    _cacheUid = uid;
    _cacheGenerasi = generasi;
    bersihkanCacheChat();
    unawaited(cacheDisk.atur(uid));
  }

  /// Lapisan cache di disk (bertahan setelah aplikasi ditutup).
  final CacheDisk cacheDisk = CacheDisk();

  List<T>? _dariDisk<T>(String nama, T Function(Json j) baca) {
    final isi = cacheDisk.baca(nama);
    if (isi is! List) return null;
    return objectsOf(isi).map(baca).toList();
  }

  List<GlobalMessage>? _pesanDisk(String nama) =>
      _dariDisk(nama, GlobalMessage.fromJson)
        ?..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  bool _ruangSama(String? uid, int generasi) =>
      uid == _cacheUid && generasi == _cacheGenerasi;

  // Cermin Kotlin: 8 room global + 16 percakapan DM terakhir, memori saja.
  // Clan ditambah dengan batas yang sama seperti room (8 clan terakhir).
  final CacheLru<String, List<GlobalMessage>> _cacheGlobal = CacheLru(
    maksEntri: 8,
  );
  final CacheLru<String, List<GlobalMessage>> _cacheDm = CacheLru(
    maksEntri: 16,
  );
  final CacheLru<String, Object> _cacheClan = CacheLru(maksEntri: 8);
  List<GlobalRoom>? _cacheRooms;
  List<ChatPerson>? _cacheThreads;

  // Cache pintar data yang jarang berubah / mahal dimuat ulang:
  // koleksi stiker (disk 7 hari + segarkan latar), info Kyrstal/gacha
  // (memori 20 detik, dibuang tiap mutasi), status gift per id (memori
  // 10 detik, hanya id yang belum ada yang diminta), dan daftar
  // komentar per episode (memori, untuk tampil seketika lalu segar).
  // Saldo/status transaksi tidak pernah disajikan basi melewati TTL
  // pendek itu, dan mutasi selalu membuang cache terkait.
  (List<String>, int)? _cacheStiker;
  DateTime? _cacheStikerPada;
  Future<(List<String>, int)>? _stikerPending;
  KyrstalInfo? _cacheKyrstal;
  DateTime? _cacheKyrstalPada;
  Future<KyrstalInfo>? _kyrstalPending;
  final CacheLru<String, GiftStatus> _cacheGift = CacheLru(
    maksEntri: 60,
    ttl: const Duration(seconds: 10),
  );
  final CacheLru<String, List<CommentItem>> _cacheKomentar = CacheLru(
    maksEntri: 8,
  );

  // Profil pengirim DM untuk melengkapi identitas (badge clan, gaya
  // tag Developer/Admin) bila backend belum mengirim field from_*.
  final CacheLru<String, PublicProfile> _cacheProfilDm = CacheLru(
    maksEntri: 32,
    ttl: const Duration(minutes: 5),
  );

  /// Salinan cache pesan global satu room (cache-first), `null` bila
  /// belum pernah dimuat di ruang akun ini.
  List<GlobalMessage>? cachePesanGlobal(String roomId) =>
      _cacheGlobal.ambil(roomId) ?? _pesanDisk('g:$roomId');

  List<GlobalMessage>? cachePesanDm(String peerId) =>
      _cacheDm.ambil(peerId) ?? _pesanDisk('d:$peerId');

  List<GlobalRoom>? cacheDaftarRoom() =>
      _cacheRooms ?? _dariDisk('rooms', GlobalRoom.fromJson);
  List<ChatPerson>? cacheDaftarChat() =>
      _cacheThreads ?? _dariDisk('threads', ChatPerson.fromJson);

  void hapusCachePesanDm(String peerId) {
    _cacheDm.hapus(peerId);
    cacheDisk.hapus('d:$peerId');
  }

  void hapusCachePesanGlobal(String roomId) {
    _cacheGlobal.hapus(roomId);
    cacheDisk.hapus('g:$roomId');
  }

  void bersihkanCacheChat() {
    _cacheGlobal.bersihkan();
    _cacheDm.bersihkan();
    cacheDisk.hapus('d:');
    _cacheClan.bersihkan();
    _cacheRooms = null;
    _cacheThreads = null;
    _cacheStiker = null;
    _cacheStikerPada = null;
    _cacheKyrstal = null;
    _cacheKyrstalPada = null;
    _cacheGift.bersihkan();
    _cacheKomentar.bersihkan();
    _cacheProfilDm.bersihkan();
  }

  /// Daftar komentar episode dari cache memori (tampil seketika saat
  /// sheet dibuka lagi), `null` bila belum pernah dimuat.
  List<CommentItem>? cacheKomentar(String episodeSlug) =>
      _cacheKomentar.ambil(episodeSlug);

  /// Akses cache clan untuk ekstensi di `clan.dart` (satu ruang akun).
  /// Nilainya `ClanChatPage` dari clan.dart; bertipe [Object] di sini
  /// supaya cloud_api tidak mengimpor clan.dart (yang mengimpor berkas ini).
  CacheLru<String, Object> get cacheClanChat => _cacheClan;
  bool ruangCacheSama(String? uid, int generasi) => _ruangSama(uid, generasi);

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
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final ruangUid = _cacheUid;
    final ruangGenerasi = _cacheGenerasi;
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
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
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
            timeout: timeout,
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
                path.startsWith('/affinity') ||
                path.startsWith('/kyrstal') ||
                path.startsWith('/premium') ||
                path.startsWith('/stiker') ||
                path.startsWith('/mutes') ||
                path.startsWith('/ban-status') ||
                path.startsWith('/mute-status') ||
                path.startsWith('/settings') ||
                path.startsWith('/kyroom') ||
                path.startsWith('/game') ||
                path.startsWith('/push') ||
                path.startsWith('/admin/backup') ||
                // Ky: 503 (mati/belum dipasang) dan 429 (kuota
                // habis/terlalu cepat) berisi pesan ramah untuk pengguna.
                path.startsWith('/ai/') ||
                path.startsWith('/subtitle/') ||
                path == '/feedback') &&
            const [400, 403, 409, 429, 503].contains(response.statusCode) &&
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
          503 => 'Layanan sedang tidak tersedia. Coba lagi nanti.',
          _ => 'Server belum bisa memproses permintaan. Coba lagi nanti.',
        }, status: response.statusCode);
      }
      // Balasan yang berangkat dari ruang akun lama tidak boleh mengisi
      // store lencana/GIF akun yang sekarang aktif.
      if (_ruangSama(ruangUid, ruangGenerasi)) {
        catatLencanaPengguna(result);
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

  /// Bio hanya disimpan lewat endpoint ini; field `bio` di `PUT /profile`
  /// diabaikan backend. Mengembalikan bio hasil rapian server.
  Future<String> saveBio(String bio) async => textOf(
    objectOf(
      (await call('PUT', '/profile/bio', body: {'bio': bio}))['data'],
    )['bio'],
  );

  /// Unggah media mentah ke `POST /media` (header `X-Jenis` + Content-Type).
  Future<String> uploadMedia(
    Uint8List bytes,
    String mime,
    String jenis, {
    bool retry = true,
    void Function(double progres)? onProgress,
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
      final request = http.StreamedRequest('POST', Uri.parse('$_base/media'))
        ..headers.addAll({
          'Accept': 'application/json',
          'Content-Type': mime,
          'x-jenis': jenis,
          'x-kyora-token': _appToken,
          if (session?.isNotEmpty ?? false) 'x-kyora-session': session!,
          if (idToken?.isNotEmpty ?? false) 'x-google-id-token': idToken!,
        })
        ..contentLength = bytes.length;
      // Kirim per potongan supaya progres unggahan bisa ditampilkan
      // (`uploadMediaBerkas` Kotlin melaporkan progres 0..1).
      unawaited(() async {
        const potong = 64 * 1024;
        var terkirim = 0;
        while (terkirim < bytes.length) {
          final akhir = terkirim + potong > bytes.length
              ? bytes.length
              : terkirim + potong;
          request.sink.add(bytes.sublist(terkirim, akhir));
          terkirim = akhir;
          onProgress?.call(bytes.isEmpty ? 1 : terkirim / bytes.length);
        }
        await request.sink.close();
      }());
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
          return await uploadMedia(
            bytes,
            mime,
            jenis,
            retry: false,
            onProgress: onProgress,
          );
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
      // Server membalas `url` di level atas (sama seperti dibaca Kotlin).
      var url = textOf(result['url']);
      if (url.isEmpty) url = textOf(objectOf(result['data'])['url']);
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

  /// Hapus satu media milik sendiri di server (`DELETE /media/<id>`), paritas
  /// `KyoraCloud.hapusMedia` Kotlin. URL bukan media server sendiri diabaikan;
  /// server tetap menolak bila media masih dirujuk pesan/profil aktif.
  Future<void> hapusMedia(String urlAtauId) async {
    final id = ekstrakMediaId(urlAtauId);
    if (id == null) return;
    await call('DELETE', '/media/$id');
  }

  /// Hapus banyak media draf/batal sekaligus (`POST /media/hapus`), paritas
  /// `KyoraCloud.hapusMediaBatch` Kotlin. Hanya ID media server yang dikirim.
  Future<void> hapusMediaBatch(Iterable<String> urls) async {
    final ids = <String>{
      for (final u in urls)
        if (ekstrakMediaId(u) != null) ekstrakMediaId(u)!,
    };
    if (ids.isEmpty) return;
    await call('POST', '/media/hapus', body: {'ids': ids.toList()});
  }

  /// Hapus satu media draf/batal di latar belakang tanpa memblokir UI
  /// (paritas `ImageUpload.hapusDiLatar` Kotlin; aman walau layar ditutup
  /// karena tidak terikat lifecycle widget).
  void hapusDiLatar(String? url) {
    if (url == null || ekstrakMediaId(url) == null) return;
    unawaited(hapusMedia(url).catchError((_) {}));
  }

  /// Hapus banyak media draf/batal di latar belakang, satu panggilan
  /// `POST /media/hapus` (paritas `ImageUpload.hapusSemuaDiLatar` Kotlin).
  void hapusSemuaDiLatar(Iterable<String> urls) {
    final daftar = urls.toList();
    if (daftar.every((u) => ekstrakMediaId(u) == null)) return;
    unawaited(hapusMediaBatch(daftar).catchError((_) {}));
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

  /// [limit] diteruskan ke server (maks 100 di server); profil publik
  /// meminta 100 seperti Kotlin KyoraCloud.kt, pemanggil lama tanpa
  /// limit tetap memakai bawaan server.
  Future<ProfileActivity> profileActivity(String id, {int? limit}) async =>
      ProfileActivity.fromJson(
        objectOf(
          (await call(
            'GET',
            '/people/activity',
            query: {'id': id, if (limit != null) 'limit': '$limit'},
          ))['data'],
        ),
      );

  Future<void> setActivityPublic(bool value) async {
    await call('POST', '/profile/activity-visibility', body: {'public': value});
  }

  Future<Json> remoteSettings() async =>
      objectOf((await call('GET', '/settings'))['data']);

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

  /// Hasil: handle tersimpan + epoch ms kapan boleh diganti lagi
  /// (`aturHandle` Kotlin).
  Future<(String, int)> saveHandle(String sub, String handle) async {
    final data = objectOf(
      (await call(
        'PUT',
        '/profile/handle',
        body: {'sub': sub, 'handle': handle},
      ))['data'],
    );
    return (
      textOf(data['handle'], handle),
      intOf(data['handle_change_available_at']),
    );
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

  Future<SkipTimes> skipManual({
    required String anime,
    required String episode,
    double? opStart,
    double? opEnd,
    double? edStart,
    double? edEnd,
  }) async {
    final data = objectOf(
      (await call(
        'POST',
        '/skip/manual',
        body: {
          'anime': anime,
          'episode': episode,
          'op_start': ?opStart,
          'op_end': ?opEnd,
          'ed_start': ?edStart,
          'ed_end': ?edEnd,
        },
      ))['data'],
    );
    return SkipTimes.fromJson(data);
  }

  Future<void> deleteSkipManual(String anime, String episode) =>
      call('POST', '/skip/hapus', body: {'anime': anime, 'episode': episode});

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
    final hasil = rows
        .map(CommentItem.fromJson)
        .where((c) => c.id.isNotEmpty)
        .toList();
    _cacheKomentar.simpan(episodeSlug, hasil);
    return hasil;
  }

  /// Like/dislike episode. [value] null = hanya membaca; '' = membatalkan.
  Future<({int likes, int dislikes, String mine})> reaksiEpisode(
    String episodeSlug, {
    String? sub,
    String? value,
  }) async {
    final data = objectOf(
      (await call(
        value == null ? 'GET' : 'POST',
        '/comments/reaction',
        query: value == null
            ? {'episode': episodeSlug, 'sub': ?sub}
            : const {},
        body: value == null
            ? null
            : {'episode': episodeSlug, 'value': value, 'sub': sub},
      ))['data'],
    );
    return (
      likes: intOf(data['likes']),
      dislikes: intOf(data['dislikes']),
      mine: textOf(data['mine']),
    );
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

  /// Balasan baru untuk komentar sendiri sejak [sejakMs] — cadangan bila
  /// push tidak sampai (cermin `balasanKomentar` Kotlin).
  Future<List<BalasanKomentar>> balasanKomentar(int sejakMs) async => objectsOf(
    (await call(
      'GET',
      '/comments/replies',
      query: {'since': '$sejakMs'},
    ))['data'],
  ).map(BalasanKomentar.fromJson).where((b) => b.id.isNotEmpty).toList();

  Future<List<GlobalRoom>> globalRooms() async {
    final uid = _cacheUid;
    final generasi = _cacheGenerasi;
    final mentah = objectsOf((await call('GET', '/global/rooms'))['data']);
    final segar = mentah.map(GlobalRoom.fromJson).where((r) => r.id.isNotEmpty).toList();
    if (!_ruangSama(uid, generasi)) return segar;
    final gabung = gabungPerId(
      _cacheRooms ?? const <GlobalRoom>[],
      segar,
      id: (r) => r.id,
      sama: ruangGlobalSama,
    );
    _cacheRooms = gabung;
    cacheDisk.tulis('rooms', mentah);
    return gabung;
  }

  /// Pesan global segar dari server, digabung per-id ke cache room ini
  /// (maks 50 pesan terbaru, sama dengan batas layar Kotlin). Layar
  /// menampilkan [cachePesanGlobal] dulu, lalu hasil ini menggantikannya
  /// tanpa membangun ulang baris yang tidak berubah.
  Future<List<GlobalMessage>> globalMessages(
    String roomId, {
    int limit = 50,
  }) async {
    final uid = _cacheUid;
    final generasi = _cacheGenerasi;
    final mentah = objectsOf(
      (await call(
        'GET',
        '/global/messages',
        query: {'room': roomId, 'limit': '$limit'},
      ))['data'],
    );
    final segar =
        mentah
            .map(GlobalMessage.fromJson)
            .where((m) => m.id.isNotEmpty && !m.deleted)
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    // Di luar 50 terbaru, server hanya menambahkan gift yang masih bisa
    // diklaim; itu dipertahankan.
    final lewat = segar.length - limit;
    final terbatas = [
      for (var i = 0; i < segar.length; i++)
        if (i >= lewat || segar[i].body.startsWith('#gift ')) segar[i],
    ];
    if (!_ruangSama(uid, generasi)) return terbatas;
    final gabung = gabungPerId(
      _cacheGlobal.intip(roomId) ?? const <GlobalMessage>[],
      terbatas,
      id: (m) => m.id,
      sama: pesanGlobalSama,
    );
    _cacheGlobal.simpan(roomId, gabung);
    final dipakai = {for (final m in gabung) m.id};
    cacheDisk.tulis('g:$roomId', [
      for (final r in mentah)
        if (dipakai.contains(textOf(r['id']))) r,
    ]);
    return gabung;
  }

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
    // Room pemilik pesan tidak diketahui di sini; cache global kecil
    // (8 room) jadi dibuang seluruhnya daripada menyajikan isi lama.
    _cacheGlobal.bersihkan();
    cacheDisk.hapus('g:');
  }

  Future<void> deleteGlobalMessage(String id) async {
    await call('DELETE', '/global/messages', body: {'id': id});
    _cacheGlobal.bersihkan();
    cacheDisk.hapus('g:');
  }

  Future<void> purgeGlobalRoom(String roomId) async {
    await call(
      'DELETE',
      '/global/messages',
      body: {'all': true, 'room': roomId},
    );
    hapusCachePesanGlobal(roomId);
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

  Future<List<ChatPerson>> chatThreads() async {
    final uid = _cacheUid;
    final generasi = _cacheGenerasi;
    final mentah = objectsOf((await call('GET', '/chat/threads'))['data']);
    final segar = mentah.map(ChatPerson.fromJson).where((p) => p.id.isNotEmpty).toList();
    if (!_ruangSama(uid, generasi)) return segar;
    final gabung = gabungPerId(
      _cacheThreads ?? const <ChatPerson>[],
      segar,
      id: (p) => p.id,
      sama: orangChatSama,
    );
    _cacheThreads = gabung;
    cacheDisk.tulis('threads', mentah);
    return gabung;
  }

  Future<List<ChatPerson>> searchPeople(String query) async => objectsOf(
    (await call('GET', '/chat/search', query: {'q': query}))['data'],
  ).map(ChatPerson.fromJson).where((p) => p.id.isNotEmpty).toList();

  Future<FriendState> friends() async =>
      FriendState.fromJson(objectOf((await call('GET', '/friends'))['data']));

  /// Keadaan pertemanan dengan satu profil (`can_request` dari server),
  /// cermin `friendProfile` Kotlin.
  Future<FriendProfile> friendProfile(String id) async =>
      FriendProfile.fromJson(
        objectOf(
          (await call('GET', '/friends/profile', query: {'id': id}))['data'],
        ),
      );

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
    final uid = _cacheUid;
    final generasi = _cacheGenerasi;
    final rows = objectsOf(
      (await call('GET', '/inbox/thread', query: {'with': userId}))['data'],
    );
    final unread = [
      for (final r in rows)
        if (r['from_id'] == userId && r['is_read'] != true) textOf(r['id']),
    ];
    // Jangan tandai terbaca memakai sesi akun lain bila akun berganti
    // selagi permintaan ini berjalan.
    if (unread.isNotEmpty && _ruangSama(uid, generasi)) {
      unawaited(
        call(
          'POST',
          '/inbox/read',
          body: {'ids': unread},
        ).then((_) {}, onError: (_) {}),
      );
    }
    // Identitas pengirim disamakan dengan author Chat Global (bingkai
    // avatar/border, warna nama, centang, tag peran, public id, badge
    // clan, hak GIF) — sebelumnya hanya nama & foto yang diteruskan,
    // jadi semua itu tidak tampil di chat pribadi.
    final mentah = [
      for (final r in rows)
        <String, dynamic>{
          ...r,
          'user_id': r['from_id'],
          'author': {
            'id': r['from_id'],
            'name': r['from_name'],
            'avatar_url': r['from_avatar'],
            'avatar_frame': r['from_avatar_frame'] ?? r['from_frame'],
            'role': r['from_role'],
            'tag': r['from_tag'],
            'public_id': r['from_public_id'],
            'is_developer': r['from_is_developer'],
            'is_owner': r['from_is_owner'],
            'dev_tag_style': r['from_dev_tag_style'],
            'admin_tag_style': r['from_admin_tag_style'],
            'premium_aktif': r['from_premium_aktif'],
            'clan_id': r['from_clan_id'] ?? '',
            'clan_tag': r['from_clan_tag'] ?? '',
            'clan_tier': r['from_clan_tier'] ?? '',
            'clan_color': r['from_clan_color'] ?? '',
            'clan_emblem': r['from_clan_emblem'] ?? '',
          },
        },
    ];
    // Backend lama belum mengirim field identitas from_* (badge clan,
    // gaya tag Developer/Admin, dll) sehingga badge clan hilang dan
    // badge DEVELOPER jatuh ke gaya cadangan oranye kapsul, beda dari
    // Chat Global. Lengkapi dari profil publik pengirim (hanya dua
    // orang per percakapan, di-cache 5 menit) supaya tampilan DM sama
    // persis Chat Global tanpa menunggu deploy backend.
    final perluProfil = <String>{
      for (final r in mentah)
        if (textOf((r['author'] as Map)['clan_tag']).isEmpty ||
            textOf((r['author'] as Map)['dev_tag_style']).isEmpty)
          textOf(r['user_id']),
    }..remove('');
    if (perluProfil.isNotEmpty) {
      final profil = <String, PublicProfile>{};
      await Future.wait([
        for (final id in perluProfil)
          () async {
            final cache = _cacheProfilDm.ambil(id);
            if (cache != null) {
              profil[id] = cache;
              return;
            }
            try {
              final p = await publicProfile(id);
              _cacheProfilDm.simpan(id, p);
              profil[id] = p;
            } catch (_) {
              // Tanpa profil, pesan tetap tampil apa adanya.
            }
          }(),
      ]);
      for (final r in mentah) {
        final p = profil[textOf(r['user_id'])];
        if (p == null) continue;
        final author = r['author'] as Map<String, dynamic>;
        void isi(String kunci, Object? nilai) {
          if (textOf(author[kunci]).isEmpty && textOf(nilai).isNotEmpty) {
            author[kunci] = nilai;
          }
        }

        isi('role', p.role);
        isi('tag', p.tag);
        isi('public_id', p.publicId);
        isi('dev_tag_style', p.devTagStyle);
        isi('admin_tag_style', p.adminTagStyle);
        isi('clan_id', p.data['clan_id']);
        isi('clan_tag', p.data['clan_tag']);
        isi('clan_tier', p.data['clan_tier']);
        isi('clan_color', p.data['clan_color']);
        isi('clan_emblem', p.data['clan_emblem']);
        author['is_developer'] ??= p.isDeveloper;
        author['is_owner'] ??= p.isOwner;
        author['premium_aktif'] ??= p.data['premium_aktif'];
      }
    }
    // Badge clan & hak GIF dibaca dari peta author seperti balasan
    // Chat Global; balasan mentah server berbentuk from_* datar, jadi
    // pencatatan dilakukan dari bentuk yang sudah disamakan di atas.
    if (_ruangSama(uid, generasi)) catatLencanaPengguna(mentah);
    final segar =
        mentah.map(GlobalMessage.fromJson).where((m) => m.id.isNotEmpty && !m.deleted).toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (!_ruangSama(uid, generasi)) return segar;
    final gabung = gabungPerId(
      _cacheDm.intip(userId) ?? const <GlobalMessage>[],
      segar,
      id: (m) => m.id,
      sama: pesanGlobalSama,
    );
    final masihAda = {for (final m in segar) m.id};
    final simpan = [
      for (final r in mentah)
        if (masihAda.contains(textOf(r['id']))) r,
    ];
    cacheDisk.tulis(
      'd:$userId',
      simpan.length > 50 ? simpan.sublist(simpan.length - 50) : simpan,
    );
    // Cache dibatasi 200 pesan terakhir per percakapan (16 percakapan);
    // daftar yang dikembalikan tetap utuh seperti balasan server.
    _cacheDm.simpan(
      userId,
      gabung.length > 200 ? gabung.sublist(gabung.length - 200) : gabung,
    );
    return gabung;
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
    _cacheDm.bersihkan();
    cacheDisk.hapus('d:');
  }

  Future<void> deleteDirectMessage(String id) async {
    await call('DELETE', '/inbox', body: {'id': id});
    _cacheDm.bersihkan();
    cacheDisk.hapus('d:');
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

  /* ---------------------------------------------------------------- stiker/GIF ---- */

  /// Koleksi stiker milik akun, cache-first: memori/disk (7 hari)
  /// disajikan seketika supaya panel stiker tidak menunggu server,
  /// lalu disegarkan di latar bila salinan memori sudah >10 menit.
  /// [segar] memaksa ambil dari server (sesudah tambah/hapus).
  Future<(List<String>, int)> stikerDaftar({bool segar = false}) async {
    if (!segar) {
      final memori = _cacheStiker;
      if (memori != null) {
        final pada = _cacheStikerPada;
        if (pada == null ||
            DateTime.now().difference(pada) > const Duration(minutes: 10)) {
          unawaited(_segarkanStiker().catchError((_) => memori));
        }
        return memori;
      }
      final disk = cacheDisk.bacaSegar('stiker', const Duration(days: 7));
      if (disk is Map) {
        final urls = (disk['urls'] as List? ?? const [])
            .map((e) => '$e')
            .where((e) => e.isNotEmpty)
            .toList();
        final hasil = (urls, intOf(disk['maks'], 30));
        _cacheStiker = hasil;
        unawaited(_segarkanStiker().catchError((_) => hasil));
        return hasil;
      }
    }
    return _segarkanStiker();
  }

  Future<(List<String>, int)> _segarkanStiker() {
    return _stikerPending ??= () async {
      try {
        final data = objectOf((await call('GET', '/stiker'))['data']);
        final urls = objectsOf(
          data['stiker'],
        ).map((e) => textOf(e['url'])).where((e) => e.isNotEmpty).toList();
        final hasil = (urls, intOf(data['maks'], 30));
        _cacheStiker = hasil;
        _cacheStikerPada = DateTime.now();
        cacheDisk.tulisBerumur('stiker', {
          'urls': urls,
          'maks': hasil.$2,
        });
        return hasil;
      } finally {
        _stikerPending = null;
      }
    }();
  }

  Future<void> stikerTambah(String url) async {
    await call('POST', '/stiker', body: {'url': url});
    await _segarkanStiker();
  }

  Future<void> stikerHapus(String url) async {
    await call('DELETE', '/stiker', body: {'url': url});
    await _segarkanStiker();
  }

  /* ------------------------------------------------------------ polling chat ---- */

  Future<Map<String, HasilPoll>> pollHasil(List<String> ids) async {
    if (ids.isEmpty) return const {};
    final data = objectOf(
      (await call(
        'GET',
        '/global/poll',
        query: {'ids': ids.join(',')},
      ))['data'],
    );
    return data.map((k, v) => MapEntry(k, HasilPoll.fromJson(objectOf(v))));
  }

  /// Terjemahan subtitle (disimpan server, dipakai bersama semua penonton).
  Future<List<String>> subtitleIndo(
    List<String> teks, {
    bool cekSaja = false,
  }) async {
    final r = await call(
      'POST',
      '/subtitle/indo',
      body: {'teks': teks, if (cekSaja) 'cek': true},
      timeout: const Duration(minutes: 4),
    );
    // Server membungkus hasil dalam `data`.
    final teksIndo = objectOf(r['data'])['teks'];
    if (teksIndo is! List) {
      throw const AppFailure('Balasan terjemahan belum bisa dibaca.');
    }
    return [for (final t in teksIndo) '$t'];
  }

  Future<void> pollPilih(String messageId, int option) => call(
    'POST',
    '/global/poll/vote',
    body: {'message_id': messageId, 'option': option},
  );

  /// Saran @mention (`GET /handle/cari`): `data` berupa **array** baris
  /// `{id, handle, nama, avatar_url}` (backend `index.ts`), sama seperti
  /// `cariHandle`/`SaranTag` Kotlin. [clanId] membatasi ke anggota clan itu.
  Future<List<SaranTag>> mentionSuggestions(
    String query, {
    String? clanId,
  }) async => parseSaranTag(
    (await call(
      'GET',
      '/handle/cari',
      query: {
        'q': query,
        if (clanId != null && clanId.isNotEmpty) 'clan': clanId,
      },
    ))['data'],
  );

  /// Id akun pemilik nama tag [handle] persis (`GET /handle/id?h=`), untuk
  /// mengetuk `@nama` di chat → profil. `null` bila tidak ditemukan.
  Future<String?> handleId(String handle) async {
    final h = handle.trim().replaceFirst(RegExp(r'^@+'), '').toLowerCase();
    if (h.isEmpty) return null;
    return parseIdHandle(
      (await call('GET', '/handle/id', query: {'h': h}))['data'],
    );
  }

  /// Profil segar lawan DM (`GET /inbox/peer?id=`) untuk header percakapan:
  /// nama/avatar/frame/tag/rank/premium. `null` bila balasan kosong.
  Future<ChatPeerInfo?> chatPeer(String id) async {
    if (id.isEmpty) return null;
    return parseChatPeer(
      objectOf((await call('GET', '/inbox/peer', query: {'id': id}))['data']),
    );
  }

  /// Hapus **seluruh percakapan** DM dengan [withId]
  /// (`DELETE /inbox/thread`); pesannya hilang di kedua sisi.
  Future<void> deleteChatThread(String withId) async {
    await call('DELETE', '/inbox/thread', body: {'with': withId});
    hapusCachePesanDm(withId);
    _cacheThreads = _cacheThreads?.where((p) => p.id != withId).toList();
  }

  /* ------------------------------------------------------------------ Afinitas ---- */

  Future<AffinityState> affinityState() async => AffinityState.fromJson(
    objectOf((await call('GET', '/affinity'))['data']),
  );

  Future<AffinityProfile> affinityProfile(String id) async =>
      AffinityProfile.fromJson(
        objectOf(
          (await call('GET', '/affinity/profile', query: {'id': id}))['data'],
        ),
      );

  Future<void> requestAffinity(String targetId, AffinityKind kind) => call(
    'POST',
    '/affinity/request',
    body: {'target_id': targetId, 'kind': kind.wire},
  );

  Future<void> decideAffinity(String id, AffinityKind kind, bool accept) =>
      call(
        'POST',
        '/affinity/decision',
        body: {'id': id, 'kind': kind.wire, 'accept': accept},
      );

  Future<void> cancelAffinity(String id) =>
      call('POST', '/affinity/cancel', body: {'id': id});

  Future<void> endAffinity(String id) =>
      call('POST', '/affinity/end', body: {'id': id});

  Future<void> setAffinityPreferences({
    required bool publicEnabled,
    required bool requestsEnabled,
  }) => call(
    'POST',
    '/affinity/preferences',
    body: {'public': publicEnabled, 'requests_enabled': requestsEnabled},
  );

  /* ------------------------------------------------------------------- Kyrstal ---- */

  /// Info Kyrstal/gacha (saldo, kolam border & warna, peluang): cache
  /// memori 20 detik + gabung permintaan bersamaan, supaya pindah-pindah
  /// layar gacha/koleksi/profil tidak memukul server berulang. Setiap
  /// mutasi (tarik, pasang, kirim) membuang cache ini, jadi saldo yang
  /// tampil tidak pernah basi sesudah aksi pengguna sendiri.
  Future<KyrstalInfo> kyrstalInfo({bool segar = false}) async {
    final pada = _cacheKyrstalPada;
    if (!segar &&
        _cacheKyrstal != null &&
        pada != null &&
        DateTime.now().difference(pada) < const Duration(seconds: 20)) {
      return _cacheKyrstal!;
    }
    return _kyrstalPending ??= () async {
      try {
        final hasil = KyrstalInfo.fromJson(
          objectOf((await call('GET', '/kyrstal'))['data']),
        );
        _cacheKyrstal = hasil;
        _cacheKyrstalPada = DateTime.now();
        return hasil;
      } finally {
        _kyrstalPending = null;
      }
    }();
  }

  void _buangCacheKyrstal() {
    _cacheKyrstal = null;
    _cacheKyrstalPada = null;
  }

  Future<HasilGacha> kyrstalGacha(int jumlah, {bool warna = false}) async {
    final hasil = HasilGacha.fromJson(
      objectOf(
        (await call(
          'POST',
          '/kyrstal/gacha',
          body: {'jumlah': jumlah, if (warna) 'jenis': 'warna'},
        ))['data'],
      ),
    );
    _buangCacheKyrstal();
    return hasil;
  }

  Future<void> kyrstalPasang(String id, {List<String>? warnaHex}) async {
    await call('POST', '/kyrstal/equip', body: {'id': id, 'warna': ?warnaHex});
    _buangCacheKyrstal();
  }

  Future<void> kyrstalPasangWarna(String id) async {
    await call('POST', '/kyrstal/equip-warna', body: {'id': id});
    _buangCacheKyrstal();
  }

  Future<(String, int)> kyrstalGift(String target, int jumlah) async {
    final data = objectOf(
      (await call(
        'POST',
        '/kyrstal/gift',
        body: {'target': target, 'jumlah': jumlah},
      ))['data'],
    );
    _buangCacheKyrstal();
    return (textOf(data['nama']), intOf(data['saldo']));
  }

  /* ---------------------------------------------------------------------- Gift ---- */

  Future<HasilKirimGift> kirimGift({
    required int days,
    int slots = 1,
    String to = '',
    String room = '',
    String episodeSlug = '',
    String animeSlug = '',
    String pesan = '',
    int jedaDetik = 0,
    String konteks = '',
  }) async => HasilKirimGift.fromJson(
    objectOf(
      (await call(
        'POST',
        '/premium/gift',
        body: {
          'days': days,
          'slots': slots,
          'to': to,
          'room': room,
          'episode_slug': episodeSlug,
          'anime_slug': animeSlug,
          'message': pesan,
          'delay_seconds': jedaDetik,
          if (konteks.isNotEmpty) 'context': konteks,
        },
      ))['data'],
    ),
  );

  /// Status gift per id di-cache memori 10 detik: banyak kartu gift di
  /// satu layar (komentar/chat) berbagi hasil yang sama dan polling
  /// berkala tidak memukul server untuk id yang baru saja diambil.
  /// Hanya id yang belum ada/basi yang diminta, tetap satu permintaan.
  Future<Map<String, GiftStatus>> statusGiftBanyak(List<String> ids) async {
    if (ids.isEmpty) return const {};
    final hasil = <String, GiftStatus>{};
    final kurang = <String>[];
    for (final id in ids.toSet()) {
      final simpan = _cacheGift.ambil(id);
      if (simpan != null) {
        hasil[id] = simpan;
      } else {
        kurang.add(id);
      }
    }
    if (kurang.isNotEmpty) {
      final data = objectOf(
        (await call(
          'GET',
          '/premium/gift',
          query: {'ids': kurang.join(',')},
        ))['data'],
      );
      data.forEach((k, v) {
        final status = GiftStatus.fromJson(objectOf(v));
        _cacheGift.simpan(k, status);
        hasil[k] = status;
      });
    }
    return hasil;
  }

  Future<HasilKlaimGift> klaimGift(String id) async {
    final hasil = HasilKlaimGift.fromJson(
      objectOf(
        (await call('POST', '/premium/gift/claim', body: {'id': id}))['data'],
      ),
    );
    // Status gift ini berubah karena klaim: jangan sajikan salinan lama.
    _cacheGift.hapus(id);
    return hasil;
  }

  /* ------------------------------------------------------------------- Premium ---- */

  Future<PremiumInfo> premiumInfo() async =>
      PremiumInfo.fromJson(objectOf((await call('GET', '/premium'))['data']));

  Future<void> premiumKirimBukti({
    required String packageId,
    required String proofUrl,
    String catatan = '',
  }) => call(
    'POST',
    '/premium/request',
    body: {'package_id': packageId, 'proof_url': proofUrl, 'note': catatan},
  );

  Future<MidtransOrder> premiumMidtransCheckout(String packageId) async =>
      MidtransOrder.fromJson(
        objectOf(
          (await call(
            'POST',
            '/premium/midtrans/checkout',
            body: {'package_id': packageId},
          ))['data'],
        ),
      );

  Future<MidtransOrder> premiumMidtransStatus(String orderId) async =>
      MidtransOrder.fromJson(
        objectOf(
          (await call(
            'GET',
            '/premium/midtrans/status',
            query: {'order_id': orderId},
          ))['data'],
        ),
      );

  Future<List<PremiumHistory>> premiumRequests({
    String status = 'pending',
    String query = '',
  }) async => objectsOf(
    (await call(
      'GET',
      '/premium/requests',
      query: {'status': status, if (query.isNotEmpty) 'q': query},
    ))['data'],
  ).map(PremiumHistory.fromJson).toList();

  Future<void> premiumPutuskan(
    String id, {
    required bool setuju,
    String alasan = '',
  }) => call(
    'POST',
    '/premium/requests/decide',
    body: {'id': id, 'approve': setuju, 'reason': alasan},
  );

  Future<Json> kelolaPremium() async =>
      objectOf((await call('GET', '/premium/manage'))['data']);

  Future<void> simpanKelolaPremium(Json payload) =>
      call('PUT', '/premium/manage', body: payload);

  Future<String> premiumMidtransSync(String orderId) async {
    final data = objectOf(
      (await call(
        'POST',
        '/premium/midtrans/sync',
        body: {'order_id': orderId},
      ))['data'],
    );
    return textOf(data['status'], 'pending');
  }

  Future<List<PremiumSubscriber>> premiumSubscribers({
    String query = '',
  }) async => objectsOf(
    (await call(
      'GET',
      '/premium/subscribers',
      query: {if (query.isNotEmpty) 'q': query},
    ))['data'],
  ).map(PremiumSubscriber.fromJson).toList();

  Future<bool> premiumRevoke(
    String userId, {
    int days = 0,
    String reason = '',
    String orderId = '',
  }) async {
    final data = objectOf(
      (await call(
        'POST',
        '/premium/revoke',
        body: {
          'user_id': userId,
          if (days > 0) 'days': days,
          if (reason.isNotEmpty) 'reason': reason,
          if (orderId.isNotEmpty) 'order_id': orderId,
        },
      ))['data'],
    );
    return textOf(data['jenis'], 'penuh') == 'penuh';
  }

  Future<void> premiumHapusRiwayat(List<String> ids) =>
      call('POST', '/premium/history/delete', body: {'ids': ids});

  Future<bool> premiumMode({bool? baru}) async {
    final data = objectOf(
      (baru == null
          ? await call('GET', '/premium/mode')
          : await call(
              'PUT',
              '/premium/mode',
              body: {'mode': baru ? 'manual' : 'midtrans'},
            ))['data'],
    );
    return textOf(data['mode']) == 'manual';
  }

  Future<String> premiumSimpanQris(String payload) async {
    final data = objectOf(
      (await call(
        'PUT',
        '/premium/qris-setting',
        body: {'payload': payload},
      ))['data'],
    );
    return textOf(data['merchant']);
  }

  /* ------------------------------------------------------- Remote config & update ---- */

  Future<RemoteConfig> remoteConfig() async =>
      RemoteConfig.fromJson(objectOf((await call('GET', '/settings'))['data']));

  /// Client ID Google efektif menurut server (`GET /app/config`).
  /// Dipanggil sebelum login; `retry: false` supaya 401 di sini tidak
  /// memicu refresh sesi (yang justru butuh client ID ini).
  Future<String> googleClientId() async => textOf(
    objectOf(
      (await call(
        'GET',
        '/app/config',
        retry: false,
        timeout: const Duration(seconds: 8),
      ))['data'],
    )['google_client_id'],
  );

  // putSetting (PUT /settings) dihapus: satu-satunya pemanggilnya sheet
  // filter kata, yang di Kotlin komponennya (FilterKataPanel) sudah tidak
  // terjangkau navigasi. Pengaturan jauh diubah lewat panel VPS.

  Future<AppUpdate> refreshUpdate() async => AppUpdate.fromJson(
    objectOf((await call('POST', '/update/check'))['data']),
  );

  /* ------------------------------------------------------------- Ban & mute ---- */

  // API admin mati dihapus (paritas Kotlin, panel VPS jalur admin asli):
  // daftar/aksi ban, daftar/angkat/cabut admin, dan persetujuan
  // staff-request — tidak ada UI Kotlin yang memanggilnya. Yang aktif:
  // status ban/mute akun sendiri di bawah dan mute/unmute moderasi dari
  // profil publik. Lihat data/moderasi.dart.

  Future<BanInfo> banStatus() async =>
      BanInfo.fromJson(objectOf((await call('GET', '/ban-status'))['data']));

  Future<MuteInfo> muteStatus({String? userId}) async => MuteInfo.fromJson(
    objectOf(
      (await call(
        'GET',
        '/mute-status',
        query: {if (userId != null && userId.isNotEmpty) 'user_id': userId},
      ))['data'],
    ),
  );

  /// Mute pengguna (Admin & Developer Utama). [unit] = menit/jam/hari,
  /// sama seperti Kotlin — bukan hour/day.
  Future<MuteInfo> muteUser({
    required String userId,
    required int duration,
    required String unit,
    String reason = '',
  }) async => MuteInfo.fromJson(
    objectOf(
      (await call(
        'POST',
        '/mutes',
        body: {
          'user_id': userId,
          'duration': duration,
          'unit': unit,
          'reason': reason.trim(),
        },
      ))['data'],
    ),
  );

  Future<void> unmuteUser(String userId) =>
      call('DELETE', '/mutes', body: {'user_id': userId});

  /* ------------------------------------------------ Clan lanjutan & Presence ---- */

  Future<Json> clanDailyReward(String clanId) async =>
      objectOf((await call('GET', '/clan/$clanId/daily-reward'))['data']);

  Future<Json> clanClaimDailyReward(String clanId) async => objectOf(
    (await call('POST', '/clan/$clanId/daily-reward/claim'))['data'],
  );

  Future<Json> clanLevels(String clanId) async =>
      objectOf((await call('GET', '/clan/$clanId/levels'))['data']);

  Future<Json> clanContributions(String clanId) async =>
      objectOf((await call('GET', '/clan/$clanId/contributions'))['data']);

  Future<void> clanBlacklistRemove(String clanId, String userId) =>
      call('POST', '/clan/$clanId/blacklist/remove', body: {'user_id': userId});

  Future<Json> clanCosmetics(String clanId) async =>
      objectOf((await call('GET', '/clan/$clanId/cosmetics'))['data']);

  Future<void> presencePing() => call('POST', '/presence/ping');

  /// Jumlah pengguna online (`GET /presence/online`) untuk header chat
  /// global. Bentuk yang dirancang `{data: {online: n}}`; parser toleran
  /// field lain. `null` bila balasan tidak memuat angka yang masuk akal —
  /// pemanggil menyembunyikan labelnya, bukan menebak.
  Future<int?> presenceOnline() async =>
      parseOnlinePresence((await call('GET', '/presence/online'))['data']);

  Future<List<InboxItem>> systemFeedback() async => objectsOf(
    (await call('GET', '/system/feedback'))['data'],
  ).map(InboxItem.fromJson).toList();

  Future<void> markSystemFeedbackRead() =>
      call('POST', '/system/feedback/read');

  /* ------------------------------------------------- Backup developer ---- */

  // Panel Backup khusus Developer/Admin: backup dibuat & direstore di
  // server, salinannya disimpan di Google Drive yang dihubungkan dari
  // panel server, bukan dari aplikasi.

  Future<StatusBackup> backupStatus() async => StatusBackup.fromJson(
    objectOf((await call('GET', '/admin/backup/status'))['data']),
  );

  /// Buat backup di server lalu upload ke Drive. Prosesnya bisa lama
  /// (dump + upload), jadi batas waktunya lebih longgar dari panggilan
  /// biasa. [HasilBackup.teruploadDrive] membedakan backup yang sudah
  /// sampai di Drive dari yang baru tersimpan di server.
  Future<HasilBackup> backupBuat() async => HasilBackup.fromJson(
    objectOf(
      (await call(
        'POST',
        '/admin/backup/buat',
        timeout: const Duration(minutes: 3),
      ))['data'],
    ),
  );

  Future<List<ItemBackup>> backupDriveDaftar() async => objectsOf(
    objectOf(
      (await call('GET', '/admin/backup/drive/daftar'))['data'],
    )['items'],
  ).map(ItemBackup.fromJson).toList();

  /// Restore backup Drive [id] menimpa data server saat ini.
  Future<void> backupDriveRestore(String id) => call(
    'POST',
    '/admin/backup/drive/restore',
    body: {'id': id},
    timeout: const Duration(minutes: 3),
  );

  /* -------------------------------------------------------------------- Push ---- */

  Future<void> registerDevice({
    required String token,
    required bool enabled,
    bool reply = true,
    String deviceId = '',
    List<String>? modes,
  }) => call(
    'POST',
    '/push/register',
    body: {
      'token': token,
      'enabled': enabled,
      'reply': reply,
      'platform': 'android',
      'device_id': deviceId,
      'modes': ?modes,
    },
  );

  Future<void> setPushEnabled(bool enabled) =>
      call('POST', '/push/enabled', body: {'enabled': enabled});

  Future<void> setReplyPush(bool enabled) =>
      call('POST', '/push/reply', body: {'enabled': enabled});

  Future<int> kirimNotifikasiUji() async =>
      intOf(objectOf((await call('POST', '/push/test'))['data'])['terkirim']);

  Future<void> unregisterDevice({String? token}) => call(
    'POST',
    '/push/unregister',
    body: {if (token != null && token.isNotEmpty) 'token': token},
  );

  /* ------------------------------------------------------------------ Kyroom ---- */

  Future<List<KyroomRoom>> kyroomRooms() async => objectsOf(
    objectOf((await call('GET', '/kyroom/rooms'))['data'])['rooms'],
  ).map(KyroomRoom.fromJson).toList();

  Future<KyroomRoom> kyroomBuat(String nama) async => KyroomRoom.fromJson(
    objectOf(
      (await call('POST', '/kyroom/rooms', body: {'nama': nama}))['data'],
    ),
  );

  Future<KyroomRoom> kyroomLihat(String id) async => KyroomRoom.fromJson(
    objectOf((await call('GET', '/kyroom/rooms/$id'))['data']),
  );

  Future<KyroomRoom> kyroomGabung(String id) async => KyroomRoom.fromJson(
    objectOf((await call('POST', '/kyroom/rooms/$id/join'))['data']),
  );

  Future<void> kyroomKeluar(String id) =>
      call('POST', '/kyroom/rooms/$id/leave');

  Future<void> kyroomMic(String id, bool bisu) =>
      call('POST', '/kyroom/rooms/$id/mic', body: {'bisu': bisu});

  Future<KyroomRoom> kyroomAksi(String id, String target, String aksi) async =>
      KyroomRoom.fromJson(
        objectOf(
          (await call(
            'POST',
            '/kyroom/rooms/$id/aksi',
            body: {'target': target, 'aksi': aksi},
          ))['data'],
        ),
      );

  Future<KyroomRoom> kyroomLayar(String id, bool aktif) async =>
      KyroomRoom.fromJson(
        objectOf(
          (await call(
            'POST',
            '/kyroom/rooms/$id/layar',
            body: {'aktif': aktif},
          ))['data'],
        ),
      );

  Future<void> kyroomEmote(String id, String ke, String kode) =>
      call('POST', '/kyroom/rooms/$id/emote', body: {'ke': ke, 'kode': kode});

  Future<KyroomMessage> kyroomChat(String id, String teks) async =>
      KyroomMessage.fromJson(
        objectOf(
          objectOf(
            (await call(
              'POST',
              '/kyroom/rooms/$id/chat',
              body: {'teks': teks},
            ))['data'],
          )['pesan'],
        ),
      );

  Future<KyroomRoom> kyroomNobar(
    String id, {
    required String eps,
    String judul = '',
    int posisiMs = 0,
    bool main = true,
    double speed = 1,
    String animeSlug = '',
  }) async => KyroomRoom.fromJson(
    objectOf(
      (await call(
        'POST',
        '/kyroom/rooms/$id/nobar',
        body: {
          'eps': eps,
          'judul': judul,
          'anime_slug': animeSlug,
          'posisi': posisiMs / 1000,
          'main': main,
          'speed': speed,
        },
      ))['data'],
    ),
  );

  Future<KyroomSuara> kyroomSuara(
    String id, {
    required int sejak,
    int? nobarRev,
    int? emoteN,
    int? chatN,
  }) async => KyroomSuara.fromJson(
    objectOf(
      (await call(
        'GET',
        '/kyroom/rooms/$id/suara',
        query: {
          'sejak': '$sejak',
          if (nobarRev != null) 'nobar_rev': '$nobarRev',
          if (emoteN != null) 'emote_n': '$emoteN',
          if (chatN != null) 'chat_n': '$chatN',
        },
      ))['data'],
    ),
  );

  /// Kirim satu potongan PCM base64 (160 ms) ke room Kyroom.
  Future<void> kyroomKirimSuara(String id, String data) =>
      call('POST', '/kyroom/rooms/$id/suara', body: {'data': data});

  Future<void> logout() async {
    await call('DELETE', '/session', retry: false);
  }

  void dispose() => _client.close();

  // ── Duel Catur 2D (port GameApi dari Game.kt) ─────────────────────────────

  Future<List<RoomGame>> gameDaftar() async => objectsOf(
    objectOf((await call('GET', '/game/rooms'))['data'])['rooms'],
  ).map(RoomGame.fromJson).toList();

  Future<RoomGame> gameLihat(String id) async => RoomGame.fromJson(
    objectOf((await call('GET', '/game/rooms/$id'))['data']),
  );

  Future<RoomGame> gameBuat({String ajak = '', bool cari = false}) async =>
      RoomGame.fromJson(
        objectOf(
          (await call(
            'POST',
            '/game/rooms',
            body: {'ajak': ajak, 'mode': cari ? 'cari' : 'room'},
          ))['data'],
        ),
      );

  Future<void> gameGabung(String id) =>
      call('POST', '/game/rooms/$id/join', body: const {});

  Future<void> gameKeluar(String id) =>
      call('POST', '/game/rooms/$id/leave', body: const {});

  Future<RoomGame> gameJalan(
    String id,
    String dari,
    String ke, [
    String promosi = '',
  ]) async => RoomGame.fromJson(
    objectOf(
      (await call(
        'POST',
        '/game/rooms/$id/move',
        body: {'dari': dari, 'ke': ke, 'promosi': promosi},
      ))['data'],
    ),
  );

  /// Kirim satu potongan PCM base64 (400 ms) ke room catur.
  Future<void> gameKirimSuara(String id, String data) =>
      call('POST', '/game/rooms/$id/suara', body: {'data': data});

  /// Long-poll potongan suara catur setelah nomor [sejak].
  Future<HasilSuaraGame> gameDengarSuara(String id, int sejak) async =>
      HasilSuaraGame.fromJson(
        objectOf(
          (await call(
            'GET',
            '/game/rooms/$id/suara',
            query: {'sejak': '$sejak'},
          ))['data'],
        ),
      );

  Future<RoomGame> gameChat(
    String id,
    String teks, {
    bool emote = false,
  }) async => RoomGame.fromJson(
    objectOf(
      (await call(
        'POST',
        '/game/rooms/$id/chat',
        body: {'teks': teks, 'emote': emote},
      ))['data'],
    ),
  );
}

/// Keadaan Google Drive untuk panel Backup Developer/Admin.
class StatusBackup {
  const StatusBackup({
    required this.terhubung,
    required this.email,
    required this.konfigurasiSiap,
  });

  factory StatusBackup.fromJson(Json j) => StatusBackup(
    terhubung: j['drive_terhubung'] == true,
    email: textOf(j['drive_email']),
    konfigurasiSiap: j['konfigurasi_siap'] == true,
  );

  final bool terhubung;

  /// Email akun Drive yang terhubung, kosong bila belum terhubung.
  final String email;

  /// `false` = secret Drive/backup di server belum diisi, Drive belum
  /// bisa dihubungkan dari panel server.
  final bool konfigurasiSiap;
}

/// Satu berkas backup di Google Drive. [waktu] disimpan mentah (ISO
/// atau epoch dari server); pemformatan tampilan urusan UI.
class ItemBackup {
  const ItemBackup({
    required this.id,
    required this.nama,
    required this.ukuran,
    required this.waktu,
  });

  factory ItemBackup.fromJson(Json j) => ItemBackup(
    id: textOf(j['id']),
    nama: textOf(j['nama'], 'Backup'),
    ukuran: intOf(j['ukuran']),
    waktu: textOf(j['waktu']),
  );

  final String id, nama, waktu;

  /// Ukuran berkas dalam byte.
  final int ukuran;
}

/// Hasil `POST /admin/backup/buat`.
class HasilBackup {
  const HasilBackup({
    required this.nama,
    required this.ukuran,
    required this.waktu,
    required this.teruploadDrive,
  });

  factory HasilBackup.fromJson(Json j) => HasilBackup(
    nama: textOf(j['nama'], 'Backup'),
    ukuran: intOf(j['ukuran']),
    waktu: textOf(j['waktu']),
    teruploadDrive: j['terupload_drive'] == true,
  );

  final String nama, waktu;

  /// Ukuran berkas dalam byte.
  final int ukuran;
  final bool teruploadDrive;
}

/// Satu saran @mention di kolom tulis chat (cerminan `SaranTag` Kotlin).
class SaranTag {
  const SaranTag({
    required this.id,
    required this.handle,
    this.nama = '',
    this.avatarUrl = '',
    this.frame = '',
  });
  final String id;
  final String frame;

  /// Nama tag tanpa `@`.
  final String handle;

  /// Nama tampilan orangnya.
  final String nama;
  final String avatarUrl;
}

/// Baca balasan `GET /handle/cari`: `data` adalah array. Bentuk lama
/// `{saran: [...]}` tetap diterima supaya server lama tidak mematahkan UI.
List<SaranTag> parseSaranTag(Object? data) => [
  for (final e in objectsOf(data is Map ? data['saran'] : data))
    if (textOf(e['handle'], textOf(e['username'])).isNotEmpty)
      SaranTag(
        id: textOf(e['id']),
        handle: textOf(e['handle'], textOf(e['username'])),
        nama: textOf(e['nama'], textOf(e['name'])),
        avatarUrl: textOf(e['avatar_url']),
        frame: textOf(e['avatar_frame']),
      ),
];

/// Baca balasan `GET /handle/id`: `{id, handle}` atau `null`.
String? parseIdHandle(Object? data) {
  final id = textOf(objectOf(data)['id']);
  return id.isEmpty ? null : id;
}

/// Lawan DM yang disegarkan dari `GET /inbox/peer`: [person] membawa
/// nama/avatar/frame/tag/premium; rank leaderboard tidak ada di
/// [ChatPerson] jadi disimpan di sini.
class ChatPeerInfo {
  const ChatPeerInfo({
    required this.person,
    this.levelRank = 0,
    this.donorRank = 0,
    this.giveawayRank = 0,
    this.premiumTagStyle = '',
  });
  final ChatPerson person;

  /// Peringkat Leaderboard (1..3, 0 = bukan top 3).
  final int levelRank, donorRank, giveawayRank;
  final String premiumTagStyle;
  bool get premium => person.premium;
}

/// Baca baris `GET /inbox/peer`; `null` bila id kosong.
ChatPeerInfo? parseChatPeer(Json j) {
  final person = ChatPerson.fromJson(j);
  if (person.id.isEmpty) return null;
  return ChatPeerInfo(
    person: person,
    levelRank: intOf(j['leader_level_rank']),
    donorRank: intOf(j['leader_donor_rank']),
    giveawayRank: intOf(j['leader_giveaway_rank']),
    premiumTagStyle: textOf(j['premium_tag_style']),
  );
}

final _regexUuidMedia = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _regexUrlMedia = RegExp(
  r'/media/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})(?:\.[a-z0-9]{2,5})?$',
  caseSensitive: false,
);

/// Ekstrak UUID media dari URL `/media/<uuid>[.<ext>]` atau UUID polos;
/// `null` bila bukan media server Kyora (paritas `ImageUpload.ekstrakMediaId`).
String? ekstrakMediaId(String? urlAtauId) {
  final s = (urlAtauId ?? '').trim();
  if (s.isEmpty) return null;
  if (_regexUuidMedia.hasMatch(s)) return s.toLowerCase();
  final bersih = s.split('?').first.split('#').first;
  return _regexUrlMedia.firstMatch(bersih)?.group(1)?.toLowerCase();
}

/// Baca jumlah online dari balasan `GET /presence/online` secara toleran:
/// angka langsung, daftar pengguna, atau map dengan salah satu field
/// `online`/`online_count`/`count`/`total`/`jumlah` (angka atau daftar).
/// Negatif/tidak dikenal → `null`.
int? parseOnlinePresence(dynamic data) {
  int? dariNilai(dynamic v) {
    if (v is bool) return null;
    if (v is num) return v >= 0 ? v.toInt() : null;
    if (v is String) {
      final n = num.tryParse(v.trim());
      return n != null && n >= 0 ? n.toInt() : null;
    }
    if (v is List) return v.length;
    return null;
  }

  final langsung = dariNilai(data);
  if (langsung != null) return langsung;
  if (data is Map) {
    for (final kunci in const [
      'online',
      'online_count',
      'count',
      'total',
      'jumlah',
    ]) {
      final n = dariNilai(data[kunci]);
      if (n != null) return n;
    }
    // Bungkus bersarang, mis. {data: {online: n}} tanpa amplop luar.
    return parseOnlinePresence(data['data']);
  }
  return null;
}
/* -------------------------------------------------- kesamaan untuk merge ---- */

/// Dua salinan pesan yang sama persis isinya — instance lama dipertahankan
/// saat merge SWR supaya barisnya tidak dibangun ulang.
bool pesanGlobalSama(GlobalMessage a, GlobalMessage b) =>
    a.id == b.id &&
    a.userId == b.userId &&
    a.body == b.body &&
    a.deleted == b.deleted &&
    a.createdAt == b.createdAt &&
    a.edited == b.edited &&
    a.replyId == b.replyId &&
    a.replyPreview == b.replyPreview &&
    a.replyIsPhoto == b.replyIsPhoto &&
    a.authorName == b.authorName &&
    a.authorAvatar == b.authorAvatar &&
    a.authorAdmin == b.authorAdmin &&
    a.authorAvatarFrame == b.authorAvatarFrame &&
    a.authorPublicId == b.authorPublicId &&
    a.authorTag == b.authorTag &&
    a.authorDevTagStyle == b.authorDevTagStyle &&
    a.authorAdminTagStyle == b.authorAdminTagStyle &&
    a.authorDeveloper == b.authorDeveloper;

bool ruangGlobalSama(GlobalRoom a, GlobalRoom b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.slug == b.slug &&
    a.kind == b.kind &&
    a.slowSeconds == b.slowSeconds &&
    a.unread == b.unread;

bool orangChatSama(ChatPerson a, ChatPerson b) =>
    a.id == b.id &&
    a.name == b.name &&
    a.avatar == b.avatar &&
    a.publicId == b.publicId &&
    a.requestId == b.requestId &&
    a.last == b.last &&
    a.lastAt == b.lastAt &&
    a.unread == b.unread &&
    a.isFriend == b.isFriend &&
    a.role == b.role &&
    a.tag == b.tag &&
    a.avatarFrame == b.avatarFrame &&
    a.devTagStyle == b.devTagStyle &&
    a.adminTagStyle == b.adminTagStyle &&
    a.isDeveloper == b.isDeveloper &&
    a.isOwner == b.isOwner &&
    a.email == b.email &&
    a.premium == b.premium;
