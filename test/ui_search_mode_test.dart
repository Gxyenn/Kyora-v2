import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/search_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Katalog palsu: mencatat (mode, aksi, kueri) tiap panggilan dan bisa
/// diprogram per tes (hasil kosong, galat, atau future yang ditahan).
class _FakeCatalog extends CatalogApi {
  _FakeCatalog(super.preferences);

  final List<(String, String, String?)> calls = [];
  Future<CatalogPage> Function(String mode, String? query, int page)? handler;

  @override
  Future<List<Genre>> genres({String? mode, bool refresh = false}) async => [
    const Genre('Action', 'action'),
  ];

  @override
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
  }) {
    final m = mode ?? this.mode;
    calls.add((m, actionIn, query));
    final h = handler;
    if (h != null) return h(m, query, page);
    return Future.value(_halaman(m, query, page));
  }

  static CatalogPage _halaman(String mode, String? query, int page) =>
      CatalogPage(
        items: [
          Anime(slug: '$mode-${query ?? ''}', title: 'Hasil $mode $query'),
        ],
        page: page,
        nextPage: 0,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppState app;
  late _FakeCatalog catalog;

  Future<void> siapkan([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    catalog = _FakeCatalog(sp);
    app = AppState(sp, catalog: catalog);
  }

  tearDown(() => app.dispose());

  Future<void> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          restorationScopeId: 'kyora',
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(390),
              child: inner!,
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(body: SafeArea(child: SearchScreen())),
                    ),
                  ),
                  child: const Text('Buka cari'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Buka cari'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  String hint(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText!;

  Future<void> ketikDanTunggu(WidgetTester tester, String kata) async {
    await tester.enterText(find.byType(TextField), kata);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('tanpa tab Anime/Pengguna; hint dan hasil mengikuti mode aktif, '
      'ganti mode saat search terbuka mempertahankan kueri dan mencari ulang', (
    tester,
  ) async {
    await siapkan();
    await mount(tester);

    expect(find.text('Pengguna'), findsNothing);
    expect(find.text('Anime'), findsNothing);
    expect(hint(tester), 'Cari judul anime…');

    await ketikDanTunggu(tester, 'naruto');
    expect(find.text('Hasil anime naruto'), findsOneWidget);
    expect(catalog.calls, contains(('anime', 'search', 'naruto')));

    await app.setContentMode('manga');
    await tester.pump();
    await tester.pump();
    await tester.pump();

    // Kueri dipertahankan, hasil mode lama hilang, pencarian diulang
    // untuk mode baru tanpa menunggu ketikan berikutnya.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'naruto',
    );
    expect(hint(tester), 'Cari judul manga…');
    expect(find.text('Hasil anime naruto'), findsNothing);
    expect(find.text('Hasil manga naruto'), findsOneWidget);
    expect(catalog.calls, contains(('manga', 'search', 'naruto')));
    expect(tester.takeException(), null);
  });

  testWidgets('riwayat berganti mengikuti mode saat search terbuka', (
    tester,
  ) async {
    await siapkan({
      'kyora_search_recent': ['bleach'],
      'kyora_search_recent_manga': ['one piece'],
    });
    await mount(tester);
    expect(find.text('bleach'), findsOneWidget);
    expect(find.text('one piece'), findsNothing);

    await app.setContentMode('manga');
    await tester.pump();
    await tester.pump();
    expect(find.text('one piece'), findsOneWidget);
    expect(find.text('bleach'), findsNothing);

    await app.setContentMode('anime');
    await tester.pump();
    await tester.pump();
    expect(find.text('bleach'), findsOneWidget);
    expect(find.text('one piece'), findsNothing);
    expect(tester.takeException(), null);
  });

  testWidgets(
    'ketik cepat dan ganti mode di tengah request: hasil lama tidak menimpa',
    (tester) async {
      await siapkan();
      final tertahan = <String, Completer<CatalogPage>>{};
      catalog.handler = (mode, query, page) {
        final c = Completer<CatalogPage>();
        tertahan['$mode:$query'] = c;
        return c.future;
      };
      await mount(tester);

      // Request anime untuk "nar" jalan dan tertahan.
      await tester.enterText(find.byType(TextField), 'nar');
      await tester.pump(const Duration(milliseconds: 500));
      expect(tertahan.containsKey('anime:nar'), isTrue);
      // Skeleton hasil setinggi baris asli (176).
      expect(find.byType(AnimeListSkeleton), findsWidgets);
      expect(
        tester.getSize(find.byType(KyoraListRowSkeleton).first).height,
        176,
      );

      // Ketik lanjut lalu ganti mode sebelum debounce selesai.
      await tester.enterText(find.byType(TextField), 'naruto');
      await app.setContentMode('manga');
      await tester.pump();
      await tester.pump();
      expect(tertahan.containsKey('manga:naruto'), isTrue);

      // Mode baru selesai duluan, mode lama menyusul belakangan.
      tertahan['manga:naruto']!.complete(
        _FakeCatalog._halaman('manga', 'naruto', 1),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Hasil manga naruto'), findsOneWidget);

      tertahan['anime:nar']!.complete(_FakeCatalog._halaman('anime', 'nar', 1));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('Hasil manga naruto'), findsOneWidget);
      expect(find.text('Hasil anime nar'), findsNothing);
      expect(tester.takeException(), null);
    },
  );

  testWidgets('hasil kosong dan galat jaringan tampil, coba lagi pulih', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = (mode, query, page) async =>
        CatalogPage(items: const [], page: page, nextPage: 0);
    await mount(tester);
    await ketikDanTunggu(tester, 'zzzqqq');
    expect(find.text('Anime tidak ditemukan'), findsOneWidget);
    expect(tester.takeException(), null);

    catalog.handler = (mode, query, page) async =>
        throw const AppFailure('Koneksi terputus. Periksa internet.');
    await ketikDanTunggu(tester, 'naruto');
    expect(find.text('Koneksi terputus. Periksa internet.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);

    catalog.handler = null;
    await tester.tap(find.text('Coba lagi'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hasil anime naruto'), findsOneWidget);
    expect(tester.takeException(), null);
  });

  testWidgets(
    'tutup search saat request jalan, buka lagi: tidak ada exception',
    (tester) async {
      await siapkan();
      final tertahan = Completer<CatalogPage>();
      catalog.handler = (mode, query, page) => tertahan.future;
      await mount(tester);
      await tester.enterText(find.byType(TextField), 'naruto');
      await tester.pump(const Duration(milliseconds: 500));

      // Tutup rute selagi request belum selesai, lalu selesaikan request.
      Navigator.of(tester.element(find.byType(SearchScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      tertahan.complete(_FakeCatalog._halaman('anime', 'naruto', 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(tester.takeException(), null);

      // Buka lagi dan cari seperti biasa.
      catalog.handler = null;
      await tester.tap(find.text('Buka cari'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await ketikDanTunggu(tester, 'bleach');
      expect(find.text('Hasil anime bleach'), findsOneWidget);
      expect(tester.takeException(), null);
    },
  );
}
