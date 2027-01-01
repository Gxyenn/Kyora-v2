import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _base = 'https://kyora-backend.test/functions/v1/kyora/anime';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('model anime lengkap + poster', () {
    test(
      'field Kotlin terbaca: quality/format, relation, ageRating, tanggal',
      () {
        final a = Anime.fromJson({
          'slug': 'a',
          'title': 'A',
          'format': 'TV',
          'relation': 'Sequel',
          'age_rating': 'PG-13',
          'total_episodes': '12',
          'aired': '20 Jun 2026 s/d 5 Sep 2026',
          'studio': '',
          'studios': 'Studio X',
          'genre': 'Action, Drama',
        });
        expect(a.quality, 'TV');
        expect(a.relation, 'Sequel');
        expect(a.ageRating, 'PG-13');
        expect(a.totalEpisodes, '12');
        expect(a.tanggal, '20 Jun 2026');
        expect(a.tanggalTamat, '5 Sep 2026');
        expect(a.studio, 'Studio X');
        expect(a.genres, ['Action', 'Drama']);
        expect(Anime.fromJson({'aired': '20 Jun 2026 s/d ?'}).tanggalTamat, '');
      },
    );

    test('normalisasiPoster persis Kotlin', () {
      expect(normalisasiPoster(null), '');
      expect(normalisasiPoster('  '), '');
      expect(normalisasiPoster('//cdn.test/p.jpg'), 'https://cdn.test/p.jpg');
      expect(normalisasiPoster('cdn.test/p.jpg'), 'https://cdn.test/p.jpg');
      expect(normalisasiPoster('"/uploads/p.jpg"'), '/uploads/p.jpg');
      expect(
        normalisasiPoster('https://cdn.test/a b[1].jpg'),
        'https://cdn.test/a%20b%5B1%5D.jpg',
      );
      expect(
        normalisasiPoster('https://cdn.test/p%20x.jpg'),
        'https://cdn.test/p%20x.jpg',
      );
      expect(
        normalisasiPoster('data:image/png;base64,xx'),
        'data:image/png;base64,xx',
      );
      // Poster di model ikut ternormalisasi.
      expect(
        Anime.fromJson({'poster': '//cdn.test/p.jpg'}).poster,
        'https://cdn.test/p.jpg',
      );
      // Poster daftar kosong/relatif: pakai field gambar absolut lain
      // (yang dipakai detail), jangan berhenti di field pertama.
      expect(
        Anime.fromJson({
          'poster': '/uploads/p.jpg',
          'image': 'https://cdn.test/p.jpg',
        }).poster,
        'https://cdn.test/p.jpg',
      );
      expect(
        Anime.fromJson({'poster': '', 'cover_url': 'cdn.test/c.jpg'}).poster,
        'https://cdn.test/c.jpg',
      );
    });

    test('header gambar tanpa AVIF persis Kotlin', () {
      expect(headerGambarKyora['Accept'], isNot(contains('avif')));
      expect(
        headerGambarKyora['Accept'],
        'image/webp,image/png,image/jpeg,image/gif,image/*;q=0.8,*/*;q=0.5',
      );
      expect(headerGambarKyora.containsKey('Referer'), false);
      expect(headerGambarKyora['User-Agent'], contains('Chrome/124.0.0.0'));
    });

    test('genre fleksibel: string, array string, objek tanpa slug', () {
      expect(parseGenreFleksibel('Action; Sci-Fi / Drama').map((g) => g.slug), [
        'action',
        'sci-fi',
        'drama',
      ]);
      expect(parseGenreFleksibel(['Action', '']).single.slug, 'action');
      expect(
        parseGenreFleksibel([
          {'name': 'Slice of Life,'},
        ]).single.slug,
        'slice-of-life',
      );
    });
  });

  group('filter eksplisit hanya payload', () {
    test('isExplicit dari field daftar, nilai tak dikenal lolos', () {
      expect(Anime.fromJson({'title': '[18+] X'}).isExplicit, true);
      expect(Anime.fromJson({'explicit': true}).isExplicit, true);
      expect(Anime.fromJson({'explicit': '?'}).isExplicit, false);
      expect(Anime.fromJson({'age_rating': 'Rx: Hentai'}).isExplicit, true);
      expect(
        Anime.fromJson({
          'genres': ['Hentai'],
        }).isExplicit,
        true,
      );
      expect(
        Anime.fromJson({'title': 'Aman', 'age_rating': 'PG'}).isExplicit,
        false,
      );
    });

    test(
      'list tidak fetch detail per judul dan tidak fetch genre hentai',
      () async {
        final paths = <String>[];
        final api = CatalogApi(
          prefs,
          baseUrl: _base,
          client: MockClient((r) async {
            paths.add(r.url.path);
            return http.Response(
              jsonEncode({
                'data': [
                  {'slug': 'aman', 'title': 'Aman'},
                  {'slug': 'dewasa', 'title': 'Dewasa', 'explicit': 'true'},
                  {'slug': 'rx', 'title': 'Rx', 'age_rating': 'Rx: Hentai'},
                  // Tanpa penanda di payload daftar: lolos (gerbang di detail).
                  {'slug': 'tanpa-penanda', 'title': 'Tanpa Penanda'},
                ],
                'page': 1,
                'pagination': {'next_page': null, 'total_pages': 1},
              }),
              200,
            );
          }),
        );
        final page = await api.list('ongoing');
        expect(page.items.map((a) => a.slug), ['aman', 'tanpa-penanda']);
        expect(page.hasNext, false);
        expect(page.totalPages, 1);
        expect(paths.length, 1);
        expect(paths.single, endsWith('/ongoing'));
        api.dispose();
      },
    );

    test('jadwal ikut saringan payload yang sama', () async {
      final api = CatalogApi(
        prefs,
        baseUrl: _base,
        client: MockClient(
          (r) async => http.Response(
            jsonEncode({
              'data': [
                {
                  'day': 'Senin',
                  'day_slug': 'senin',
                  'is_today': true,
                  'count': 2,
                  'items': [
                    {'slug': 'aman', 'title': 'Aman'},
                    {'slug': 'dewasa', 'title': '[18+] Dewasa'},
                  ],
                },
              ],
            }),
            200,
          ),
        ),
      );
      final days = await api.schedule();
      expect(days.single.items.map((a) => a.slug), ['aman']);
      expect(days.single.count, 1);
      // is_today tidak boleh hilang saat saringan merekonstruksi hari.
      expect(days.single.isToday, isTrue);
      api.dispose();
    });

    test('byLetter 0-9 persis Kotlin: huruf 0 saja', () async {
      final api = CatalogApi(
        prefs,
        baseUrl: _base,
        client: MockClient((r) async {
          expect(r.url.queryParameters['q'], '0');
          return http.Response(
            jsonEncode({
              'data': [
                {'slug': 'nol', 'title': '0 Nol'},
                {'slug': 'satu', 'title': '1 Satu'},
                {'slug': 'a', 'title': 'Alpha'},
              ],
              'page': 1,
              'pagination': {'next_page': null},
            }),
            200,
          );
        }),
      );
      final page = await api.byLetter('0-9');
      expect(page.items.map((a) => a.slug), ['nol']);
      expect(page.hasNext, false);
      api.dispose();
    });
  });

  group('detail lengkap + lembar info', () {
    test('16 field persis Kotlin, kosong disembunyikan', () {
      final d = AnimeDetail.fromJson({
        'title': 'A',
        'slug': 'a',
        'studio': 'Studio',
        'season': 'Summer 2026',
        'duration': '24m',
        'country': 'JP',
        'episodes_total': '12',
        'aired': '20 Jun 2026\n s/d  5 Sep 2026',
        'adaptation': 'Manga',
        'demographic': 'Shounen',
        'theme': 'School',
        'fans_count': '100',
        'age_rating': 'PG-13',
        'type': 'TV',
        'status': 'Completed',
        'score': '8.5',
        'quality': 'HD',
        'credit': 'Credit',
        'japanese_title': 'JP Title',
        'anime_id': '42',
        'batch': 'Batch',
        'genres': 'Action, Drama',
      });
      final rows = barisInfoDetail(d);
      expect(rows.length, 16);
      expect(rows.map((r) => r.$1), [
        'Studio',
        'Season',
        'Durasi',
        'Negara',
        'Total Episode',
        'Rilis',
        'Adaptasi',
        'Demographic',
        'Theme',
        'Fans',
        'Rating Usia',
        'Tipe',
        'Status',
        'Skor',
        'Kualitas',
        'Credit',
      ]);
      expect(rows[5].$2, '20 Jun 2026 s/d 5 Sep 2026');
      expect(d.japaneseTitle, 'JP Title');
      expect(d.genres.map((g) => g.slug), ['action', 'drama']);
      expect(barisInfoDetail(AnimeDetail.fromJson({'title': 'X'})), isEmpty);
      // Fallback Kotlin: author -> studio, total_chapters -> total.
      final komik = AnimeDetail.fromJson({
        'author': 'Penulis',
        'total_chapters': '99',
      });
      expect(komik.studio, 'Penulis');
      expect(komik.episodesTotal, '99');
    });
  });
  pagerTests();
  kualitasUnduhTests();
  riwayatCariTests();
}

