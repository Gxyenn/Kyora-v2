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
  String _mode = 'anime';

  String get mode => _mode;
  set mode(String value) {
    if (_mode == value) return;
    _mode = value;
    _memory.clear();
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
      : a.copyWith(
          slug: _tandaiUntuk(a.slug, m),
          episodeSlug: _tandaiUntuk(a.episodeSlug, m),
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

  /// Saringan judul dewasa dari field yang **sudah ada di payload daftar**
  /// saja (`explicit`/`age_rating`/genre/awalan `[18+]`, lihat
  /// [Anime.isExplicit]). Keputusan paritas: Kotlin tidak menyaring daftar
  /// dan tidak pernah fetch detail per judul; biaya lama Flutter (detail
  /// tiap judul + 12 halaman genre hentai untuk blocklist) dihapus. Judul
  /// tanpa penanda di payload daftar lolos di daftar, gerbang detail tetap
  /// memeriksa payload detailnya sendiri.
  List<Anime> filter(List<Anime> items) =>
      items.where((a) => !a.isExplicit).toList();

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
    // Mode dipaku selama satu panggilan: ganti mode di tengah request
    // (mis. pencarian kosong lalu coba fresh) tidak boleh membuat
    // request kedua pergi ke endpoint mode baru tetapi hasilnya ditandai
    // slug mode lama.
    var result = CatalogPage.fromJson(
      await request(action, fresh: refresh, query: params, mode: m),
      requestedPage: page,
    );
    if (action == 'search' && page == 1 && result.items.isEmpty) {
      result = CatalogPage.fromJson(
        await request(action, fresh: true, query: params, mode: m),
        requestedPage: page,
      );
    }
    final safe = filter([for (final a in result.items) _tandaiAnime(a, m)]);
    result.items
      ..clear()
      ..addAll(safe);
    return result;
  }

  Future<CatalogPage> byType(String slug, {int page = 1}) =>
      list('type/${Uri.encodeComponent(slug)}', page: page);

  /// Jelajah tipe persis Kotlin: katalog komik tidak punya endpoint tipe,
  /// pilihannya daftar yang tersedia (`ongoing`/`completed`/`popular`).
  Future<CatalogPage> jelajahTipe(String slug, {int page = 1}) =>
      komik ? list(slug, page: page) : byType(slug, page: page);

  /// A–Z: endpoint `az` sudah tidak ada, jadi beberapa halaman pencarian
  /// dibaca lalu disaring berdasarkan huruf awal judul (port `byLetter`
  /// Kotlin persis): huruf pertama label yang dipakai ("0-9" -> '0',
  /// "#" -> kueri '0' + judul diawali non-huruf), baca sampai terkumpul
  /// 12 judul / 4 halaman pencarian / halaman terakhir.
  Future<CatalogPage> byLetter(String letter, {int page = 1}) async {
    final huruf = letter.trim().isEmpty ? '' : letter.trim().substring(0, 1);
    final kueri = (huruf == '#' || huruf.isEmpty) ? '0' : huruf;
    bool cocok(Anime a) {
      final t = a.title.trim();
      if (t.isEmpty) return false;
      if (huruf == '#' || huruf.isEmpty) {
        return !RegExp(r'[A-Za-z]').hasMatch(t[0]);
      }
      return t.toLowerCase().startsWith(huruf.toLowerCase());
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
    return CatalogPage(
      items: gabungUnikAnime(const [], hasil),
      page: page,
      nextPage: lanjut ? next : 0,
    );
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
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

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
    if (value.isExplicit) {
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

    final komik = objectOf(data['comic']);
    return ChapterPage.fromJson({
      ...data,
      'navigation': {
        'prev_chapter': tandai('prev_chapter'),
        'next_chapter': tandai('next_chapter'),
      },
      // Slug seri + daftar chapter ditandai mode yang sama supaya
      // manifes unduhan/reader offline tidak nyangkut ke katalog anime.
      'comic': {...komik, 'slug': _tandaiUntuk(textOf(komik['slug']), m)},
      'all_chapters': [
        for (final e in objectsOf(data['all_chapters']))
          {...e, 'slug': _tandaiUntuk(textOf(e['slug']), m)},
      ],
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
    // Jadwal ikut aturan saringan yang sama dengan daftar katalog:
    // hanya field eksplisit di payload, tanpa fetch detail per judul.
    return [
      for (final d
          in raw.map(ScheduleDay.fromJson).where((d) => d.day.isNotEmpty))
        () {
          final items = filter(d.items);
          return ScheduleDay(
            day: d.day,
            slug: d.slug,
            count: items.length,
            items: items,
          );
        }(),
    ];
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
    return sintesisJadwalKomik(filter(semua));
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

/// Pilihan jelajah tipe per mode konten — port `opsiTipe()` Kotlin.
List<(String, String)> opsiTipeKatalog(String mode) => switch (mode) {
  'manga' || 'manhwa' || 'manhua' => const [
    ('ongoing', 'Ongoing'),
    ('completed', 'Completed'),
    ('popular', 'Popular'),
  ],
  'donghua' => const [
    ('donghua', 'Donghua'),
    ('movie', 'Movie'),
    ('ova', 'OVA'),
    ('ona', 'ONA'),
    ('special', 'Special'),
  ],
  _ => const [
    ('tv', 'TV Series'),
    ('movie', 'Movie'),
    ('ova', 'OVA'),
    ('ona', 'ONA'),
    ('special', 'Special'),
  ],
};

/// State paging tak hingga daftar katalog — port `Pager` Kotlin, ditambah
/// dedup slug dan error halaman berikut yang bisa dicoba lagi (Kotlin
/// berhenti diam-diam; tugas paritas meminta retry).
///
/// Satu pager per kata kunci/pilihan: pemuatan lama yang telat selesai
/// dibuang lewat nomor generasi, tidak menimpa hasil terbaru. Halaman yang
/// kosong/duplikat semua (mis. tersaring filter payload) otomatis lanjut ke
/// halaman berikut, dibatasi [maksHalamanSekaliJalan] supaya server yang
/// selalu membalas sama tidak berputar selamanya.
class PagerKatalog {
  PagerKatalog(this._muat, {this.onChanged});

  final Future<CatalogPage> Function(int page) _muat;
  final void Function()? onChanged;

  static const int maksHalamanSekaliJalan = 8;

  List<Anime> items = [];
  bool loading = false;
  bool loadingMore = false;
  bool hasMore = true;
  Object? error;
  Object? errorMore;
  int _nextPage = 1;
  int _generation = 0;

  void _beriTahu() => onChanged?.call();

  /// Muat ulang dari halaman pertama. Kegagalan saat daftar sudah terisi
  /// diabaikan diam-diam (isi lama tetap tampil, persis Kotlin).
  Future<void> refresh() async {
    final gen = ++_generation;
    loading = true;
    error = null;
    errorMore = null;
    _beriTahu();
    try {
      var page = 1;
      var hasil = await _muat(page);
      if (gen != _generation) return;
      var terkumpul = gabungUnikAnime(const [], hasil.items);
      var dibaca = 1;
      while (terkumpul.isEmpty &&
          hasil.hasNext &&
          dibaca < maksHalamanSekaliJalan) {
        page = hasil.nextPage;
        hasil = await _muat(page);
        if (gen != _generation) return;
        terkumpul = gabungUnikAnime(terkumpul, hasil.items);
        dibaca++;
      }
      items = terkumpul;
      hasMore = hasil.hasNext;
      _nextPage = hasil.nextPage;
    } catch (e) {
      if (gen != _generation) return;
      if (items.isEmpty) {
        error = e;
        hasMore = false;
      }
    } finally {
      if (gen == _generation) {
        loading = false;
        _beriTahu();
      }
    }
  }

  /// Muat halaman berikut; dipanggil pemicu gulir dekat ujung daftar.
  /// Berhenti di halaman terakhir (`hasNext` false) dan tidak jalan ganda.
  Future<void> loadMore() async {
    if (loading || loadingMore || !hasMore) return;
    final gen = _generation;
    loadingMore = true;
    errorMore = null;
    _beriTahu();
    try {
      var dibaca = 0;
      var bertambah = 0;
      while (bertambah == 0 && hasMore && dibaca < maksHalamanSekaliJalan) {
        final hasil = await _muat(_nextPage);
        if (gen != _generation) return;
        final sebelum = items.length;
        items = gabungUnikAnime(items, hasil.items);
        bertambah = items.length - sebelum;
        hasMore = hasil.hasNext;
        _nextPage = hasil.nextPage;
        dibaca++;
        _beriTahu();
      }
    } catch (e) {
      if (gen != _generation) return;
      // Daftar yang sudah tampil tidak dihapus; hasMore tetap benar supaya
      // tombol coba lagi di footer mengulang halaman yang sama.
      errorMore = e;
    } finally {
      if (gen == _generation) {
        loadingMore = false;
        _beriTahu();
      }
    }
  }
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
