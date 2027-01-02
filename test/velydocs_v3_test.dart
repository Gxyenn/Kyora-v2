import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/subtitle_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fixture dipangkas dari contoh response VelyDocs v3.0.0 (dokumentasi
/// owner), tanpa API key dan tanpa panggilan jaringan live. Klien selalu
/// lewat proksi backend `<backend>/<mode>/...`.
const _base = 'https://kyora-backend.test/anime';

Map<String, dynamic> _kartuAnime() => {
  'creator': 'Gxyenn',
  'success': true,
  'page': 1,
  'pagination': {
    'page': 1,
    'per_page': 20,
    'total_pages': 15,
    'prev_page': null,
    'next_page': 2,
  },
  'data': [
    {
      'title': 'One Piece',
      'title_english': 'One Piece',
      'slug': 'one-piece',
      'poster': 'https://cdn.test/one-piece.jpg',
      'type': 'Anime',
      'format': 'TV',
      'status': 'Ongoing',
      'episode': '1122',
      'total_episodes': null,
      'score': '8.8',
      'country': 'JP',
      'genres': ['Action', 'Adventure'],
      'studio': 'Toei Animation',
      'season': 'Fall 1999',
      'duration': '24 min per ep',
      'aired': 'Oct 20, 1999',
      'synopsis': 'Luffy berlayar.',
      'updated': '1 jam lalu',
      'episode_slug': 'one-piece-episode-1122',
    },
  ],
};

Map<String, dynamic> _kartuDonghua() => {
  'success': true,
  'page': 1,
  'pagination': {'page': 1, 'per_page': 20, 'total_pages': 9, 'next_page': 2},
  'data': [
    {
      'title': 'Battle Through the Heavens Season 5',
      'slug': 'battle-through-the-heavens-season-5',
      'poster': 'https://cdn.test/btth.webp',
      'type': 'Donghua',
      'format': 'Donghua',
      'status': 'Ongoing',
      'episode': '140',
      'total_episodes': '156',
      'score': '8.9',
      'country': 'CN',
      'genres': ['Action'],
      'studio': 'Motion Magic',
      'network': 'Tencent Penguin Pictures',
      'synopsis': 'Xiao Yan.',
      'updated': '3 jam lalu',
      'episode_slug':
          'battle-through-the-heavens-season-5-episode-140-subtitle-indonesia',
    },
  ],
};

Map<String, dynamic> _kartuKomik(String type, String slug) => {
  'success': true,
  'page': 1,
  'pagination': {'page': 1, 'per_page': 20, 'total_pages': 4, 'next_page': 2},
  'data': [
    {
      'title': 'Judul $type',
      'slug': slug,
      'poster': 'https://cdn.test/$slug.jpg',
      'type': type,
      'status': 'Ongoing',
      'latest_chapter': 'Chapter 252',
      'latest_chapter_slug': '$slug-chapter-252',
      'first_chapter': 'Chapter 0',
      'first_chapter_slug': '$slug-chapter-0',
      'theme': 'Fantasy',
      'colored': true,
      'country': 'KR',
      'synopsis': 'Sinopsis.',
      'updated': '5 jam lalu',
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  CatalogApi apiDengan(Map<String, Object> rute, List<http.Request> tercatat) =>
      CatalogApi(
        prefs,
        baseUrl: _base,
        client: MockClient((request) async {
          tercatat.add(request);
          final body = rute[request.url.path];
          if (body == null) return http.Response('{"success":false}', 404);
          if (body is int) {
            return http.Response('{"success":false,"message":"rahasia"}', body);
          }
          if (body is Map && body['_status'] is int) {
            return http.Response(
              jsonEncode({...body}..remove('_status')),
              body['_status'] as int,
            );
          }
          return http.Response(jsonEncode(body), 200);
        }),
      );

  test('URL proksi per mode; parameter legacy/kunci selalu dibuang', () {
    final api = CatalogApi(prefs, baseUrl: _base);
    for (final mode in CatalogApi.modeDidukung) {
      expect(api.uri('ongoing', {'page': '1'}, mode).path, '/$mode/ongoing');
    }
    final uri = api.uri('search', {
      'q': 'frieren',
      'source': 'x',
      'src': 'x',
      'provider': 'x',
      'key': 'x',
      'apikey': 'x',
    });
    expect(uri.queryParameters, {'q': 'frieren'});
    // Mode asing/legacy di penyimpanan tidak jadi rute 404.
    expect(api.uri('ongoing', const {}, 'legacy').path, '/anime/ongoing');
    expect(api.uri('ongoing', const {}, 'music').path, '/anime/ongoing');
    expect(CatalogApi.normalisasiMode(' Manhwa '), 'manhwa');
    expect(CatalogApi.slugKomik('dh--judul-episode-1'), isFalse);
    expect(CatalogApi.slugKomik('mw--judul-chapter-1'), isTrue);
    api.dispose();
  });

  test('daftar anime/donghua/komik v3 terparse + slug bertanda mode', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/anime/ongoing': _kartuAnime(),
      '/donghua/ongoing': _kartuDonghua(),
      '/manga/ongoing': _kartuKomik('Manga', 'komik-one-piece-indo'),
      '/manhwa/popular': _kartuKomik('Manhwa', 'omniscient-readers-viewpoint'),
      '/manhua/completed': _kartuKomik('Manhua', 'martial-peak-indo'),
    }, tercatat);

    final anime = await api.list('ongoing', mode: 'anime');
    expect(anime.items.single.slug, 'one-piece');
    expect(anime.items.single.quality, 'TV');
    expect(anime.hasNext, isTrue);
    expect(anime.totalPages, 15);

    final donghua = await api.list('ongoing', mode: 'donghua');
    expect(
      donghua.items.single.slug,
      'dh--battle-through-the-heavens-season-5',
    );
    expect(
      donghua.items.single.episodeSlug,
      startsWith('dh--battle-through-the-heavens'),
    );
    expect(donghua.items.single.studio, 'Motion Magic');

    final manga = await api.list('ongoing', mode: 'manga');
    expect(manga.items.single.slug, 'mg--komik-one-piece-indo');
    expect(manga.items.single.episode, 'Ch. 252');
    expect(
      manga.items.single.episodeSlug,
      'mg--komik-one-piece-indo-chapter-252',
    );
    expect(manga.items.single.genres, ['Fantasy']);

    final manhwa = await api.list('popular', mode: 'manhwa');
    expect(manhwa.items.single.slug, startsWith('mw--'));
    final manhua = await api.list('completed', mode: 'manhua');
    expect(manhua.items.single.slug, startsWith('mh--'));
    api.dispose();
  });

  test('film diputar lewat stream langsung, server embed disembunyikan', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/film/watch/judul-2026': {
        'success': true,
        'data': {
          'title': 'Judul',
          'selected_server': 1,
          'servers': [
            {
              'server': 1,
              'headers': {'Referer': 'https://contoh.test/'},
              'streams': [
                {
                  'quality': '1080p',
                  'type': 'm3u8',
                  'url': 'https://cdn.contoh.test/a.m3u8',
                },
              ],
            },
            {
              'server': 3,
              'streams': [
                {'type': 'embed', 'url': 'https://contoh.test/embed/a'},
              ],
            },
          ],
        },
      },
    }, tercatat);

    final video = await api.episode('fm--judul-2026');
    expect(video.streams.single.url, 'https://cdn.contoh.test/a.m3u8');
    expect(video.servers.single.nomor, 1);
    expect(video.headers['Referer'], 'https://contoh.test/');
    expect(video.headers['Accept-Language'], '*');
    expect(
      video.headersFor(video.streams.single)['User-Agent'],
      contains('Chrome/131'),
    );
    expect(video.animeSlug, 'fm--judul-2026');
    api.dispose();
  });

  test('refresh/orderby diteruskan sesuai kategori', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/anime/recommended': _kartuAnime(),
      '/manga/recommended': _kartuKomik('Manga', 'komik-one-piece-indo'),
      '/anime/search': {
        'success': true,
        'page': 1,
        'pagination': {'page': 1, 'next_page': null},
        'query': 'zzz',
        'data': <Object>[],
      },
    }, tercatat);

    await api.list(
      'recommended',
      mode: 'anime',
      orderby: 'views',
      refresh: true,
    );
    expect(tercatat.last.url.queryParameters['orderby'], 'views');
    expect(tercatat.last.url.queryParameters['refresh'], 'true');

    await api.list('recommended', mode: 'manga', orderby: 'views');
    expect(tercatat.last.url.queryParameters.containsKey('orderby'), isFalse);

    // Hasil pencarian kosong dicoba sekali dengan refresh upstream.
    final kosong = await api.list('search', mode: 'anime', query: 'zzz');
    expect(kosong.items, isEmpty);
    expect(tercatat.where((r) => r.url.path == '/anime/search').length, 2);
    expect(tercatat.last.url.queryParameters['refresh'], 'true');
    api.dispose();
  });

  test('genre/type/jadwal memakai rute mode yang dipaku', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/manhwa/genres': {
        'success': true,
        'data': [
          {'name': 'Action', 'slug': 'action'},
        ],
      },
      '/donghua/type/film': _kartuDonghua(),
      '/manga/popular': _kartuKomik('Manga', 'komik-one-piece-indo'),
      '/donghua/schedule': {
        'success': true,
        'schedule_info': {'total_days': 1, 'day_filter': 'minggu'},
        'data': [
          {
            'day': 'Minggu',
            'day_slug': 'minggu',
            'count': 1,
            'items': [
              {
                ...(_kartuDonghua()['data'] as List).single as Map,
                'time': '10:00 WIB',
              },
            ],
          },
        ],
      },
    }, tercatat);

    expect((await api.genres(mode: 'manhwa')).single.slug, 'action');
    expect(tercatat.last.url.path, '/manhwa/genres');

    final film = await api.jelajahTipe('film', mode: 'donghua');
    expect(tercatat.last.url.path, '/donghua/type/film');
    expect(film.items.single.slug, startsWith('dh--'));
    expect(opsiTipeKatalog('donghua').map((o) => o.$1), contains('film'));

    // Komik tidak punya endpoint type: pilihan adalah daftar yang ada.
    await api.jelajahTipe('popular', mode: 'manga');
    expect(tercatat.last.url.path, '/manga/popular');

    final jadwal = await api.schedule(mode: 'donghua', day: 'minggu');
    expect(tercatat.last.url.queryParameters['day'], 'minggu');
    expect(jadwal.single.items.single.slug, startsWith('dh--'));
    expect(jadwal.single.items.single.episodeSlug, startsWith('dh--'));
    expect(jadwal.single.items.single.tanggal, '10:00 WIB');

    await api.schedule(mode: 'donghua', day: 'monday');
    expect(tercatat.last.url.queryParameters.containsKey('day'), isFalse);
    api.dispose();
  });

  test('detail komik: chapter + rekomendasi bertanda mode', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/manhwa/detail/omniscient-readers-viewpoint': {
        'success': true,
        'data': {
          'title': "Omniscient Reader's Viewpoint",
          'slug': 'omniscient-readers-viewpoint',
          'poster': 'https://cdn.test/orv.jpg',
          'type': 'Manhwa',
          'status': 'Ongoing',
          'author': 'sing N song',
          'theme': 'Fantasy',
          'age_rating': '13+',
          'country': 'KR',
          'total_chapters': 252,
          'synopsis': 'Kim Dokja.',
          'genres': [
            {'name': 'Action', 'slug': 'action'},
          ],
          'chapters': [
            {
              'chapter_number': '0',
              'title': 'Chapter 0',
              'slug': 'omniscient-readers-viewpoint-chapter-0',
              'date': '04/10/2019',
            },
          ],
          'recommendations': [
            {
              'title': 'Solo Leveling',
              'slug': 'solo-leveling-id',
              'poster': 'https://cdn.test/sl.jpg',
              'type': 'Manhwa',
              'status': 'Completed',
              'synopsis': 'Sung Jinwoo.',
            },
          ],
        },
      },
    }, tercatat);

    final detail = await api.detail('mw--omniscient-readers-viewpoint');
    expect(
      tercatat.single.url.path,
      '/manhwa/detail/omniscient-readers-viewpoint',
    );
    expect(detail.anime.slug, 'mw--omniscient-readers-viewpoint');
    expect(
      detail.episodes.single.slug,
      'mw--omniscient-readers-viewpoint-chapter-0',
    );
    expect(detail.episodesTotal, '252');
    expect(detail.studio, 'sing N song');
    expect(detail.recommendations.single.slug, 'mw--solo-leveling-id');
    expect(detail.recommendations.single.synopsis, 'Sung Jinwoo.');
    api.dispose();
  });

  test('episode anime v3: type m3u8 + header API menang', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/anime/episode/sousou-no-frieren-episode-1': {
        'success': true,
        'data': {
          'title': 'Sousou no Frieren Episode 1',
          'anime': {'title': 'Sousou no Frieren', 'slug': 'sousou-no-frieren'},
          'episode': {'number': 1, 'slug': 'sousou-no-frieren-episode-1'},
          'selected_server': 1,
          'servers': [
            {
              'server': 1,
              'name': 'Server 1',
              'provider': 'Anime-Indo HLS',
              'available': true,
              'streams': [
                {
                  'server': 'Server 1 (HLS)',
                  'quality': '1080p',
                  'type': 'm3u8',
                  'url': 'https://cdn-hls.test/frieren/1080p/index.m3u8',
                  'headers': {
                    'Referer': 'https://anime-indo.lol/',
                    'Origin': 'https://anime-indo.lol',
                    'User-Agent': 'UA-API',
                  },
                },
              ],
              'headers': {'Referer': 'https://anime-indo.lol/'},
            },
            {
              'server': 2,
              'name': 'Server 2',
              'provider': 'Anime-Indo Direct',
              'available': true,
              'streams': [
                {
                  'quality': '720p',
                  'type': 'mp4',
                  'url': 'https://vidcache.test/frieren.mp4',
                  'headers': {'Referer': 'https://www.yourupload.com/'},
                },
              ],
              'headers': {'Referer': 'https://www.yourupload.com/'},
            },
          ],
          'downloads': [
            {
              'server': 'Server 1',
              'provider': 'Anime-Indo',
              'host': 'Pixeldrain',
              'quality': '720p',
              'url': 'https://pixeldrain.com/u/example123',
            },
          ],
          'navigation': {
            'prev_episode': null,
            'next_episode': 'sousou-no-frieren-episode-2',
          },
        },
      },
    }, tercatat);

    final video = await api.episode('sousou-no-frieren-episode-1');
    expect(tercatat.single.url.queryParameters.containsKey('_t'), isFalse);
    expect(video.streams.single.isHls, isTrue);
    expect(video.streams.single.needsHlsHint, isTrue);
    final headers = video.headersFor(video.streams.single);
    expect(headers['Referer'], 'https://anime-indo.lol/');
    expect(headers['Origin'], 'https://anime-indo.lol');
    expect(headers['User-Agent'], 'UA-API');
    expect(video.withServer(2).streams.single.isHls, isFalse);
    expect(
      urlUnduhLangsung(video.downloads.single.links.single.url),
      'https://pixeldrain.com/api/file/example123',
    );
    api.dispose();
  });

  test('episode donghua: server param + slug navigasi bertanda', () async {
    final tercatat = <http.Request>[];
    const slugEp =
        'battle-through-the-heavens-season-5-episode-1-subtitle-indonesia';
    final api = apiDengan({
      '/donghua/episode/$slugEp': {
        'success': true,
        'data': {
          'title': 'Battle Through the Heavens Season 5 Episode 1',
          'donghua': {
            'title': 'Battle Through the Heavens Season 5',
            'slug': 'battle-through-the-heavens-season-5',
          },
          'episode': {'number': 1, 'slug': slugEp},
          'selected_server': 2,
          'servers': [
            {
              'server': 2,
              'name': 'Server 2',
              'provider': 'Anichin OK.ru (HLS/MP4)',
              'available': true,
              'streams': [
                {
                  'quality': 'Auto',
                  'type': 'm3u8',
                  'url': 'https://vd312.okcdn.ru/video.m3u8?example=1',
                  'headers': {
                    'Referer': 'https://ok.ru/',
                    'Origin': 'https://ok.ru',
                  },
                },
              ],
              'headers': {'Referer': 'https://ok.ru/'},
            },
          ],
          'navigation': {
            'prev_episode': null,
            'next_episode':
                'battle-through-the-heavens-season-5-episode-2-subtitle-indonesia',
          },
          'all_episodes': [
            {'episode_number': '1', 'title': 'Episode 1', 'slug': slugEp},
          ],
        },
      },
    }, tercatat);

    final video = await api.episode('dh--$slugEp', server: 2);
    expect(tercatat.single.url.path, '/donghua/episode/$slugEp');
    expect(tercatat.single.url.queryParameters['server'], '2');
    expect(video.animeSlug, 'dh--battle-through-the-heavens-season-5');
    expect(video.nextEpisode, startsWith('dh--battle-through-the-heavens'));
    expect(video.headersFor(video.streams.single)['Referer'], 'https://ok.ru/');
    api.dispose();
  });

  test('chapter komik v3: gambar terurut, header, slug bertanda', () async {
    final tercatat = <http.Request>[];
    final api = apiDengan({
      '/manhua/chapter/martial-peak-chapter-1': {
        'success': true,
        'data': {
          'title': 'Martial Peak Chapter 1',
          'comic': {
            'title': 'Martial Peak',
            'slug': 'martial-peak-indo',
            'type': 'Manhua',
            'poster': 'https://cdn.test/mp.jpg',
          },
          'chapter': {
            'number': '1',
            'title': 'Chapter 1',
            'slug': 'martial-peak-chapter-1',
          },
          'total_pages': 2,
          'images': [
            {'page': 2, 'url': 'https://img.test/2.jpg'},
            {'page': 1, 'url': 'https://img.test/1.jpg'},
          ],
          'image_headers': {
            'Referer': 'https://komiku.org/',
            'User-Agent': 'UA-API',
          },
          'navigation': {
            'prev_chapter': null,
            'next_chapter': 'martial-peak-chapter-2',
          },
          'all_chapters': [
            {
              'chapter_number': '1',
              'title': 'Chapter 1',
              'slug': 'martial-peak-chapter-1',
            },
          ],
        },
      },
    }, tercatat);

    final chapter = await api.chapter('mh--martial-peak-chapter-1');
    expect(tercatat.single.url.path, '/manhua/chapter/martial-peak-chapter-1');
    expect(chapter.slug, 'mh--martial-peak-chapter-1');
    expect(chapter.seriSlug, 'mh--martial-peak-indo');
    expect(chapter.next, 'mh--martial-peak-chapter-2');
    expect(chapter.daftar.single.slug, 'mh--martial-peak-chapter-1');
    expect(chapter.images, [
      'https://img.test/1.jpg',
      'https://img.test/2.jpg',
    ]);
    expect(chapter.headers['Referer'], 'https://komiku.org/');
    expect(chapter.headers['User-Agent'], 'UA-API');

    // Tanpa image_headers: cadangan Referer komiku tetap ada.
    final polos = ChapterPage.fromJson({
      'title': 'Chapter 1',
      'chapter': {'slug': 'x-chapter-1', 'number': '1'},
      'images': [
        {'page': 1, 'url': '//img.test/1.jpg'},
      ],
    });
    expect(polos.slug, 'x-chapter-1');
    expect(polos.headers['Referer'], 'https://komiku.org/');
    expect(polos.images.single, 'https://img.test/1.jpg');
    api.dispose();
  });

  test('upcoming: parameter tahun/sort + field rilis terparse', () {
    final api = CatalogApi(prefs, baseUrl: _base);
    final uri = api.uri(
      'upcoming',
      {'page': '1', 'year': '2027', 'sort': 'popular'},
      'anime',
    );
    expect(uri.path, '/anime/upcoming');
    expect(uri.queryParameters['year'], '2027');
    expect(uri.queryParameters['sort'], 'popular');
    final hasil = CatalogPage.fromJson({
      'success': true,
      'page': 1,
      'pagination': {'page': 1, 'next_page': 2},
      'data': [
        {
          'title': 'Sousou no Frieren 2nd Season',
          'slug': 'sousou-no-frieren-2nd-season',
          'poster': 'https://cdn.test/frieren2.jpg',
          'banner': 'https://cdn.test/frieren2-banner.jpg',
          'type': 'Anime',
          'format': 'TV',
          'status': 'Upcoming',
          'season': 'Winter 2027',
          'season_year': 2027,
          'studio': 'MADHOUSE',
          'genres': ['Adventure', 'Drama'],
          'synopsis': 'Frieren melanjutkan perjalanan.',
          'release_date_display': 'Sabtu, 16 Jan 2027',
          'release_datetime_wib': 'Sabtu, 16 Jan 2027 \u2022 21:00 WIB',
          'countdown_text': '20 hari lagi',
          'trailer_url': 'https://www.youtube.com/watch?v=example123',
          'available_on_source': false,
        },
      ],
    });
    final a = hasil.items.single;
    expect(a.isUpcoming, isTrue);
    expect(a.labelRilis, contains('16 Jan 2027'));
    expect(a.countdownText, '20 hari lagi');
    expect(a.trailerUrl, contains('youtube.com'));
    expect(a.banner, contains('banner'));
    expect(a.season, 'Winter 2027');
    expect(a.availableOnSource, isFalse);
    final salin = Anime.fromJson(a.copyWith(slug: 'x').toJson());
    expect(salin.countdownText, '20 hari lagi');
    expect(salin.availableOnSource, isFalse);
    api.dispose();
  });

  test('subtitle: bentuk field baru terparse, Indonesia dulu', () {
    final tracks = parseSubtitles([
      {
        'subtitle_tracks': [
          {
            'src': 'https://cdn.test/en.vtt',
            'language_code': 'en',
            'name': 'English',
          },
          {
            'link': 'https://cdn.test/id.vtt',
            'language_code': 'id-ID',
            'language_name': 'Indonesia',
          },
        ],
      },
      {
        'caption_tracks': [
          {'file': 'https://cdn.test/id.vtt', 'lang': 'id'},
          {'url': 'https://cdn.test/thumb.vtt', 'kind': 'thumbnails'},
        ],
      },
      {'ja': 'https://cdn.test/ja.vtt'},
    ]);
    expect(tracks.map((t) => t.lang), ['id', 'en', 'ja']);
    expect(tracks.first.label, 'Indonesia');

    final video = EpisodeVideo.fromJson({
      'title': 'Episode 1',
      'subtitleTracks': [
        {'src': 'https://cdn.test/id2.vtt', 'language_code': 'ind'},
      ],
      'servers': [
        {
          'server': 1,
          'streams': [
            {'url': 'https://cdn.test/v.mp4', 'type': 'mp4'},
          ],
        },
      ],
    });
    expect(video.subtitles.single.lang, 'id');
    expect(video.subtitles.single.url, 'https://cdn.test/id2.vtt');
  });

  test('error v3 dipetakan per status tanpa membocorkan body', () async {
    for (final (status, pesan) in [
      (400, 'tidak valid'),
      (403, 'tidak tersedia'),
      (404, 'tidak ditemukan'),
      (429, 'sibuk'),
      (502, 'tidak bisa dihubungi'),
    ]) {
      final tercatat = <http.Request>[];
      final api = apiDengan({'/anime/detail/x': status}, tercatat);
      await expectLater(
        api.request('detail/x', mode: 'anime'),
        throwsA(
          predicate(
            (e) =>
                e.toString().contains(pesan) &&
                !e.toString().contains('rahasia'),
          ),
        ),
      );
      api.dispose();
      await prefs.clear();
    }
  });

  test('kode error katalog server dibedakan pesannya', () async {
    for (final (kode, pesan) in [
      ('katalog_belum_diatur', 'belum diatur di server'),
      ('katalog_key_ditolak', 'ditolak'),
      ('katalog_tidak_terjangkau', 'tidak bisa dihubungi'),
    ]) {
      final tercatat = <http.Request>[];
      final api = apiDengan({
        '/anime/episode/x-episode-1': {
          '_status': 502,
          'success': false,
          'code': kode,
          'message': 'rahasia',
        },
      }, tercatat);
      await expectLater(
        api.request('episode/x-episode-1', mode: 'anime'),
        throwsA(
          predicate(
            (e) =>
                e.toString().contains(pesan) &&
                !e.toString().contains('rahasia') &&
                !e.toString().contains('tidak ditemukan'),
          ),
        ),
      );
      api.dispose();
      await prefs.clear();
    }
  });

  test('episode: intro/outro/duration dan subtitle alts ter-parse', () {
    final video = EpisodeVideo.fromJson({
      'title': 'One Piece Episode 1180',
      'episode': {'number': 1180, 'duration': 1430},
      'duration': 1430,
      'intro': {'start': 0, 'end': 90},
      'outro': {'start': 1340, 'end': 1430},
      'subtitles': [
        {
          'label': 'Indonesian',
          'lang': 'id',
          'url': 'https://cdn.test/subs/id.vtt',
          'format': 'vtt',
          'default': true,
          'alts': ['https://cdn.test/subs/id.m3u8'],
          'headers': {'Referer': 'https://anisrc.com/'},
        },
        {
          'label': 'English',
          'lang': 'en',
          'url': 'https://cdn.test/subs/en.vtt',
          'alts': ['https://cdn.test/subs/en.m3u8'],
        },
      ],
      'servers': [
        {
          'server': 1,
          'available': true,
          'streams': [
            {'quality': '1080p', 'type': 'm3u8', 'url': 'https://cdn.test/m.m3u8'},
          ],
        },
      ],
    });
    expect(video.skip.duration, 1430);
    expect(video.skip.op?.selesai, 90);
    expect(video.skip.ed?.mulai, 1340);
    expect(video.skip.aktifPada(const Duration(seconds: 10))?.$1, 'intro');
    expect(video.skip.aktifPada(const Duration(seconds: 500)), isNull);
    expect(video.skip.aktifPada(const Duration(seconds: 1400))?.$1, 'outro');
    expect(video.subtitles.first.lang, 'id');
    expect(video.subtitles.first.alts, ['https://cdn.test/subs/id.m3u8']);
    expect(video.subtitles.first.headers['Referer'], 'https://anisrc.com/');
  });

  test('skip bentuk lama dan rentang tidak valid', () {
    final lama = SkipTimes.fromJson({
      'op': {'mulai': 5, 'selesai': 85},
      'ed': {'mulai': 100, 'selesai': 90},
    });
    expect(lama.op?.mulai, 5);
    expect(lama.ed, isNull);
    expect(SkipTimes.fromJson(const {}).ada, isFalse);
  });

  test('segmen subtitle dari playlist m3u8 di-resolve relatif', () {
    const playlist = '#EXTM3U\n#EXT-X-TARGETDURATION:10\n'
        '#EXTINF:10.0,\nseg-1.vtt\n#EXTINF:10.0,\n../seg-2.vtt?x=1\n'
        '#EXT-X-ENDLIST\n';
    expect(
      segmenSubtitleM3u8(playlist, 'https://cdn.test/subs/id.m3u8'),
      [
        'https://cdn.test/subs/seg-1.vtt',
        'https://cdn.test/seg-2.vtt?x=1',
      ],
    );
    expect(segmenSubtitleM3u8('bukan playlist', 'https://cdn.test/x'), isEmpty);
  });
}
