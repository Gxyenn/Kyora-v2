import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/profile_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudApi {
  bool gagal = false;
  List<Anime> serverBookmarks = [];
  List<WatchEntry> entries = [];

  @override
  Future<List<Anime>> bookmarks(String sub) async {
    if (gagal) throw const AppFailure('Offline');
    return [...serverBookmarks];
  }

  @override
  Future<List<WatchEntry>> history(String sub) async {
    if (gagal) throw const AppFailure('Offline');
    return [...entries];
  }

  @override
  Future<void> deleteHistoryAnime(String sub, String animeSlug) async {
    entries = entries.where((e) => e.animeSlug != animeSlug).toList();
  }

  @override
  Future<int?> fetchXp(String sub) async => null;
}

class _Catalog extends CatalogApi {
  _Catalog(super.preferences);
  @override
  Future<AnimeDetail> detail(String slug) async =>
      AnimeDetail.fromJson({'slug': slug, 'title': 'Judul', 'synopsis': 'Isi'});
}

WatchEntry _ep(String anime, int nomor, {int updatedAt = 100}) => WatchEntry(
  animeSlug: anime,
  animeTitle: 'Anime ${anime.toUpperCase()}',
  episodeSlug: '$anime-episode-$nomor',
  episodeTitle: 'Episode $nomor',
  positionMs: 500,
  durationMs: 1000,
  updatedAt: updatedAt,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  late _Cloud cloud;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    cloud = _Cloud();
    app = AppState(prefs, cloud: cloud, catalog: _Catalog(prefs))
      ..user = UserProfile.fromJson({'id': 'user-a'});
  });
  tearDown(() => app.dispose());

  Future<void> mount(WidgetTester tester, {bool history = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          builder: (context, inner) =>
              KyoraDimensScope(dimens: KyoraDimens.hitung(390), child: inner!),
          home: Scaffold(
            body: CollectionScreen(embedded: true, history: history),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('kosong: judul Koleksi, tab, pesan Indonesia', (tester) async {
    await mount(tester);
    expect(find.text('Koleksi'), findsOneWidget);
    expect(find.text('Bookmark'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Belum ada bookmark'), findsOneWidget);
    expect(
      find.text('Tandai anime dengan tombol Simpan di halaman detail.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada riwayat'), findsOneWidget);
    expect(
      find.text('Anime yang kamu tonton akan tampil di sini.'),
      findsOneWidget,
    );
    expect(tester.takeException(), null);
  });

  testWidgets('bookmark tampil tanpa label jumlah', (tester) async {
    cloud.serverBookmarks = [
      const Anime(slug: 'a', title: 'Judul A', synopsis: 'Sinopsis'),
    ];
    await mount(tester);
    expect(find.text('Judul A'), findsOneWidget);
    expect(find.textContaining('Bookmark ('), findsNothing);
  });

  testWidgets('riwayat satu kartu per anime + popup + mode pilih + hapus', (
    tester,
  ) async {
    cloud.entries = [
      _ep('a', 1, updatedAt: 900),
      _ep('a', 5, updatedAt: 300),
      _ep('b', 2, updatedAt: 800),
    ];
    app.history = [...cloud.entries];
    await mount(tester, history: true);
    // Wakil grup A = episode 5 (tertinggi), bukan episode 1 terbaru.
    expect(find.text('Anime A'), findsOneWidget);
    expect(find.text('Episode 5'), findsOneWidget);
    expect(find.text('Episode 1'), findsNothing);
    expect(find.text('50% ditonton'), findsWidgets);

    await tester.longPress(find.text('Anime A'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih'), findsOneWidget);
    expect(find.text('Hapus riwayat ini'), findsOneWidget);
    expect(find.text('Tutup'), findsOneWidget);

    await tester.tap(find.text('Pilih'));
    await tester.pumpAndSettle();
    expect(find.text('1 terpilih'), findsOneWidget);
    expect(find.text('Pilih semua'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus 1 riwayat?'), findsOneWidget);
    await tester.tap(find.text('Hapus').last);
    await tester.pumpAndSettle();
    expect(find.text('Anime A'), findsNothing);
    expect(find.text('Anime B'), findsOneWidget);
    expect(app.history.map((e) => e.animeSlug), ['b']);
    expect(tester.takeException(), null);
  });

  testWidgets('galat sinkron + kosong: pesan galat dengan coba lagi', (
    tester,
  ) async {
    cloud.gagal = true;
    await mount(tester);
    expect(find.text('Belum bisa memuat'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum bisa memuat'), findsOneWidget);
    expect(tester.takeException(), null);
  });
}
