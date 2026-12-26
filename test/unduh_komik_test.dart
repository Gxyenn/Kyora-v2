import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:kyora/data/download_service.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/unduh_komik.dart';
import 'package:shared_preferences/shared_preferences.dart';

final jpeg = <int>[0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4, 5, 6, 7, 8];

ChapterPage chapterContoh({int halaman = 3}) => ChapterPage.fromJson({
  'slug': 'mg--seri-chapter-2',
  'title': 'Chapter 2',
  'images': [
    for (var i = 1; i <= halaman; i++)
      {'page': i, 'url': 'https://img.test/$i.jpg'},
  ],
  'navigation': {
    'prev_chapter': 'mg--seri-chapter-1',
    'next_chapter': {'slug': 'mg--seri-chapter-3'},
  },
  'image_headers': {'Referer': 'https://sumber.test/'},
  'chapter': {'number': '2'},
  'comic': {'slug': 'mg--seri', 'title': 'Seri', 'poster': ''},
  'all_chapters': [
    {'slug': 'mg--seri-chapter-1', 'title': 'Chapter 1', 'chapter_number': '1'},
    {'slug': 'mg--seri-chapter-2', 'title': 'Chapter 2', 'chapter_number': '2'},
    {'slug': 'mg--seri-chapter-3', 'title': 'Chapter 3', 'chapter_number': '3'},
  ],
});