void pagerTests() {
  group('PagerKatalog', () {
    CatalogPage halaman(List<String> slugs, int page, int next) => CatalogPage(
      items: [for (final s in slugs) Anime(slug: s, title: s)],
      page: page,
      nextPage: next,
    );

    test('dedup slug, berhenti di halaman terakhir', () async {
      final diminta = <int>[];
      final pager = PagerKatalog((page) async {
        diminta.add(page);
        return switch (page) {
          1 => halaman(['a', 'b', 'a'], 1, 2),
          2 => halaman(['b', 'c'], 2, 0),
          _ => halaman([], page, 0),
        };
      });
      await pager.refresh();
      expect(pager.items.map((a) => a.slug), ['a', 'b']);
      expect(pager.hasMore, true);
      await pager.loadMore();
      expect(pager.items.map((a) => a.slug), ['a', 'b', 'c']);
      expect(pager.hasMore, false);
      await pager.loadMore();
      expect(diminta, [1, 2]);
    });

    test(
      'halaman kosong tersaring lanjut otomatis ke halaman berikut',
      () async {
        final pager = PagerKatalog(
          (page) async => page == 1 ? halaman([], 1, 2) : halaman(['x'], 2, 0),
        );
        await pager.refresh();
        expect(pager.items.single.slug, 'x');
        expect(pager.hasMore, false);
      },
    );

    test(
      'error halaman berikut bisa dicoba lagi, daftar tidak hilang',
      () async {
        var gagal = true;
        final pager = PagerKatalog((page) async {
          if (page == 2 && gagal) throw Exception('putus');
          return page == 1 ? halaman(['a'], 1, 2) : halaman(['b'], 2, 0);
        });
        await pager.refresh();
        await pager.loadMore();
        expect(pager.items.map((a) => a.slug), ['a']);
        expect(pager.errorMore, isNotNull);
        expect(pager.hasMore, true);
        gagal = false;
        await pager.loadMore();
        expect(pager.items.map((a) => a.slug), ['a', 'b']);
        expect(pager.errorMore, isNull);
      },
    );

    test('refresh gagal saat daftar terisi mempertahankan isi lama', () async {
      var gagal = false;
      final pager = PagerKatalog((page) async {
        if (gagal) throw Exception('putus');
        return halaman(['a'], 1, 0);
      });
      await pager.refresh();
      gagal = true;
      await pager.refresh();
      expect(pager.items.single.slug, 'a');
      expect(pager.error, isNull);
    });

    test('opsi tipe per mode persis Kotlin', () {
      expect(opsiTipeKatalog('anime').first, ('tv', 'TV Series'));
      expect(opsiTipeKatalog('donghua').first.$1, 'donghua');
      expect(opsiTipeKatalog('manga').map((o) => o.$1), [
        'ongoing',
        'completed',
        'popular',
      ]);
    });
  });
}

