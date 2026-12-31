import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/ui/widgets/common.dart';

Anime _anime(String slug, String tanggal) =>
    Anime(slug: slug, title: slug, tanggal: tanggal);

void main() {
  group('umurHariRilis', () {
    test('teks relatif hari ini dan kemarin', () {
      expect(umurHariRilis('30 detik lalu'), 0);
      expect(umurHariRilis('5 menit lalu'), 0);
      expect(umurHariRilis('3 jam lalu'), 0);
      expect(umurHariRilis('Baru saja'), 0);
      expect(umurHariRilis('Hari ini'), 0);
      expect(umurHariRilis('Kemarin'), 1);
    });

    test('n hari dalam 0..6, selebihnya null', () {
      expect(umurHariRilis('2 hari lalu'), 2);
      expect(umurHariRilis('6 hari lalu'), 6);
      expect(umurHariRilis('7 hari lalu'), isNull);
      expect(umurHariRilis('2 minggu lalu'), isNull);
      expect(umurHariRilis(''), isNull);
      expect(umurHariRilis('20 Jun 2026'), isNull);
    });

    test('tanggal mutlak ISO dan DD/MM/YYYY bila diteruskan proksi', () {
      final kini = DateTime(2026, 12, 31, 22);
      expect(
        umurHariRilis('2026-12-31T10:00:00.000Z', sekarang: kini),
        0,
      );
      expect(umurHariRilis('29/12/2026', sekarang: kini), 2);
      expect(umurHariRilis('20/12/2026', sekarang: kini), isNull);
    });
  });

  group('sintesisJadwalKomik', () {
    // 2026-12-23 = Rabu.
    final rabu = DateTime(2026, 12, 23);

    test('kelompok per hari, umur menaik, nama hari Indonesia', () {
      final hari = sintesisJadwalKomik([
        _anime('mg--a', '2 hari lalu'),
        _anime('mg--b', '1 jam lalu'),
        _anime('mg--c', 'kemarin'),
        _anime('mg--d', '5 menit lalu'),
        _anime('mg--e', '6 hari lalu'),
      ], sekarang: rabu);
      expect(hari.map((d) => d.day), ['Rabu', 'Selasa', 'Senin', 'Kamis']);
      expect(hari.map((d) => d.slug), ['rabu', 'selasa', 'senin', 'kamis']);
      expect(hari.first.count, 2);
      expect(hari.first.isToday, isTrue);
      expect(hari[1].isToday, isFalse);
      expect(hari.first.items.map((a) => a.slug), ['mg--b', 'mg--d']);
    });

    test('duplikat slug dan rilis tua/tidak terbaca dibuang', () {
      final hari = sintesisJadwalKomik([
        _anime('mg--a', '1 jam lalu'),
        _anime('mg--a', '2 jam lalu'),
        _anime('mg--b', '9 hari lalu'),
        _anime('mg--c', ''),
      ], sekarang: rabu);
      expect(hari, hasLength(1));
      expect(hari.single.items, hasLength(1));
    });

    test('kosong bila tidak ada rilis 7 hari', () {
      expect(
        sintesisJadwalKomik([_anime('mg--a', '1 bulan lalu')], sekarang: rabu),
        isEmpty,
      );
    });
  });

  group('field updated kartu katalog', () {
    test('komik mengutamakan updated relatif atas tanggal rilis', () {
      final komik = Anime.fromJson({
        'slug': 'judul',
        'title': 'Judul',
        'type': 'Manhwa',
        'released': '04/10/2019',
        'updated': '5 jam lalu',
        'latest_chapter_slug': 'judul-chapter-252',
      });
      expect(komik.tanggal, '5 jam lalu');
      expect(umurHariRilis(komik.tanggal), 0);
    });

    test('anime tetap mengutamakan aired atas updated', () {
      final anime = Anime.fromJson({
        'slug': 'judul',
        'title': 'Judul',
        'type': 'Anime',
        'aired': 'Oct 20, 1999',
        'updated': '1 jam lalu',
      });
      expect(anime.tanggal, 'Oct 20, 1999');
    });
  });

  group('badge kartu', () {
    test('episodeBadgeText membuang awalan, wajib angka', () {
      expect(episodeBadgeText('Episode 12'), '12');
      expect(episodeBadgeText('Eps 3'), '3');
      expect(episodeBadgeText('Ch. 45.5'), '45.5');
      expect(episodeBadgeText('12'), '12');
      expect(episodeBadgeText('Ongoing'), isNull);
      expect(episodeBadgeText(''), isNull);
    });

    test('formatScore satu desimal', () {
      expect(formatScore('9.30'), '9.3');
      expect(formatScore('8'), '8.0');
      expect(formatScore('N/A'), 'N/A');
    });

    testWidgets('AnimeTile: badge CH untuk komik, skor terformat', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 130,
              child: AnimeTile(
                const Anime(
                  slug: 'mg--judul',
                  title: 'Judul Komik',
                  episode: 'Ch. 12',
                  score: '9.30',
                  type: 'Manga',
                ),
                onTap: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('CH 12'), findsOneWidget);
      expect(find.text('9.3'), findsOneWidget);
      expect(find.text('Judul Komik'), findsOneWidget);
    });
  });
}
