import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import 'models.dart';

class CatalogApi {
  CatalogApi(this.preferences, {http.Client? client})
    : _client = client ?? http.Client();
  final SharedPreferences preferences;
  final http.Client _client;
  final Map<String, Json> _memory = {};
  final Map<String, Future<Json>> _pending = {};
  final Map<String, Future<AnimeDetail>> _details = {};
  final Set<String> _blocked = {};
  final Set<String> _safe = {};
  Future<void>? _filterReady;

  Uri uri(String path, [Map<String, String> query = const {}]) =>
      Uri.parse('${AppConfig.catalogBase}/$path').replace(
        queryParameters: {
          ...query,
          'source': AppConfig.source,
          if (AppConfig.catalogKey.isNotEmpty) 'key': AppConfig.catalogKey,
        },
      );

  Future<Json> request(
    String path, {
    Map<String, String> query = const {},
    bool fresh = false,
    bool cache = true,
    Duration ttl = const Duration(minutes: 10),
  }) async {
    // Cache identifiers intentionally do not contain API credentials.
    final key = 'catalog:$path:${Uri(queryParameters: query).query}';
    if (!fresh && cache) {
      final local = _memory[key] ?? _read(key);
      if (local != null &&
          DateTime.now().millisecondsSinceEpoch - intOf(local['at']) <
              ttl.inMilliseconds) {
        return objectOf(local['body']);
      }
    }
    if (_pending.containsKey(key)) return _pending[key]!;
    final work = _fetch(path, query, key, cache, fresh);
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
  ) async {
    try {
      final response = await _client
          .get(
            uri(path, query),
            headers: {
              'Accept': 'application/json',
              'User-Agent': 'Kyora/1.0 (Android)',
              if (AppConfig.catalogKey.isNotEmpty)
                'X-API-Key': AppConfig.catalogKey,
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
          (a) => !_blocked.contains(a.slug) && !a.title.startsWith('[18+]'),
        )
        .toList();
    for (var i = 0; i < candidates.length; i += 6) {
      await Future.wait(
        candidates.skip(i).take(6).map((anime) async {
          if (_safe.contains(anime.slug)) return;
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
    String action, {
    int page = 1,
    String? query,
    bool refresh = false,
  }) async {
    var result = CatalogPage.fromJson(
      await request(
        action,
        fresh: refresh,
        query: {'page': '$page', 'q': ?query},
      ),
      requestedPage: page,
    );
    if (action == 'search' && page == 1 && result.items.isEmpty) {
      result = CatalogPage.fromJson(
        await request(
          action,
          fresh: true,
          query: {'page': '$page', 'q': query ?? ''},
        ),
        requestedPage: page,
      );
    }
    final safe = await filter(result.items);
    result.items
      ..clear()
      ..addAll(safe);
    return result;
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
    final work = () async {
      try {
        return AnimeDetail.fromJson(
          objectOf(
            (await request(
              'detail/${Uri.encodeComponent(slug)}',
              fresh: fresh,
              query: fresh ? {'refresh': 'true'} : {},
              ttl: const Duration(minutes: 3),
            ))['data'],
          ),
        );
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
    Json response;
    try {
      response = await request(
        'episode/${Uri.encodeComponent(slug)}',
        cache: false,
        query: {
          'refresh': 'true',
          '_t': '${DateTime.now().millisecondsSinceEpoch}',
        },
      );
    } catch (_) {
      response = await request(
        'episode/${Uri.encodeComponent(slug)}',
        cache: false,
        query: {'_t': '${DateTime.now().millisecondsSinceEpoch}'},
      );
    }
    return EpisodeVideo.fromJson(objectOf(response['data']));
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
