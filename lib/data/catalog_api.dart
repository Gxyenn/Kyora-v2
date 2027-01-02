import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import 'cache_swr.dart';
import 'extra_models.dart';
import 'models.dart';

class CatalogApi {
  CatalogApi(
    this.preferences, {
    http.Client? client,
    String? baseUrl,
    String appToken = AppConfig.cloudToken,
    DateTime Function()? sekarang,
  }) : _client = client ?? http.Client(),
       _baseUrl = baseUrl,
       _appToken = appToken,
       _sekarang = sekarang ?? DateTime.now {
    _memory = CacheLru(maksEntri: 120, sekarang: _sekarang);
    _episodeCache = CacheLru(
      maksEntri: 24,
      ttl: ttlStream,
      sekarang: _sekarang,
    );
  }
  final SharedPreferences preferences;
  final http.Client _client;
  final String? _baseUrl;
  final String _appToken;
  final DateTime Function() _sekarang;

  /// TTL katalog yang dipertahankan/diselaraskan: daftar 10 menit,
  /// detail 3 menit, chapter 30 menit, URL stream maks 30 menit
  /// (token stream kedaluwarsa ±1 jam, jadi 30 menit memberi margin).
  static const ttlDaftar = Duration(minutes: 10);
  static const ttlDetail = Duration(minutes: 3);
  static const ttlChapter = Duration(minutes: 30);
  static const ttlStream = Duration(minutes: 30);

  // Memori dibatasi 120 entri (cermin LruCache Kotlin); disk 160 entri.
  late final CacheLru<String, Json> _memory;
  final Map<String, Future<Json>> _pending = {};
  final Map<String, Future<AnimeDetail>> _details = {};

  /// URL stream hanya di memori (maks 24 episode, [ttlStream]) — tidak
  /// pernah ditulis ke disk karena membawa token yang bisa kedaluwarsa.
  late final CacheLru<String, EpisodeVideo> _episodeCache;
  final Map<String, Future<EpisodeVideo>> _episodePending = {};
  String _mode = 'anime';

  // Ruang akun (uid+generasi) dari AppState: ganti ruang membuang cache
  // memori + stream. Cache disk katalog bersifat publik (tanpa data
  // akun) dan tetap dibersihkan penuh saat logout lewat [clearCache].
  String? _cacheUid;
  int _cacheGenerasi = -1;
  void aturRuangCache(String? uid, int generasi) {
    if (uid == _cacheUid && generasi == _cacheGenerasi) return;
    _cacheUid = uid;
    _cacheGenerasi = generasi;
    _memory.bersihkan();
    _episodeCache.bersihkan();
    // Permintaan yang masih jalan milik ruang lama tidak dipakai ulang.
    _pending.clear();
    _details.clear();
    _episodePending.clear();
  }

  bool _ruangSama(String? uid, int generasi) =>
      uid == _cacheUid && generasi == _cacheGenerasi;

  /// Mode konten yang bisa dipilih pengguna.
  /// Nilai asing/legacy dari penyimpanan jatuh ke `anime`, bukan 404.
  static const modeDidukung = [
    'anime',
    'donghua',
    'film',
    'manga',
    'manhwa',
    'manhua',
  ];
  static String normalisasiMode(String? value) {
    final m = value?.trim().toLowerCase() ?? '';
    return modeDidukung.contains(m) ? m : 'anime';
  }

  static bool isKomikMode(String mode) =>
      const ['manga', 'manhwa', 'manhua'].contains(mode);

  /// Slug chapter komik (bukan donghua): penentu Reader vs Watch.
  static bool slugKomik(String slug) => isKomikMode(modeSlug(slug));

  String get mode => _mode;
  set mode(String value) {
    final m = normalisasiMode(value);
    if (_mode == m) return;
    _mode = m;
    _memory.bersihkan();
    _details.clear();
  }

  static const _prefixMode = {
    'donghua': 'dh--',
    'film': 'fm--',
    'manga': 'mg--',
    'manhwa': 'mw--',
    'manhua': 'mh--',
  };

  bool get komik => isKomikMode(_mode);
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