void kualitasUnduhTests() {
  group('pilihan kualitas unduhan', () {
    VideoStream st(String q, [String url = 'https://cdn.test/a.mp4']) =>
        VideoStream.fromJson({'url': url, 'quality': q});

    test('peringkat persis Kotlin', () {
      expect(peringkatKualitas('720p'), 720);
      expect(peringkatKualitas('FHD'), 1080);
      expect(peringkatKualitas('HD'), 720);
      expect(peringkatKualitas('SD'), 480);
      expect(peringkatKualitas('Auto'), 0);
      expect(peringkatKualitas(null), 0);
    });

    test('pilihan dari stream, HLS saja, Auto, kosong', () {
      expect(pilihanKualitasUnduh([st('360p'), st('720p'), st('720p')]), [
        '720p',
        '360p',
      ]);
      // HLS master saja: Auto, tidak mengarang 1080p/720p/480p.
      expect(
        pilihanKualitasUnduh([st('1080p', 'https://cdn.test/m.m3u8')]),
        ['Auto'],
      );
      expect(
        pilihanKualitasUnduh([
          st('720p'),
          st('1080p', 'https://cdn.test/m.m3u8'),
        ]),
        ['720p', 'Auto'],
      );
      expect(pilihanKualitasUnduh([st('Auto')]), ['Auto']);
      expect(pilihanKualitasUnduh(const []), isEmpty);
    });

    test('urutan sumber: persis, terdekat bawah, terdekat atas', () {
      final urut = urutStreamUnduh([
        st('1080p'),
        st('360p'),
        st('720p'),
        st('480p'),
      ], '720p');
      expect(urut.map((s) => s.quality), ['720p', '480p', '360p', '1080p']);
      final tanpaPersis = urutStreamUnduh([st('1080p'), st('360p')], '720p');
      expect(tanpaPersis.map((s) => s.quality), ['360p', '1080p']);
    });
  });
}

void riwayatCariTests() {
  group('riwayat pencarian per mode', () {
    test('kunci terpisah anime vs komik/donghua', () {
      expect(kunciRiwayatCari('anime'), 'kyora_search_recent');
      expect(kunciRiwayatCari('manga'), 'kyora_search_recent_manga');
      expect(kunciRiwayatCari('manhwa'), 'kyora_search_recent_manhwa');
      expect(kunciRiwayatCari('donghua'), 'kyora_search_recent_donghua');
      expect(kunciRiwayatCari('manga') == kunciRiwayatCari('anime'), false);
    });

    test('tambah: terbaru dulu, dedup kapital, maks 8, min 2 huruf', () {
      expect(tambahRiwayatCari(['Naruto', 'Bleach'], 'naruto'), [
        'naruto',
        'Bleach',
      ]);
      expect(tambahRiwayatCari(['Naruto'], 'a'), ['Naruto']);
      final penuh = tambahRiwayatCari([
        for (var i = 0; i < 8; i++) 'kata$i',
      ], 'baru');
      expect(penuh.length, 8);
      expect(penuh.first, 'baru');
      expect(penuh.contains('kata7'), false);
    });
  });
}
