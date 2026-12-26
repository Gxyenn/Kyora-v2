import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import 'extra_models.dart';
import 'models.dart';

class CatalogApi {
  CatalogApi(
    this.preferences, {
    http.Client? client,
    String? baseUrl,
    String appToken = AppConfig.cloudToken,
  }) : _client = client ?? http.Client(),
       _baseUrl = baseUrl,
       _appToken = appToken;
  final SharedPreferences preferences;
  final http.Client _client;
  final String? _baseUrl;
  final String _appToken;
  final Map<String, Json> _memory = {};
  final Map<String, Future<Json>> _pending = {};
  final Map<String, Future<AnimeDetail>> _details = {};
  final Set<String> _blocked = {};
  final Set<String> _safe = {};
  Future<void>? _filterReady;
  String _mode = 'anime';

  String get mode => _mode;
  set mode(String value) {
    if (_mode == value) return;
    _mode = value;
    _memory.clear();
    _blocked.clear();
    _safe.clear();
    _filterReady = null;
    _details.clear();
  }

  static const _prefixMode = {
    'donghua': 'dh--',
    'manga': 'mg--',
    'manhwa': 'mw--',
    'manhua': 'mh--',
  };

  bool get komik => const ['manga', 'manhwa', 'manhua'].contains(_mode);
  String _polos(String slug) {
    for (final p in _prefixMode.values) {
      if (slug.startsWith(p)) return slug.substring(p.length);
    }
    return slug;
  }

  Anime _tandaiAnime(Anime a, String m) => m == 'anime'
      ? a
      : Anime(
          slug: _tandaiUntuk(a.slug, m),
          title: a.title,
          titleEnglish: a.titleEnglish,
          poster: a.poster,
          type: a.type,
          score: a.score,
          episode: a.episode,
          status: a.status,
          episodeSlug: _tandaiUntuk(a.episodeSlug, m),
          source: a.source,
          synopsis: a.synopsis,
          studio: a.studio,
          genres: a.genres,
          tanggal: a.tanggal,
          totalEpisodes: a.totalEpisodes,
        );

  String get _base {
    final raw =
        _baseUrl ?? (AppConfig.backendConfigured ? AppConfig.catalogBase : '');
    var v = raw.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    return v;
  }

  /// Mode pemilik slug: awalan menentukan katalog, tanpa awalan = anime.
  static String modeSlug(String slug) {
    for (final e in _prefixMode.entries) {
      if (slug.startsWith(e.value)) return e.key;
    }
    return 'anime';
  }

  String _tandaiUntuk(String slug, String mode) {
    final p = _prefixMode[mode] ?? '';
    if (slug.isEmpty || p.isEmpty || modeSlug(slug) != 'anime') return slug;
    return '$p$slug';
  }

  String _baseUntuk(String mode) {
    if (mode == 'anime') return _base;
    final root = _base.replaceFirst(RegExp(r'/anime$'), '');
    return '$root/$mode';
  }

  Uri uri(String path, [Map<String, String> query = const {}, String? mode]) =>
      Uri.parse('${_baseUntuk(mode ?? _mode)}/$path').replace(
        // Tanpa `source` dan tanpa kunci katalog: keduanya urusan server.
        queryParameters: query.isEmpty ? null : query,
      );

  Future<Json> request(
    String path, {
    Map<String, String> query = const {},
    bool fresh = false,
    bool cache = true,
    Duration ttl = const Duration(minutes: 10),
    String? mode,
  }) async {
    final m = mode ?? _mode;
    // Cache identifiers intentionally do not contain API credentials.
    final key = 'catalog:$m:$path:${Uri(queryParameters: query).query}';
    if (!fresh && cache) {
      final local = _memory[key] ?? _read(key);
      if (local != null &&
          DateTime.now().millisecondsSinceEpoch - intOf(local['at']) <
              ttl.inMilliseconds) {
        return objectOf(local['body']);
      }
    }
    if (_pending.containsKey(key)) return _pending[key]!;
    final work = _fetch(path, query, key, cache, fresh, m);
    _pending[key] = work;
    try {
      return await work;
    } finally {
      _pending.remove(key);
    }
  }