  Uri uri(String path, [Map<String, String> query = const {}, String? mode]) {
    // Parameter legacy `source`/`src`/`provider` membuat VelyDocs v3
    // membalas 404; kunci katalog urusan server dan tidak pernah dikirim
    // klien. Saring di satu-satunya pembangun URL katalog ini.
    final bersih = Map<String, String>.of(query)
      ..removeWhere(
        (k, _) => const {
          'source',
          'src',
          'provider',
          'key',
          'apikey',
          'api_key',
        }.contains(k.toLowerCase()),
      );
    return Uri.parse(
      '${_baseUntuk(normalisasiMode(mode ?? _mode))}/$path',
    ).replace(queryParameters: bersih.isEmpty ? null : bersih);
  }

  Future<Json> request(
    String path, {
    Map<String, String> query = const {},
    bool fresh = false,
    bool cache = true,
    Duration ttl = ttlDaftar,
    String? mode,
  }) async {
    final m = normalisasiMode(mode ?? _mode);
    // Cache identifiers intentionally do not contain API credentials.
    // `refresh` bukan identitas data: hasil refresh harus memperbarui
    // entri cache yang sama dengan request normal berikutnya.
    final keyQuery = Map<String, String>.of(query)..remove('refresh');
    final key = 'catalog:$m:$path:${Uri(queryParameters: keyQuery).query}';
    if (!fresh && cache) {
      final local = _memory.ambil(key) ?? _read(key);
      if (local != null &&
          _sekarang().millisecondsSinceEpoch - intOf(local['at']) <
              ttl.inMilliseconds) {
        return objectOf(local['body']);
      }
    }
    // Request fresh tidak ikut antrean request normal yang sedang jalan
    // (hasilnya bisa dari cache upstream lama).
    final pendingKey = fresh ? '$key#fresh' : key;
    if (_pending.containsKey(pendingKey)) return _pending[pendingKey]!;
    final work = _fetch(path, query, key, cache, fresh, m);
    _pending[pendingKey] = work;
    try {
      return await work;
    } finally {
      _pending.remove(pendingKey);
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
        // Bedakan penyebabnya dari kode server Kyora: katalog belum
        // diatur (API key VelyDocs kosong), key ditolak, VelyDocs tidak
        // terjangkau, atau judul/episode memang tidak ada. Body upstream
        // tidak digemakan ke UI/log, hanya kodenya yang dibaca.
        var kode = '';
        try {
          kode = '${objectOf(jsonDecode(response.body))['code'] ?? ''}';
        } catch (_) {}
        throw AppFailure(switch (kode) {
          'katalog_belum_diatur' =>
            'Katalog belum diatur di server. Developer perlu mengisi '
                'API key VelyDocs di panel server.',
          'katalog_key_ditolak' =>
            'API key katalog di server ditolak. Developer perlu '
                'memeriksanya di panel server.',
          'katalog_tidak_terjangkau' =>
            'Katalog sedang tidak bisa dihubungi. Coba lagi nanti.',
          _ => switch (response.statusCode) {
            400 => 'Permintaan katalog tidak valid.',
            401 || 403 => 'Judul ini tidak tersedia di Kyora.',
            404 => 'Judul atau episode ini tidak ditemukan.',
            429 => 'Katalog sedang sibuk. Tunggu sebentar lalu coba lagi.',
            502 ||
            503 => 'Katalog sedang tidak bisa dihubungi. Coba lagi nanti.',
            _ => 'Katalog belum bisa dimuat. Coba lagi.',
          },
        }, status: response.statusCode);
      }
      final result = objectOf(jsonDecode(response.body));
      if (result['success'] == false) {
        throw const AppFailure('Data belum tersedia. Coba lagi nanti.');
      }
      if (cache) {
        final entry = <String, dynamic>{
          'at': _sekarang().millisecondsSinceEpoch,
          'body': result,
        };
        _memory.simpan(key, entry);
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
      final old = cache ? _memory.intip(key) ?? _read(key) : null;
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
    String? mode,
    String? orderby,
    int? year,
    String? sort,
    String? season,
    String? format,
  }) async {
    final action = switch (actionIn) {
      'recent-updates' => 'ongoing',
      'hype' => 'popular',
      'anime-list' => 'completed',
      _ => actionIn,
    };
    final m = normalisasiMode(mode ?? _mode);
    // VelyDocs film memakai nama daftar sendiri. Baru film, belum serial TV.
    final rute = m != 'film'
        ? action
        : switch (action) {
            'ongoing' => 'latest',
            'completed' => 'top-rated',
            'recommended' => 'trending',
            _ => action,
          };
    final params = <String, String>{
      'page': '$page',
      if (m == 'film') 'type': 'movie',
      if (query != null && query.isNotEmpty) 'q': query,
      // `orderby` hanya ada di recommended anime/donghua v3; komik tidak.
      if (action == 'recommended' && !isKomikMode(m) && m != 'film')
        'orderby':
            const {'rating', 'views', 'latest', 'title'}.contains(orderby)
            ? orderby!
            : 'rating',
      // Parameter upcoming hanya untuk anime/upcoming (dokumentasi
      // VelyDocs); mode/aksi lain tidak dikirimi supaya tidak 400.
      if (action == 'upcoming' && m == 'anime') ...{
        if (year != null && year >= 2020 && year <= 2035) 'year': '$year',
        'sort': const {'popular', 'date', 'hype'}.contains(sort)
            ? sort!
            : 'popular',
        if (const {
          'winter',
          'spring',
          'summer',
          'fall',
        }.contains(season?.toLowerCase()))
          'season': season!.toLowerCase(),
        if (const {
          'tv',
          'movie',
          'ona',
          'ova',
          'special',
        }.contains(format?.toLowerCase()))
          'format': format!.toLowerCase(),
      },
      // Refresh harus sampai ke upstream (bypass cache VelyDocs), bukan
      // hanya melewati cache lokal klien.
      if (refresh) 'refresh': 'true',
    };
    // Mode dipaku selama satu panggilan: ganti mode di tengah request
    // (mis. pencarian kosong lalu coba fresh) tidak boleh membuat
    // request kedua pergi ke endpoint mode baru tetapi hasilnya ditandai
    // slug mode lama.
    var result = CatalogPage.fromJson(
      await request(rute, fresh: refresh, query: params, mode: m),
      requestedPage: page,
    );
    if (action == 'search' && page == 1 && result.items.isEmpty && !refresh) {
      result = CatalogPage.fromJson(
        await request(
          rute,
          fresh: true,
          query: {...params, 'refresh': 'true'},
          mode: m,
        ),
        requestedPage: page,
      );
    }
    final safe = filter([for (final a in result.items) _tandaiAnime(a, m)]);
    result.items
      ..clear()
      ..addAll(safe);
    return result;
  }