void main() {
  group('logika dasar unduh komik', () {
    test('slug komik dari awalan mode', () {
      expect(slugKomikUnduh('mg--x-chapter-1'), isTrue);
      expect(slugKomikUnduh('mw--x-chapter-1'), isTrue);
      expect(slugKomikUnduh('mh--x-chapter-1'), isTrue);
      expect(slugKomikUnduh('dh--x-episode-1'), isFalse);
      expect(slugKomikUnduh('x-episode-1'), isFalse);
    });

    test('validasi magic bytes gambar', () {
      expect(kepalaGambarValid(jpeg), isTrue);
      expect(
        kepalaGambarValid(const [
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]),
        isTrue,
      );
      expect(kepalaGambarValid('GIF89a'.codeUnits), isTrue);
      expect(
        kepalaGambarValid([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ]),
        isTrue,
      );
      expect(kepalaGambarValid([0, 0, 0, 0, ...'ftypavif'.codeUnits]), isTrue);
      expect(kepalaGambarValid('<html>galat'.codeUnits), isFalse);
      expect(kepalaGambarValid(const []), isFalse);
    });

    test('ukuran teks persis Kotlin', () {
      expect(ukuranUnduhanTeks(0), '—');
      expect(ukuranUnduhanTeks(12 * 1024), '12 KB');
      expect(ukuranUnduhanTeks(320 * 1024 * 1024), '320 MB');
      expect(ukuranUnduhanTeks(1500 * 1024 * 1024), '1,5 GB');
    });

    test('nama berkas halaman + keterangan kualitas', () {
      expect(namaBerkasHalaman(0), '001.img');
      expect(namaBerkasHalaman(41), '042.img');
      expect(pilihanKualitasKomik, ['Tajam', 'Sedang', 'Hemat']);
      expect(keteranganKualitasKomik('Sedang'), contains('hemat ruang'));
      expect(keteranganKualitasKomik('Hemat'), contains('paling kecil'));
      expect(keteranganKualitasKomik('Tajam'), contains('asli'));
    });

    test('ChapterPage: urut page, nav objek, daftar, seri', () {
      final c = ChapterPage.fromJson({
        'title': 'Chapter 2',
        'images': [
          {'page': 2, 'url': 'https://img.test/2.jpg'},
          {'page': 1, 'url': 'https://img.test/1.jpg'},
        ],
        'navigation': {
          'prev_chapter': {'slug': 'mg--a-chapter-1'},
          'next_chapter': 'null',
        },
        'chapter': {'number': '2'},
        'comic': {'slug': 'mg--a', 'title': 'A'},
        'all_chapters': [
          {'slug': 'mg--a-chapter-1', 'title': 'Chapter 1'},
        ],
      });
      expect(c.images, ['https://img.test/1.jpg', 'https://img.test/2.jpg']);
      expect(c.prev, 'mg--a-chapter-1');
      expect(c.next, '');
      expect(c.nomor, '2');
      expect(c.seriSlug, 'mg--a');
      expect(c.daftar.single.slug, 'mg--a-chapter-1');
    });

    test('DownloadTask JSON lama tetap terbaca, field baru roundtrip', () {
      final lama = DownloadTask.fromJson({
        'episodeSlug': 'mg--seri-chapter-2',
        'animeSlug': 'mg--seri',
        'status': 'done',
      });
      expect(lama.komik, isTrue);
      expect(lama.satuan, 'Chapter');
      expect(lama.quality, '');
      expect(lama.sizeBytes, 0);

      final baru = DownloadTask.fromJson(
        jsonDecode(
              jsonEncode(
                DownloadTask(
                  episodeSlug: 'mg--seri-chapter-2',
                  animeSlug: 'mg--seri',
                  animeTitle: 'Seri',
                  episodeTitle: 'Chapter 2',
                  poster: '',
                  sources: const [],
                  directory: '/tmp/x',
                  quality: 'Sedang',
                  episodeNumber: '2',
                  sizeBytes: 12345,
                ).toJson(),
              ),
            )
            as Map<String, dynamic>,
      );
      expect(baru.quality, 'Sedang');
      expect(baru.episodeNumber, '2');
      expect(baru.sizeBytes, 12345);
      expect(baru.ukuran, 12345);
    });
  });

  group('mesin unduh chapter', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('kyora_komik_test');
    });
    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('unduh semua halaman + manifes + progres per halaman', () async {
      final diminta = <String>[];
      final klien = MockClient((req) async {
        diminta.add(req.url.path);
        expect(req.headers['Referer'], 'https://sumber.test/');
        return http.Response.bytes(jpeg, 200);
      });
      final progres = <(int, int)>[];
      final hasil = await unduhChapterKeFolder(
        folder: Directory('${tmp.path}/ch2'),
        ambilChapter: () async => chapterContoh(),
        nomorCadangan: '2',
        client: klien,
        onProgres: (s, t, b) => progres.add((s, t)),
      );
      expect(diminta, ['/1.jpg', '/2.jpg', '/3.jpg']);
      expect(progres, [(1, 3), (2, 3), (3, 3)]);
      expect(hasil.jumlahHalaman, 3);
      expect(hasil.ukuranBytes, jpeg.length * 3);
      final manifes = bacaManifesChapter(hasil.manifes)!;
      expect(manifes.judul, 'Chapter 2');
      expect(manifes.nomor, '2');
      expect(manifes.sebelum, 'mg--seri-chapter-1');
      expect(manifes.sesudah, 'mg--seri-chapter-3');
      expect(manifes.halaman, ['001.img', '002.img', '003.img']);
      expect(manifes.daftar.length, 3);
    });

    test(
      'resume parsial: halaman valid dilewati, rusak diunduh ulang',
      () async {
        final folder = Directory('${tmp.path}/ch2')
          ..createSync(recursive: true);
        File('${folder.path}/001.img').writeAsBytesSync(jpeg);
        File('${folder.path}/002.img').writeAsStringSync('<html>rusak');
        final diminta = <String>[];
        final klien = MockClient((req) async {
          diminta.add(req.url.path);
          return http.Response.bytes(jpeg, 200);
        });
        await unduhChapterKeFolder(
          folder: folder,
          ambilChapter: () async => chapterContoh(),
          nomorCadangan: '2',
          client: klien,
        );
        expect(diminta, ['/2.jpg', '/3.jpg']);
        expect(File('${folder.path}/002.img').readAsBytesSync(), jpeg);
      },
    );

    test('halaman web ditolak: content-type dan magic bytes', () async {
      final html = MockClient(
        (_) async => http.Response(
          '<html></html>',
          200,
          headers: {'content-type': 'text/html'},
        ),
      );
      await expectLater(
        unduhChapterKeFolder(
          folder: Directory('${tmp.path}/a'),
          ambilChapter: () async => chapterContoh(halaman: 1),
          nomorCadangan: '2',
          client: html,
        ),
        throwsA(
          isA<GalatUnduhChapter>().having(
            (e) => e.pesan,
            'pesan',
            contains('halaman web'),
          ),
        ),
      );
      final menyamar = MockClient(
        (_) async => http.Response.bytes('<html></html>'.codeUnits, 200),
      );
      await expectLater(
        unduhChapterKeFolder(
          folder: Directory('${tmp.path}/b'),
          ambilChapter: () async => chapterContoh(halaman: 1),
          nomorCadangan: '2',
          client: menyamar,
        ),
        throwsA(
          isA<GalatUnduhChapter>().having(
            (e) => e.pesan,
            'pesan',
            contains('bukan gambar'),
          ),
        ),
      );
      // Tidak ada .part/halaman sisa yang bisa dikira valid.
      expect(File('${tmp.path}/b/001.img').existsSync(), isFalse);
      expect(File('${tmp.path}/b/001.img.part').existsSync(), isFalse);
    });

    test('HTTP galat + chapter kosong', () async {
      final klien = MockClient((_) async => http.Response('no', 403));
      await expectLater(
        unduhChapterKeFolder(
          folder: Directory('${tmp.path}/a'),
          ambilChapter: () async => chapterContoh(halaman: 1),
          nomorCadangan: '2',
          client: klien,
        ),
        throwsA(
          isA<GalatUnduhChapter>().having(
            (e) => e.pesan,
            'pesan',
            contains('HTTP 403'),
          ),
        ),
      );
      await expectLater(
        unduhChapterKeFolder(
          folder: Directory('${tmp.path}/b'),
          ambilChapter: () async => chapterContoh(halaman: 0),
          nomorCadangan: '2',
          client: klien,
        ),
        throwsA(isA<GalatUnduhChapter>()),
      );
    });

    test('dijeda di tengah lalu dilanjutkan dari halaman terakhir', () async {
      final folder = Directory('${tmp.path}/ch2');
      var berhenti = false;
      final klien = MockClient((_) async => http.Response.bytes(jpeg, 200));
      await expectLater(
        unduhChapterKeFolder(
          folder: folder,
          ambilChapter: () async => chapterContoh(),
          nomorCadangan: '2',
          client: klien,
          berhenti: () => berhenti,
          onProgres: (s, t, b) {
            if (s == 1) berhenti = true;
          },
        ),
        throwsA(isA<DijedaUnduh>()),
      );
      expect(File('${folder.path}/001.img').existsSync(), isTrue);
      expect(File('${folder.path}/chapter.json').existsSync(), isFalse);

      final diminta = <String>[];
      final hasil = await unduhChapterKeFolder(
        folder: folder,
        ambilChapter: () async => chapterContoh(),
        nomorCadangan: '2',
        client: MockClient((req) async {
          diminta.add(req.url.path);
          return http.Response.bytes(jpeg, 200);
        }),
      );
      expect(diminta, ['/2.jpg', '/3.jpg']);
      expect(hasil.jumlahHalaman, 3);
    });

    test('pembatas laju server diulang, galat lain tidak', () async {
      var coba = 0;
      final hasil = await unduhChapterKeFolder(
        folder: Directory('${tmp.path}/ch2'),
        ambilChapter: () async {
          if (++coba < 3) throw Exception('Terlalu banyak permintaan');
          return chapterContoh(halaman: 1);
        },
        nomorCadangan: '2',
        client: MockClient((_) async => http.Response.bytes(jpeg, 200)),
        jedaUlang: Duration.zero,
      );
      expect(coba, 3);
      expect(hasil.jumlahHalaman, 1);

      var cobaLain = 0;
      await expectLater(
        unduhChapterKeFolder(
          folder: Directory('${tmp.path}/lain'),
          ambilChapter: () async {
            cobaLain++;
            throw Exception('Server meledak');
          },
          nomorCadangan: '2',
          jedaUlang: Duration.zero,
        ),
        throwsA(isA<Exception>()),
      );
      expect(cobaLain, 1);
    });
  });

  group('store/antrean unduhan komik', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('kyora_store_test');
      SharedPreferences.setMockInitialValues({});
    });
    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    Future<void> tunggu(DownloadTask t, String status) async {
      for (var i = 0; i < 200 && t.status != status; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(t.status, status, reason: 'galat: ${t.error}');
    }

    test(
      'enqueue komik selesai, tersimpan, chapterLokal hanya-unduhan',
      () async {
        final prefs = await SharedPreferences.getInstance();
        var ambil = 0;
        final manajer = DownloadManager.untukTes(
          root: tmp,
          klienGambar: MockClient((_) async => http.Response.bytes(jpeg, 200)),
          pengambilChapter: (slug) async {
            ambil++;
            return chapterContoh(halaman: 2);
          },
        );
        await manajer.init(prefs);

        final t2 = await manajer.enqueueKomik(
          episodeSlug: 'mg--seri-chapter-2',
          animeSlug: 'mg--seri',
          animeTitle: 'Seri',
          episodeTitle: 'Chapter 2',
          episodeNumber: '2',
          poster: '',
          quality: 'Sedang',
        );
        await tunggu(t2!, 'done');
        expect(t2.received, 2);
        expect(t2.total, 2);
        expect(t2.sizeBytes, jpeg.length * 2);
        expect(t2.quality, 'Sedang');
        expect(File(t2.filePath).existsSync(), isTrue);

        // Sudah selesai: tidak diunduh ulang.
        final lagi = await manajer.enqueueKomik(
          episodeSlug: 'mg--seri-chapter-2',
          animeSlug: 'mg--seri',
          animeTitle: 'Seri',
          episodeTitle: 'Chapter 2',
          episodeNumber: '2',
          poster: '',
          quality: 'Tajam',
        );
        expect(identical(lagi, t2), isTrue);
        expect(ambil, 1);

        final t3 = await manajer.enqueueKomik(
          episodeSlug: 'mg--seri-chapter-3',
          animeSlug: 'mg--seri',
          animeTitle: 'Seri',
          episodeTitle: 'Chapter 3',
          episodeNumber: '3',
          poster: '',
          quality: 'Tajam',
        );
        await tunggu(t3!, 'done');

        // Muat ulang dari prefs yang sama (simulasi app dibuka lagi).
        final manajer2 = DownloadManager.untukTes(root: tmp);
        await manajer2.init(prefs);
        expect(manajer2.tasks.length, 2);
        final lokal = manajer2.chapterLokal(
          'mg--seri-chapter-2',
          hanyaUnduhan: true,
        )!;
        expect(lokal.halaman.length, 2);
        expect(lokal.seriJudul, 'Seri');
        // Navigasi dibatasi yang terunduh: sebelum kosong (chapter 1
        // tidak terunduh), sesudah chapter 3.
        expect(lokal.sebelum, '');
        expect(lokal.sesudah, 'mg--seri-chapter-3');
        expect(lokal.daftar.map((e) => e.slug), [
          'mg--seri-chapter-2',
          'mg--seri-chapter-3',
        ]);
        // Tanpa hanyaUnduhan, navigasi manifes apa adanya.
        final bebas = manajer2.chapterLokal('mg--seri-chapter-2')!;
        expect(bebas.sebelum, 'mg--seri-chapter-1');

        // Hapus satu chapter: folder + catatan hilang.
        final folder = Directory(t2.directory);
        await manajer2.delete('mg--seri-chapter-2');
        expect(manajer2.byEpisode('mg--seri-chapter-2'), isNull);
        expect(folder.existsSync(), isFalse);
        expect(manajer2.chapterLokal('mg--seri-chapter-2'), isNull);

        // Hapus semua judul.
        await manajer2.hapusJudul('mg--seri');
        expect(manajer2.tasks, isEmpty);
      },
    );

    test('gagal lalu retryAll; jeda lalu lanjutkan', () async {
      final prefs = await SharedPreferences.getInstance();
      var gagal = true;
      final manajer = DownloadManager.untukTes(
        root: tmp,
        klienGambar: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return http.Response.bytes(jpeg, 200);
        }),
        pengambilChapter: (slug) async {
          if (gagal) throw Exception('Server meledak');
          return chapterContoh(halaman: 3);
        },
      );
      await manajer.init(prefs);
      final t = await manajer.enqueueKomik(
        episodeSlug: 'mg--seri-chapter-2',
        animeSlug: 'mg--seri',
        animeTitle: 'Seri',
        episodeTitle: 'Chapter 2',
        episodeNumber: '2',
        poster: '',
        quality: 'Tajam',
      );
      await tunggu(t!, 'error');
      expect(t.error, isNotEmpty);

      gagal = false;
      await manajer.retryAll();
      await tunggu(t, 'done');
      expect(manajer.chapterLokal('mg--seri-chapter-2'), isNotNull);
    });

    test('jeda di tengah unduhan lalu resume sampai selesai', () async {
      final prefs = await SharedPreferences.getInstance();
      final manajer = DownloadManager.untukTes(
        root: tmp,
        klienGambar: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          return http.Response.bytes(jpeg, 200);
        }),
        pengambilChapter: (slug) async => chapterContoh(halaman: 4),
      );
      await manajer.init(prefs);
      final t = await manajer.enqueueKomik(
        episodeSlug: 'mg--seri-chapter-2',
        animeSlug: 'mg--seri',
        animeTitle: 'Seri',
        episodeTitle: 'Chapter 2',
        episodeNumber: '2',
        poster: '',
        quality: 'Tajam',
      );
      await manajer.pause('mg--seri-chapter-2');
      await tunggu(t!, 'paused');
      expect(t.received, lessThan(4));

      await manajer.resume('mg--seri-chapter-2');
      await tunggu(t, 'done');
      expect(t.received, 4);
      expect(t.total, 4);
    });
  });

  group('kecilkan halaman komik (Sedang/Hemat)', () {
    // Gambar berisik supaya JPEG hasil resize benar-benar lebih kecil
    // dari PNG aslinya (gambar polos akan ditolak aturan Kotlin).
    List<int> pngBerisik(int lebar, int tinggi) {
      final gambar = img.Image(width: lebar, height: tinggi);
      var benih = 42;
      for (final piksel in gambar) {
        benih = (benih * 1103515245 + 12345) & 0x7fffffff;
        piksel.setRgb(benih & 0xff, (benih >> 8) & 0xff, (benih >> 16) & 0xff);
      }
      return img.encodePng(gambar);
    }

    test('batas persis Kotlin: Sedang 720/82, Hemat 480/72', () {
      expect(batasKecilkanKomik('Sedang'), (720, 82));
      expect(batasKecilkanKomik('Hemat'), (480, 72));
      expect(batasKecilkanKomik('Tajam'), isNull);
    });

    test('resize ke lebar maks JPEG; kecil/GIF/rusak tetap asli', () {
      final asli = pngBerisik(1000, 80);
      final sedang = kecilkanHalamanKomik(asli, 720, 82)!;
      expect(sedang.take(3), [0xFF, 0xD8, 0xFF]);
      expect(img.decodeImage(sedang)!.width, 720);
      final hemat = kecilkanHalamanKomik(asli, 480, 72)!;
      expect(img.decodeImage(hemat)!.width, 480);
      // Sudah cukup kecil / GIF / bukan gambar: null = pakai asli.
      expect(kecilkanHalamanKomik(pngBerisik(600, 40), 720, 82), isNull);
      expect(kecilkanHalamanKomik('GIF89a....'.codeUnits, 720, 82), isNull);
      expect(kecilkanHalamanKomik(jpeg, 720, 82), isNull);
    });

    test('mesin: kualitas Sedang menyimpan halaman 720px', () async {
      final tmp = await Directory.systemTemp.createTemp('kyora_resize_test');
      addTearDown(() => tmp.delete(recursive: true));
      final asli = pngBerisik(1000, 80);
      final hasil = await unduhChapterKeFolder(
        folder: Directory('${tmp.path}/ch'),
        ambilChapter: () async => chapterContoh(halaman: 1),
        nomorCadangan: '2',
        kualitas: 'Sedang',
        client: MockClient((_) async => http.Response.bytes(asli, 200)),
      );
      final halaman = File('${tmp.path}/ch/001.img');
      expect(img.decodeImage(await halaman.readAsBytes())!.width, 720);
      expect(hasil.ukuranBytes, await halaman.length());
      expect(hasil.ukuranBytes, lessThan(asli.length));
    });
  });
}