  Json? _read(String key) {
    try {
      final raw = preferences.getString(key);
      return raw == null ? null : objectOf(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<Json> _fetch(
    String path,
    Map<String, String> query,
    String key,
    bool cache,
    bool fresh,
    String mode,
  ) async {
    try {
      if (_base.isEmpty) {
        throw const AppFailure(
          'Alamat server Kyora belum disertakan saat build aplikasi.',
        );
      }
      final response = await _client
          .get(
            uri(path, query, mode),
            headers: {
              'Accept': 'application/json',
              'User-Agent': AppConfig.apiUserAgent,
              // Rute /anime/* di belakang gerbang token bersama backend.
              if (_appToken.isNotEmpty) 'x-kyora-token': _appToken,
              if (!cache || fresh) 'Cache-Control': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 35));
      if (response.statusCode != 200) {
        throw AppFailure(
          response.statusCode == 429
              ? 'Katalog sedang sibuk. Tunggu sebentar lalu coba lagi.'
              : 'Katalog belum bisa dimuat. Coba lagi.',
          status: response.statusCode,
        );
      }
      final result = objectOf(jsonDecode(response.body));
      if (result['success'] == false) {
        throw const AppFailure('Data belum tersedia. Coba lagi nanti.');
      }
      if (cache) {
        final entry = <String, dynamic>{
          'at': DateTime.now().millisecondsSinceEpoch,
          'body': result,
        };
        _memory[key] = entry;
        await preferences.setString(key, jsonEncode(entry));
        // Bound persistent catalogue storage, unlike an unlimited URL cache.
        final keys = preferences
            .getKeys()
            .where((k) => k.startsWith('catalog:'))
            .toList();
        if (keys.length > 160) {
          keys.sort(
            (a, b) => intOf(_read(a)?['at']).compareTo(intOf(_read(b)?['at'])),
          );
          for (final stale in keys.take(keys.length - 160)) {
            await preferences.remove(stale);
          }
        }
      }
      return result;
    } catch (error) {
      final old = cache ? _memory[key] ?? _read(key) : null;
      if (old != null) return objectOf(old['body']);
      if (error is AppFailure) rethrow;
      throw const AppFailure(
        'Koneksi terputus. Periksa internet lalu coba lagi.',
      );
    }
  }

  Future<List<Anime>> filter(List<Anime> items) async {
    _filterReady ??= _loadBlocked();
    await _filterReady;
    // Six concurrent detail reads, as in the Kotlin filter. Failures never mark a
    // title safe; the detail gate always repeats the authoritative check.
    final candidates = items
        .where(
          (a) =>
              !_blocked.contains(a.slug) &&
              !_blocked.contains(_polos(a.slug)) &&
              !a.title.startsWith('[18+]'),
        )
        .toList();
    for (var i = 0; i < candidates.length; i += 6) {
      await Future.wait(
        candidates.skip(i).take(6).map((anime) async {
          if (_safe.contains(anime.slug)) return;
          if (modeSlug(anime.slug) != 'anime') return;
          try {
            final detail = await _detail(anime.slug);
            if (detail.isExplicit) {
              _blocked.add(anime.slug);
            } else {
              _safe.add(anime.slug);
            }
          } catch (_) {
            /* Retry when opening detail, not a safety approval. */
          }
        }),
      );
    }
    return candidates.where((a) => !_blocked.contains(a.slug)).toList();
  }

  Future<void> _loadBlocked() async {
    _blocked.addAll(preferences.getStringList('blocked-slugs') ?? []);
    try {
      for (var page = 1; page <= 12; page++) {
        final data = CatalogPage.fromJson(
          await request('genre/hentai', query: {'page': '$page'}),
          requestedPage: page,
        );
        _blocked.addAll(data.items.map((a) => a.slug));
        if (!data.hasNext) break;
      }
      await preferences.setStringList('blocked-slugs', _blocked.toList());
    } catch (_) {
      /* Cached block list remains in effect when offline. */
    }
  }

  Future<CatalogPage> list(
    String actionIn, {
    int page = 1,
    String? query,
    bool refresh = false,
  }) async {
    final action = switch (actionIn) {
      'recent-updates' => 'ongoing',
      'hype' => 'popular',
      'anime-list' => 'completed',
      _ => actionIn,
    };
    final m = _mode;
    final params = <String, String>{
      'page': '$page',
      if (query != null && query.isNotEmpty) 'q': query,
      if (action == 'recommended') 'orderby': 'rating',
    };
    var result = CatalogPage.fromJson(
      await request(action, fresh: refresh, query: params),
      requestedPage: page,
    );
    if (action == 'search' && page == 1 && result.items.isEmpty) {
      result = CatalogPage.fromJson(
        await request(action, fresh: true, query: params),
        requestedPage: page,
      );
    }
    final safe = await filter([
      for (final a in result.items) _tandaiAnime(a, m),
    ]);
    result.items
      ..clear()
      ..addAll(safe);
    return result;
  }

  Future<CatalogPage> byType(String slug, {int page = 1}) =>
      list('type/${Uri.encodeComponent(slug)}', page: page);

  /// A–Z: endpoint `az` sudah tidak ada, jadi beberapa halaman pencarian dibaca
  /// lalu disaring berdasarkan huruf awal judul.
  Future<CatalogPage> byLetter(String letter, {int page = 1}) async {
    final huruf = letter.trim().isEmpty ? '#' : letter.trim().substring(0, 1);
    final kueri = huruf == '#' ? '0' : huruf;
    bool cocok(Anime a) {
      final t = a.title.trim();
      if (t.isEmpty) return false;
      final first = t[0];
      if (huruf == '#') return !RegExp(r'[A-Za-z]').hasMatch(first);
      return first.toLowerCase() == huruf.toLowerCase();
    }

    final hasil = <Anime>[];
    var p = page;
    var lanjut = true;
    var dibaca = 0;
    var next = 0;
    while (hasil.length < 12 && lanjut && dibaca < 4) {
      final hal = await list('search', page: p, query: kueri);
      hasil.addAll(hal.items.where(cocok));
      lanjut = hal.hasNext;
      next = hal.nextPage;
      p++;
      dibaca++;
    }
    final unik = {for (final a in hasil) a.slug: a}.values.toList();
    return CatalogPage.fromJson({
      'data': unik.map((a) => a.toJson()).toList(),
      'page': page,
      'pagination': {'next_page': lanjut ? next : 0},
    }, requestedPage: page);
  }

  Future<List<Genre>> genres() async =>
      objectsOf((await request('genres'))['data'])
          .map(Genre.fromJson)
          .where(
            (g) =>
                g.slug.isNotEmpty &&
                !'${g.slug} ${g.name}'.toLowerCase().contains('hentai'),
          )
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  Future<AnimeDetail> _detail(String slug, {bool fresh = false}) {
    if (_details.containsKey(slug)) return _details[slug]!;
    final m = modeSlug(slug);
    final work = () async {
      try {
        final raw = AnimeDetail.fromJson(
          objectOf(
            (await request(
              'detail/${Uri.encodeComponent(_polos(slug))}',
              fresh: fresh,
              query: fresh ? {'refresh': 'true'} : {},
              ttl: const Duration(minutes: 3),
              mode: m,
            ))['data'],
          ),
        );
        if (m == 'anime') return raw;
        Map<String, dynamic> markAnime(Anime a) {
          final json = a.toJson();
          json['slug'] = _tandaiUntuk(a.slug, m);
          if (a.episodeSlug.isNotEmpty) {
            json['episode_slug'] = _tandaiUntuk(a.episodeSlug, m);
          }
          return json;
        }

        return AnimeDetail.fromJson({
          ...raw.metadata,
          'slug': _tandaiUntuk(raw.anime.slug, m),
          'episode_slug': _tandaiUntuk(raw.anime.episodeSlug, m),
          'episodes': [
            for (final e in raw.episodes)
              {
                'slug': _tandaiUntuk(e.slug, m),
                'title': e.title,
                'episode_number': e.number,
              },
          ],
          'related_anime': raw.related.map(markAnime).toList(),
          'recommendations': raw.recommendations.map(markAnime).toList(),
        });
      } finally {
        _details.remove(slug);
      }
    }();
    _details[slug] = work;
    return work;
  }

  Future<AnimeDetail> detail(String slug) async {
    final value = await _detail(slug, fresh: true);
    if (value.isExplicit || _blocked.contains(slug)) {
      _blocked.add(slug);
      throw const AppFailure('Judul ini tidak tersedia di Kyora.');
    }
    return value;
  }

  Future<EpisodeVideo> episode(String slug) async {
    final m = modeSlug(slug);
    final path = 'episode/${Uri.encodeComponent(_polos(slug))}';
    Json response;
    try {
      response = await request(
        path,
        mode: m,
        cache: false,
        query: {
          'refresh': 'true',
          '_t': '${DateTime.now().millisecondsSinceEpoch}',
        },
      );
    } catch (_) {
      response = await request(
        path,
        mode: m,
        cache: false,
        query: {'_t': '${DateTime.now().millisecondsSinceEpoch}'},
      );
    }
    return EpisodeVideo.fromJson(objectOf(response['data']));
  }

  Future<ChapterPage> chapter(String slug) async {
    final raw = await request(
      'chapter/${Uri.encodeComponent(_polos(slug))}',
      cache: true,
      ttl: const Duration(minutes: 30),
      mode: modeSlug(slug),
    );
    final data = objectOf(raw['data']);
    final nav = objectOf(data['navigation']);
    final m = modeSlug(slug);
    String? tandai(String key) {
      final s = textOf(nav[key]);
      return s.isEmpty ? null : _tandaiUntuk(s, m);
    }

    return ChapterPage.fromJson({
      ...data,
      'navigation': {
        'prev_chapter': tandai('prev_chapter'),
        'next_chapter': tandai('next_chapter'),
      },
    });
  }

  Future<List<ScheduleDay>> schedule() async {
    final m = _mode;
    // Katalog komik tidak punya endpoint jadwal: disusun dari waktu update
    // daftar ongoing (Kotlin `VelyApi.rilisTerbaru`).
    if (komik) return _rilisTerbaru(m);
    final raw = objectsOf((await request('schedule', mode: m))['data']);
    for (final day in raw) {
      day['items'] = [
        for (final item in objectsOf(day['items']))
          {
            ...item,
            'slug': _tandaiUntuk(textOf(item['slug']), m),
            // Jadwal donghua menyertakan jam tayang, ditampilkan di tempat
            // tanggal (Kotlin `parseSchedule`).
            if (textOf(item['time']).isNotEmpty) 'aired': textOf(item['time']),
          },
      ];
    }
    return raw
        .map(ScheduleDay.fromJson)
        .where((d) => d.day.isNotEmpty)
        .toList();
  }

  /// Rilis chapter 7 hari terakhir dari `ongoing` halaman 1–4.
  /// Halaman pertama gagal = error diteruskan; halaman berikutnya gagal =
  /// berhenti dengan yang sudah terkumpul.
  Future<List<ScheduleDay>> _rilisTerbaru(String m) async {
    final semua = <Anime>[];
    for (var halaman = 1; halaman <= 4; halaman++) {
      final CatalogPage hasil;
      try {
        hasil = CatalogPage.fromJson(
          await request('ongoing', query: {'page': '$halaman'}, mode: m),
          requestedPage: halaman,
        );
      } catch (_) {
        if (halaman == 1) rethrow;
        break;
      }
      semua.addAll(hasil.items.map((a) => _tandaiAnime(a, m)));
      if (!hasil.hasNext) break;
    }
    return sintesisJadwalKomik(semua);
  }

  Future<void> clearCache() async {
    _memory.clear();
    for (final key in preferences.getKeys().where(
      (k) => k.startsWith('catalog:'),
    )) {
      await preferences.remove(key);
    }
  }

  void dispose() => _client.close();
}

/// Umur rilis dalam hari (0–6) dari teks relatif `updated`
/// ("3 jam lalu", "kemarin", "2 hari lalu"); `null` bila lebih lama dari
/// 7 hari atau tidak terbaca. Port `umurHari` Kotlin.
int? umurHariRilis(String teks) {
  final t = teks.toLowerCase();
  if (t.contains('detik') ||
      t.contains('menit') ||
      t.contains('jam') ||
      t.contains('baru')) {
    return 0;
  }
  if (t.contains('kemarin')) return 1;
  final n = int.tryParse(RegExp(r'(\d+)\s*hari').firstMatch(t)?[1] ?? '');
  return (n != null && n >= 0 && n <= 6) ? n : null;
}

/// Kelompokkan rilis komik per hari, umur menaik (hari ini dulu), nama hari
/// Indonesia diturunkan dari [sekarang]. Duplikat slug dibuang, urutan
/// sumber dipertahankan di dalam hari.
List<ScheduleDay> sintesisJadwalKomik(List<Anime> semua, {DateTime? sekarang}) {
  const namaHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  final kini = sekarang ?? DateTime.now();
  final terlihat = <String>{};
  final perUmur = <int, List<Anime>>{};
  for (final a in semua) {
    if (!terlihat.add(a.slug)) continue;
    final umur = umurHariRilis(a.tanggal);
    if (umur == null) continue;
    perUmur.putIfAbsent(umur, () => []).add(a);
  }
  final umurUrut = perUmur.keys.toList()..sort();
  return [
    for (final umur in umurUrut)
      () {
        final nama = namaHari[(kini.weekday - 1 - umur) % 7];
        final daftar = perUmur[umur]!;
        return ScheduleDay(
          day: nama,
          slug: nama.toLowerCase(),
          count: daftar.length,
          items: daftar,
        );
      }(),
  ];
}