  Future<CatalogPage> byType(
    String slug, {
    int page = 1,
    String? mode,
    bool refresh = false,
  }) => list(
    'type/${Uri.encodeComponent(slug)}',
    page: page,
    mode: mode,
    refresh: refresh,
  );

  /// Jelajah tipe persis Kotlin: katalog komik tidak punya endpoint tipe,
  /// pilihannya daftar yang tersedia (`ongoing`/`completed`/`popular`).
  Future<CatalogPage> jelajahTipe(
    String slug, {
    int page = 1,
    String? mode,
    bool refresh = false,
  }) {
    final m = normalisasiMode(mode ?? _mode);
    return isKomikMode(m) || m == 'film'
        ? list(slug, page: page, mode: m, refresh: refresh)
        : byType(slug, page: page, mode: m, refresh: refresh);
  }

  /// A–Z: endpoint `az` sudah tidak ada, jadi beberapa halaman pencarian
  /// dibaca lalu disaring berdasarkan huruf awal judul (port `byLetter`
  /// Kotlin persis): huruf pertama label yang dipakai ("0-9" -> '0',
  /// "#" -> kueri '0' + judul diawali non-huruf), baca sampai terkumpul
  /// 12 judul / 4 halaman pencarian / halaman terakhir.
  Future<CatalogPage> byLetter(
    String letter, {
    int page = 1,
    String? mode,
    bool refresh = false,
  }) async {
    final m = normalisasiMode(mode ?? _mode);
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
      final hal = await list(
        'search',
        page: p,
        query: kueri,
        mode: m,
        refresh: refresh,
      );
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

  Future<List<Genre>> genres({String? mode, bool refresh = false}) async {
    Future<List<Genre>> ambil(bool segar) async =>
        objectsOf(
              (await request(
                'genres',
                fresh: segar,
                query: segar ? const {'refresh': 'true'} : const {},
                mode: normalisasiMode(mode ?? _mode),
              ))['data'],
            )
            .map(Genre.fromJson)
            .where(
              (g) =>
                  g.slug.isNotEmpty &&
                  !'${g.slug} ${g.name}'.toLowerCase().contains('hentai'),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final hasil = await ambil(refresh);
    // Daftar genre kosong (cache upstream kosong lama) dicoba sekali
    // lagi dengan refresh supaya upstream memuat ulang.
    if (hasil.isEmpty && !refresh) return ambil(true);
    return hasil;
  }

  /// Detail cache-first [ttlDetail]: salinan yang umurnya di bawah 3
  /// menit langsung dipakai tanpa jaringan (bolak-balik halaman tidak
  /// membakar kuota); lewat dari itu diambil segar dengan
  /// `refresh=true` menembus cache upstream; kegagalan jaringan
  /// jatuh ke salinan basi yang ada (cermin `detailTerbaru` Kotlin).
  Future<AnimeDetail> _detail(String slug) {
    if (_details.containsKey(slug)) return _details[slug]!;
    final m = modeSlug(slug);
    final kunci = 'catalog:$m:detail/${Uri.encodeComponent(_polos(slug))}:';
    final tersimpan = _memory.intip(kunci) ?? _read(kunci);
    final segar =
        tersimpan != null &&
        _sekarang().millisecondsSinceEpoch - intOf(tersimpan['at']) <
            ttlDetail.inMilliseconds;
    final fresh = !segar;
    final work = () async {
      try {
        final raw = AnimeDetail.fromJson(
          objectOf(
            (await request(
              'detail/${Uri.encodeComponent(_polos(slug))}',
              fresh: fresh,
              query: fresh ? {'refresh': 'true'} : {},
              ttl: ttlDetail,
              mode: m,
            ))['data'],
          ),
        );
        if (m == 'anime') return raw;
        if (m == 'film') return _detailFilm(raw);
        // Tandai slug pada payload mentah (bukan lewat toJson yang
        // membuang synopsis/genres/updated kartu rekomendasi v3).
        Map<String, dynamic> markCard(Json j) => {
          ...j,
          'slug': _tandaiUntuk(textOf(j['slug']), m),
          if (textOf(j['episode_slug']).isNotEmpty)
            'episode_slug': _tandaiUntuk(textOf(j['episode_slug']), m),
          if (textOf(j['latest_chapter_slug']).isNotEmpty)
            'latest_chapter_slug': _tandaiUntuk(
              textOf(j['latest_chapter_slug']),
              m,
            ),
        };
        final episodes = [
          for (final e in raw.episodes)
            {
              'slug': _tandaiUntuk(e.slug, m),
              'title': e.title,
              'episode_number': e.number,
              'chapter_number': e.number,
            },
        ];
        return AnimeDetail.fromJson({
          ...raw.metadata,
          'slug': _tandaiUntuk(raw.anime.slug, m),
          'episode_slug': _tandaiUntuk(raw.anime.episodeSlug, m),
          if (textOf(raw.metadata['latest_chapter_slug']).isNotEmpty)
            'latest_chapter_slug': _tandaiUntuk(
              textOf(raw.metadata['latest_chapter_slug']),
              m,
            ),
          'episodes': episodes,
          // `chapters` mentah ikut ditandai supaya tidak ada slug polos
          // mode lain yang tertinggal di metadata detail komik.
          'chapters': episodes,
          'related_anime': objectsOf(
            raw.metadata['related_anime'],
          ).map(markCard).toList(),
          'recommendations': objectsOf(
            raw.metadata['recommendations'],
          ).map(markCard).toList(),
        });
      } finally {
        _details.remove(slug);
      }
    }();
    _details[slug] = work;
    return work;
  }

  /// Film tidak punya episode: dibuat satu entri supaya tombol tonton,
  /// bookmark, dan halaman detail bekerja seperti mode lain.
  AnimeDetail _detailFilm(AnimeDetail raw) {
    final j = raw.metadata;
    final slug = _tandaiUntuk(textOf(j['slug']), 'film');
    String gabung(dynamic v) => v is List ? v.join(', ') : textOf(v);
    return AnimeDetail.fromJson({
      ...j,
      'slug': slug,
      'studio': gabung(j['director']),
      'duration': textOf(j['runtime']),
      'banner': textOf(j['backdrop']),
      'episodes': [
        {'slug': slug, 'title': 'Tonton Film', 'episode_number': '1'},
      ],
      'related_anime': const [],
      'recommendations': [
        for (final r in objectsOf(j['recommendations']))
          {...r, 'slug': _tandaiUntuk(textOf(r['slug']), 'film')},
      ],
    });
  }

  Future<AnimeDetail> detail(String slug) async {
    final value = await _detail(slug);
    if (value.isExplicit) {
      throw const AppFailure('Judul ini tidak tersedia di Kyora.');
    }
    return value;
  }

  /// Episode anime/donghua. [server] adalah nomor internal (di atas
  /// [offsetDub] = `?audio=dub`), diteruskan sebagai `?server=` bila pemanggil memang memilih server yang stream-nya belum
  /// ikut di response awal; tanpa itu server bawaan upstream dipakai dan
  /// seluruh `servers[]` tetap dibaca.
  ///
  /// Hasilnya di-cache **memori saja** maks [ttlStream] (URL stream
  /// membawa token kedaluwarsa ±1 jam; tidak pernah ke disk).
  /// [paksaSegar] melewati cache — dipakai pemulihan error HTTP/Coba
  /// Lagi supaya URL mati tidak disajikan lagi selama 30 menit.
  /// Permintaan bersamaan untuk episode+server yang sama digabung.
  Future<EpisodeVideo> episode(
    String slug, {
    int? server,
    bool paksaSegar = false,
  }) {
    final kunci = '$slug|${server ?? 0}';
    if (!paksaSegar) {
      final tersimpan = _episodeCache.ambil(kunci);
      if (tersimpan != null) return Future.value(tersimpan);
    }
    final kunciPending = paksaSegar ? '$kunci#segar' : kunci;
    final berjalan = _episodePending[kunciPending];
    if (berjalan != null) return berjalan;
    final uid = _cacheUid;
    final generasi = _cacheGenerasi;
    final work = () async {
      try {
        final hasil = await _ambilEpisode(
          slug,
          server: server,
          segar: paksaSegar,
        );
        if (hasil.streams.isNotEmpty && _ruangSama(uid, generasi)) {
          _episodeCache.simpan(kunci, hasil);
        }
        return hasil;
      } finally {
        _episodePending.remove(kunciPending);
      }
    }();
    _episodePending[kunciPending] = work;
    return work;
  }

  Future<EpisodeVideo> _ambilEpisode(
    String slug, {
    int? server,
    bool segar = false,
  }) async {
    final m = modeSlug(slug);
    // Film memakai rute `watch`; bentuk server/stream-nya sama.
    final path =
        '${m == 'film' ? 'watch' : 'episode'}/${Uri.encodeComponent(_polos(slug))}';
    final serverQuery = <String, String>{
      if (server != null && server > offsetDub) 'audio': 'dub',
      if (server != null && server >= 1) 'server': '${nomorServerApi(server)}',
    };
    // `refresh=true` memaksa VelyDocs scrape ulang (lambat dan rawan 502),
    // jadi hanya dipakai saat tautan lama terbukti mati. Selain itu cache
    // VelyDocs (30 menit) yang melayani.
    Json? response;
    if (segar) {
      try {
        response = await request(
          path,
          mode: m,
          cache: false,
          query: {'refresh': 'true', ...serverQuery},
        );
      } catch (_) {
        // Refresh gagal: pakai tautan dari cache upstream di bawah.
      }
    }
    response ??= await request(path, mode: m, cache: false, query: serverQuery);
    final data = objectOf(response['data']);
    if (m == 'anime') return EpisodeVideo.fromJson(data);
    if (m == 'film') return _videoFilm(data, slug);
    // Slug navigasi/seri/daftar episode donghua wajib bertanda mode,
    // kalau tidak episode berikut dicari ke katalog anime (404).
    String? tandaiNav(String key) {
      final v = textOf(objectOf(data['navigation'])[key]);
      return v.isEmpty ? null : _tandaiUntuk(v, m);
    }

    final seriKey = data.containsKey('donghua') ? 'donghua' : 'anime';
    final seri = objectOf(data[seriKey]);
    final ep = objectOf(data['episode']);
    return EpisodeVideo.fromJson({
      ...data,
      seriKey: {...seri, 'slug': _tandaiUntuk(textOf(seri['slug']), m)},
      'episode': {...ep, 'slug': _tandaiUntuk(textOf(ep['slug']), m)},
      'navigation': {
        'prev_episode': tandaiNav('prev_episode'),
        'next_episode': tandaiNav('next_episode'),
      },
      'all_episodes': [
        for (final e in objectsOf(data['all_episodes']))
          {...e, 'slug': _tandaiUntuk(textOf(e['slug']), m)},
      ],
    });
  }

  /// Film diperlakukan sebagai seri satu episode. Server embed tidak punya
  /// stream langsung, jadi tidak ditawarkan di pemutar.
  EpisodeVideo _videoFilm(Json data, String slug) {
    final film = _tandaiUntuk(_polos(slug), 'film');
    return EpisodeVideo.fromJson({
      ...data,
      'anime': {'slug': film, 'title': textOf(data['title'])},
      'episode': {'slug': film, 'number': '1'},
      'servers': [
        for (final server in objectsOf(data['servers']))
          if (parseStreams(server['streams']).isNotEmpty)
            {
              ...server,
              'headers': _headerFilm(server['headers']),
              'streams': [
                for (final s in objectsOf(server['streams']))
                  {
                    ...s,
                    // Stream tanpa header sendiri mewarisi header server.
                    'headers': _headerFilm({
                      ...parseHeaders(server['headers']),
                      ...parseHeaders(s['headers']),
                    }),
                  },
              ],
            },
      ],
      'navigation': const <String, dynamic>{},
      'all_episodes': const [],
    });
  }

  /// Header untuk CDN film. Referer/Origin host lain (mis. RubyVod) dari
  /// API dipertahankan, karena CDN-nya menolak Referer milik Morencius.
  Map<String, String> _headerFilm(dynamic asal) {
    final h = parseHeaders(asal);
    final referer = h.entries
        .where((e) => e.key.toLowerCase() == 'referer')
        .map((e) => e.value)
        .firstOrNull;
    final hostLain = referer != null && !referer.contains('morencius.com');
    h.removeWhere((k, _) {
      final key = k.toLowerCase();
      return key == 'user-agent' ||
          key == 'accept-language' ||
          (!hostLain && (key == 'referer' || key == 'origin'));
    });
    return {
      ...h,
      if (!hostLain) 'Referer': 'https://morencius.com/',
      if (!hostLain) 'Origin': 'https://morencius.com',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
      'Accept-Language': '*',
    };
  }

  Future<ChapterPage> chapter(String slug) async {
    final raw = await request(
      'chapter/${Uri.encodeComponent(_polos(slug))}',
      cache: true,
      ttl: ttlChapter,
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
    final bab = objectOf(data['chapter']);
    return ChapterPage.fromJson({
      ...data,
      'slug': _tandaiUntuk(textOf(bab['slug'], _polos(slug)), m),
      'chapter': {...bab, 'slug': _tandaiUntuk(textOf(bab['slug']), m)},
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

  Future<List<ScheduleDay>> schedule({String? mode, String? day}) async {
    final m = normalisasiMode(mode ?? _mode);
    // Katalog komik tidak punya endpoint jadwal: disusun dari waktu update
    // daftar ongoing (Kotlin `VelyApi.rilisTerbaru`).
    if (isKomikMode(m)) return _rilisTerbaru(m);
    if (m == 'film') return const []; // film tidak punya jadwal mingguan
    final hari = day?.trim().toLowerCase() ?? '';
    final raw = objectsOf(
      (await request(
        'schedule',
        mode: m,
        // Filter hari v3: senin..minggu; nilai lain tidak dikirim
        // (upstream membalas 400 untuk `day` tak dikenal).
        query:
            const {
              'senin',
              'selasa',
              'rabu',
              'kamis',
              'jumat',
              'sabtu',
              'minggu',
            }.contains(hari)
            ? {'day': hari}
            : const {},
      ))['data'],
    );
    for (final day in raw) {
      day['items'] = [
        for (final item in objectsOf(day['items']))
          {
            ...item,
            'slug': _tandaiUntuk(textOf(item['slug']), m),
            if (textOf(item['episode_slug']).isNotEmpty)
              'episode_slug': _tandaiUntuk(textOf(item['episode_slug']), m),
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
            // `is_today` dari upstream/proksi (WIB) diteruskan apa adanya;
            // tanpa field itu layar jatuh ke hari perangkat.
            isToday: d.isToday,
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
    _memory.bersihkan();
    _episodeCache.bersihkan();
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
  'film' => const [
    ('ongoing', 'Terbaru'),
    ('popular', 'Populer'),
    ('completed', 'Rating Tertinggi'),
  ],
  'donghua' => const [
    ('donghua', 'Donghua'),
    ('movie', 'Movie'),
    ('film', 'Film'),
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

  /// True selama muat ulang atas daftar yang sudah pernah dimuat (tarik untuk
  /// menyegarkan / coba lagi): pemuat harus melewati cache HP dan server.
  bool memaksaSegar = false;
  Object? error;
  Object? errorMore;
  int _nextPage = 1;
  int _generation = 0;

  void _beriTahu() => onChanged?.call();

  /// Muat ulang dari halaman pertama. Kegagalan saat daftar sudah terisi
  /// diabaikan diam-diam (isi lama tetap tampil, persis Kotlin).
  Future<void> refresh() async {
    final gen = ++_generation;
    memaksaSegar = items.isNotEmpty || error != null;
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
        memaksaSegar = false;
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
int? umurHariRilis(String teks, {DateTime? sekarang}) {
  final t = teks.toLowerCase().trim();
  if (t.contains('detik') ||
      t.contains('menit') ||
      t.contains('jam') ||
      t.contains('baru') ||
      t.contains('hour') ||
      t.contains('minute')) {
    return 0;
  }
  if (t.contains('hari ini') || t.contains('today')) return 0;
  if (t.contains('kemarin') || t.contains('yesterday')) return 1;
  final hari = int.tryParse(
    RegExp(r'(\d+)\s*(?:hari|days?)').firstMatch(t)?[1] ?? '',
  );
  if (hari != null) return (hari >= 0 && hari <= 6) ? hari : null;
  final minggu = int.tryParse(
    RegExp(r'(\d+)\s*(?:minggu|weeks?)').firstMatch(t)?[1] ?? '',
  );
  if (minggu != null) return minggu == 0 ? 0 : null;
  // Tanggal mutlak bila proksi meneruskannya: ISO (updated_at) atau
  // DD/MM/YYYY. VelyDocs sendiri mengirim `updated` relatif di atas.
  DateTime? tanggal = DateTime.tryParse(teks.trim());
  // ISO berzona (Z/offset) dibandingkan dalam tanggal lokal perangkat,
  // bukan komponen UTC-nya (selisih sehari dekat tengah malam WIB).
  if (tanggal != null && tanggal.isUtc) tanggal = tanggal.toLocal();
  if (tanggal == null) {
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(teks.trim());
    if (m != null) {
      tanggal = DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
    }
  }
  if (tanggal == null) return null;
  final kini = sekarang ?? DateTime.now();
  final selisih = DateTime(
    kini.year,
    kini.month,
    kini.day,
  ).difference(DateTime(tanggal.year, tanggal.month, tanggal.day)).inDays;
  return (selisih >= 0 && selisih <= 6) ? selisih : null;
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
    final umur = umurHariRilis(a.tanggal, sekarang: kini);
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
          isToday: umur == 0,
          items: daftar,
        );
      }(),
  ];
}
