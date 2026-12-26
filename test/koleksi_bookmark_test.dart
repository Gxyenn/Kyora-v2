import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudApi {
  bool failMutasi = false;
  bool failAmbilBookmark = false;
  List<Anime> server = [];
  List<WatchEntry> entries = [];

  @override
  Future<UserProfile> me() async =>
      UserProfile.fromJson({'id': 'user-a', 'name': 'Nakama'});
  @override
  Future<List<Anime>> bookmarks(String sub) async {
    if (failAmbilBookmark) throw const AppFailure('Offline');
    return [...server];
  }

  @override
  Future<void> bookmark(String sub, Anime anime, bool add) async {
    if (failMutasi) throw const AppFailure('Offline');
    server = [if (add) anime, ...server.where((a) => a.slug != anime.slug)];
  }

  @override
  Future<List<WatchEntry>> history(String sub) async => entries;
  @override
  Future<int?> fetchXp(String sub) async => null;
}

class _Catalog extends CatalogApi {
  _Catalog(super.preferences);
  @override
  Future<AnimeDetail> detail(String slug) async => AnimeDetail.fromJson({
    'slug': slug,
    'title': 'Judul',
    'synopsis': 'Sinopsis lengkap',
    'studio': 'Studio X',
    'genres': [
      {'name': 'Action', 'slug': 'action'},
    ],
  });
}

Anime _anime(String slug, {String synopsis = ''}) =>
    Anime(slug: slug, title: 'Judul $slug', synopsis: synopsis);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late _Cloud cloud;
  late AppState app;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cloud = _Cloud();
    app = AppState(prefs, cloud: cloud, catalog: _Catalog(prefs))
      ..user = UserProfile.fromJson({'id': 'user-a'});
  });
  tearDown(() => app.dispose());

  test(
    'tambah offline: langsung lokal + antre, terkirim saat online',
    () async {
      cloud.failMutasi = true;
      await app.toggleBookmark(_anime('a'));
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 1);
      expect(prefs.getString('bookmark-pending:user-a'), contains('"a"'));
      await app.sync();
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 1);
      expect(cloud.server, isEmpty);
      cloud.failMutasi = false;
      await app.sync();
      expect(cloud.server.map((a) => a.slug), ['a']);
      expect(app.bookmarkPendingCount, 0);
    },
  );

  test('hapus offline: tombstone menahan salinan server', () async {
    cloud.server = [_anime('a'), _anime('b')];
    await app.sync();
    expect(app.bookmarks.map((a) => a.slug), ['a', 'b']);
    cloud.failMutasi = true;
    await app.toggleBookmark(_anime('a'));
    expect(app.bookmarks.map((a) => a.slug), ['b']);
    await app.sync();
    expect(app.bookmarks.map((a) => a.slug), ['b']);
    cloud.failMutasi = false;
    await app.sync();
    expect(cloud.server.map((a) => a.slug), ['b']);
    expect(app.bookmarkPendingCount, 0);
  });

  test('sinkron union: lokal dan server sama-sama dipertahankan', () async {
    cloud.failMutasi = true;
    await app.toggleBookmark(_anime('x'));
    cloud.server = [_anime('y')]; // ditambah dari perangkat lain
    await app.sync();
    expect(app.bookmarks.map((a) => a.slug), ['y', 'x']);
    cloud.failMutasi = false;
    await app.sync();
    expect(cloud.server.map((a) => a.slug), containsAll(['x', 'y']));
    expect(app.bookmarks.map((a) => a.slug), containsAll(['x', 'y']));
  });

  test(
    'konflik tambah-hapus-tambah offline: operasi terakhir menang',
    () async {
      cloud.failMutasi = true;
      await app.toggleBookmark(_anime('a'));
      await app.toggleBookmark(_anime('a'));
      await app.toggleBookmark(_anime('a'));
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 1);
      cloud.failMutasi = false;
      await app.sync();
      expect(cloud.server.map((a) => a.slug), ['a']);
      expect(app.bookmarkPendingCount, 0);
    },
  );

  test('hapus lalu tambah lagi offline: tidak hilang saat sinkron', () async {
    cloud.server = [_anime('a')];
    await app.sync();
    cloud.failMutasi = true;
    await app.toggleBookmark(_anime('a'));
    await app.toggleBookmark(_anime('a'));
    expect(app.isBookmarked('a'), true);
    await app.sync();
    expect(app.isBookmarked('a'), true);
    // Tujuan antrean (ada di server) sudah tercapai: antrean gugur.
    expect(app.bookmarkPendingCount, 0);
  });

  test(
    'salinan lokal lengkap menang atas data cloud tipis + tersimpan',
    () async {
      app.bookmarks = [
        const Anime(
          slug: 'a',
          title: 'Judul a',
          synopsis: 'Sinopsis lokal',
          studio: 'Studio Lokal',
          genres: ['Action'],
          tanggal: '2026-01-01',
        ),
      ];
      cloud.server = [_anime('a')];
      await app.sync();
      final a = app.bookmarks.single;
      expect(a.synopsis, 'Sinopsis lokal');
      expect(a.genres, ['Action']);
      final tersimpan =
          jsonDecode(prefs.getString('bookmarks:user-a')!) as List;
      expect((tersimpan.single as Map)['synopsis'], 'Sinopsis lokal');
      expect((tersimpan.single as Map)['aired'], '2026-01-01');
    },
  );

  test('antrean bertahan melewati restart aplikasi', () async {
    cloud.failMutasi = true;
    await app.toggleBookmark(_anime('a'));
    FlutterSecureStorage.setMockInitialValues({
      'kyora-session': 'session-test',
      'kyora-profile': jsonEncode({'id': 'user-a', 'name': 'Nakama'}),
    });
    final app2 = AppState(prefs, cloud: cloud, catalog: _Catalog(prefs));
    addTearDown(app2.dispose);
    await app2.initialize();
    expect(app2.isBookmarked('a'), true);
    expect(app2.bookmarkPendingCount, 1);
    cloud.failMutasi = false;
    await app2.sync();
    expect(cloud.server.map((a) => a.slug), ['a']);
    expect(app2.bookmarkPendingCount, 0);
  });

  test('bookmark tipis dilengkapi dari detail saat diminta', () async {
    cloud.server = [_anime('a')];
    await app.sync(lengkapiBookmark: true);
    expect(app.bookmarks.single.synopsis, 'Sinopsis lengkap');
    expect(app.bookmarks.single.studio, 'Studio X');
    expect(app.bookmarks.single.genres, ['Action']);
  });

  test('galat bookmark tidak menghalangi sinkron riwayat', () async {
    cloud.failAmbilBookmark = true;
    cloud.entries = [
      const WatchEntry(
        animeSlug: 'a',
        animeTitle: 'A',
        episodeSlug: 'a-episode-1',
        episodeTitle: 'Episode 1',
        positionMs: 10,
        durationMs: 100,
        updatedAt: 100,
      ),
    ];
    await app.sync();
    expect(app.history.single.episodeSlug, 'a-episode-1');
    expect(app.syncError, isNotNull);
    expect(app.koleksiSyncing, false);
  });

  test('toggle cepat tambah-hapus: hasil akhir konsisten di server', () async {
    await app.toggleBookmark(_anime('a'));
    await app.toggleBookmark(_anime('a'));
    expect(app.isBookmarked('a'), false);
    await app.sync();
    expect(cloud.server, isEmpty);
    expect(app.bookmarkPendingCount, 0);
  });
}
