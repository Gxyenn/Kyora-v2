import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/reader_progress.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/reader_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CatalogPalsu extends CatalogApi {
  _CatalogPalsu(super.preferences, this.halaman);
  final int halaman;
  @override
  Future<ChapterPage> chapter(String slug) async => ChapterPage.fromJson({
    'slug': slug,
    'title': 'Chapter 7',
    'images': [
      for (var i = 0; i < halaman; i++) 'https://contoh.test/$slug/$i.jpg',
    ],
    'navigation': {'prev_chapter': 'ch-6', 'next_chapter': 'ch-8'},
  });
}

class _CloudPalsu extends CloudApi {
  final List<WatchEntry> terkirim = [];
  @override
  Future<void> progress(String sub, WatchEntry entry) async {
    terkirim.add(entry);
  }
}

AnimeDetail _detail() => AnimeDetail.fromJson({
  'slug': 'seri-a',
  'title': 'Seri A',
  'poster': 'https://contoh.test/poster.jpg',
  'chapters': [
    {'slug': 'ch-6', 'title': 'Chapter 6', 'chapter_number': '6'},
    {'slug': 'ch-7', 'title': 'Chapter 7', 'chapter_number': '7'},
    {'slug': 'ch-8', 'title': 'Chapter 8', 'chapter_number': '8'},
  ],
});

void main() {
  group('halamanAwalResume (Kotlin resumePosition + awal)', () {
    test('belum pernah baca -> halaman pertama', () {
      expect(halamanAwalResume(positionMs: 0, durationMs: 0, total: 20), 0);
    });
    test('progres halaman 5 dari 20 -> resume indeks 4', () {
      expect(
        halamanAwalResume(positionMs: 5000, durationMs: 20000, total: 20),
        4,
      );
    });
    test('sudah >=95% -> dibuka lagi dari awal', () {
      expect(
        halamanAwalResume(positionMs: 19000, durationMs: 20000, total: 20),
        0,
      );
      expect(
        halamanAwalResume(positionMs: 20000, durationMs: 20000, total: 20),
        0,
      );
    });
    test('di bawah 95% tetap resume', () {
      expect(
        halamanAwalResume(positionMs: 18000, durationMs: 20000, total: 20),
        17,
      );
    });
    test('total berubah lebih kecil -> dijepit', () {
      expect(
        halamanAwalResume(positionMs: 9000, durationMs: 30000, total: 5),
        4,
      );
    });
  });

  group('nomorTercatat + persenBaca', () {
    test('buka chapter bukan 100%: halaman pertama = 1/total', () {
      final nomor = nomorTercatat(
        halamanPertamaTerlihat: 0,
        total: 20,
        sudahDiAkhir: false,
      );
      expect(nomor, 1);
      expect(persenBaca(nomor, 20), closeTo(0.05, 1e-9));
    });
    test('selesai hanya di halaman akhir', () {
      expect(
        nomorTercatat(
          halamanPertamaTerlihat: 18,
          total: 20,
          sudahDiAkhir: false,
        ),
        19,
      );
      expect(
        nomorTercatat(
          halamanPertamaTerlihat: 12,
          total: 20,
          sudahDiAkhir: true,
        ),
        20,
      );
      expect(persenBaca(20, 20), 1);
    });
  });

  group('xpDihitung', () {
    test('ambang diam 90 detik, auto scroll 300 detik', () {
      const t0 = 1000000;
      expect(
        xpDihitung(
          sekarangMs: t0 + 89999,
          sentuhTerakhirMs: t0,
          autoJalan: false,
        ),
        isTrue,
      );
      expect(
        xpDihitung(
          sekarangMs: t0 + 90000,
          sentuhTerakhirMs: t0,
          autoJalan: false,
        ),
        isFalse,
      );
      expect(
        xpDihitung(
          sekarangMs: t0 + 299999,
          sentuhTerakhirMs: t0,
          autoJalan: true,
        ),
        isTrue,
      );
      expect(
        xpDihitung(
          sekarangMs: t0 + 300000,
          sentuhTerakhirMs: t0,
          autoJalan: true,
        ),
        isFalse,
      );
    });
  });

  group('SetelanBaca', () {
    test('bawaan persis Kotlin', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await SetelanBaca.muat();
      expect(s.kualitas, KualitasGambar.tajam);
      expect(s.arah, ArahBaca.bawah);
      expect(s.kecepatan, 2);
      expect(s.redup, 0);
      expect(s.jarak, isFalse);
      expect(s.layarNyala, isTrue);
      expect(s.lanjutOtomatis, isFalse);
    });
    test('simpan lalu muat lagi', () async {
      SharedPreferences.setMockInitialValues({});
      final s = SetelanBaca(
        kualitas: KualitasGambar.superTajam,
        arah: ArahBaca.kananKiri,
        kecepatan: 5,
        redup: 0.7,
        jarak: true,
        layarNyala: false,
        lanjutOtomatis: true,
      );
      await s.simpan();
      final lagi = await SetelanBaca.muat();
      expect(lagi.kualitas, KualitasGambar.superTajam);
      expect(lagi.arah, ArahBaca.kananKiri);
      expect(lagi.kecepatan, 5);
      expect(lagi.redup, 0.7);
      expect(lagi.jarak, isTrue);
      expect(lagi.layarNyala, isFalse);
      expect(lagi.lanjutOtomatis, isTrue);
    });
    test('migrasi kunci lama Flutter', () async {
      SharedPreferences.setMockInitialValues({
        'reader_arah': 'kiriKanan',
        'reader_kualitas': 'hemat',
      });
      final s = await SetelanBaca.muat();
      expect(s.arah, ArahBaca.kiriKanan);
      // Hemat lama = 0,75x = Sedang di Kotlin.
      expect(s.kualitas, KualitasGambar.sedang);
    });
  });

  group('ReaderProgressStore', () {
    test('simpan/baca per chapter', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ReaderProgressStore();
      await store.simpan('ch-7', 5, 20);
      final baca = await store.baca('ch-7');
      expect(baca?.nomor, 5);
      expect(baca?.total, 20);
      expect(baca?.positionMs, 5000);
      expect(baca?.durationMs, 20000);
      expect(await store.baca('ch-lain'), isNull);
    });
  });

  group('ReaderScreen', () {
    Future<({AppState app, _CloudPalsu cloud})> siapkan(
      WidgetTester tester, {
      Map<String, Object> prefs = const {},
      int halaman = 20,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final sp = await SharedPreferences.getInstance();
      final cloud = _CloudPalsu();
      final app = AppState(
        sp,
        catalog: _CatalogPalsu(sp, halaman),
        cloud: cloud,
      )..user = UserProfile.fromJson({'id': 'u1'});
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: ReaderScreen(
              slug: 'ch-7',
              title: 'Seri A',
              detail: _detail(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return (app: app, cloud: cloud);
    }

    testWidgets('buka chapter mencatat halaman 1, bukan 100%', (tester) async {
      final (:app, :cloud) = await siapkan(tester);
      expect(find.text('1/20'), findsOneWidget);
      expect(cloud.terkirim, isNotEmpty);
      final entry = cloud.terkirim.last;
      expect(entry.episodeSlug, 'ch-7');
      expect(entry.animeSlug, 'seri-a');
      expect(entry.positionMs, 1000);
      expect(entry.durationMs, 20000);
      expect(entry.progress, closeTo(0.05, 1e-9));
      final lokal = await ReaderProgressStore().baca('ch-7');
      expect(lokal?.nomor, 1);
      expect(app.history, isEmpty); // store reader sendiri, bukan koleksi
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('resume ke halaman terakhir yang tersimpan', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ReaderProgressStore().simpan('ch-7', 5, 20);
      final sp = await SharedPreferences.getInstance();
      final cloud = _CloudPalsu();
      final app = AppState(sp, catalog: _CatalogPalsu(sp, 20), cloud: cloud)
        ..user = UserProfile.fromJson({'id': 'u1'});
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: MaterialApp(
            home: ReaderScreen(
              slug: 'ch-7',
              title: 'Seri A',
              detail: _detail(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('5/20'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('daftar chapter terbaru dulu', (tester) async {
      await siapkan(tester);
      await tester.tap(find.byTooltip('Daftar chapter'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final y8 = tester.getTopLeft(find.text('Chapter 8').last).dy;
      final y6 = tester.getTopLeft(find.text('Chapter 6').last).dy;
      expect(y8, lessThan(y6));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('pengaturan baca persis Kotlin dan tersimpan', (tester) async {
      await siapkan(tester);
      await tester.tap(find.byTooltip('Pengaturan baca'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Resolusi gambar'), findsOneWidget);
      expect(find.text('Super'), findsOneWidget);
      expect(find.text('Jarak antar halaman'), findsOneWidget);
      expect(find.text('Layar tetap menyala'), findsOneWidget);
      expect(find.text('Gulir otomatis lanjut chapter'), findsOneWidget);
      expect(find.text('Redupkan layar'), findsOneWidget);
      await tester.tap(find.text('Berjarak'));
      await tester.pump();
      final s = await SetelanBaca.muat();
      expect(s.jarak, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
