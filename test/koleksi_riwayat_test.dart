import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kyora/core/config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudApi {
  bool failDelete = false;
  List<WatchEntry> entries = [];
  final List<String> deletedAnime = [];
  final List<String> deletedEpisodes = [];
  int clearCalls = 0;

  @override
  Future<List<Anime>> bookmarks(String sub) async => const [];
  @override
  Future<List<WatchEntry>> history(String sub) async => entries;
  @override
  Future<void> progress(String sub, WatchEntry entry) async {
    entries = [
      entry,
      ...entries.where((e) => e.episodeSlug != entry.episodeSlug),
    ];
  }

  @override
  Future<void> deleteHistoryAnime(String sub, String animeSlug) async {
    if (failDelete) throw const AppFailure('Offline');
    deletedAnime.add(animeSlug);
    entries = entries.where((e) => e.animeSlug != animeSlug).toList();
  }

  @override
  Future<void> deleteHistoryEpisode(String sub, String episodeSlug) async {
    if (failDelete) throw const AppFailure('Offline');
    deletedEpisodes.add(episodeSlug);
    entries = entries.where((e) => e.episodeSlug != episodeSlug).toList();
  }

  @override
  Future<void> clearHistory(String sub) async {
    if (failDelete) throw const AppFailure('Offline');
    clearCalls++;
    entries = [];
  }

  @override
  Future<int?> fetchXp(String sub) async => null;
}

WatchEntry _ep(
  String anime,
  int nomor, {
  int updatedAt = 100,
  int positionMs = 500,
  int durationMs = 1000,
}) => WatchEntry(
  animeSlug: anime,
  animeTitle: anime.toUpperCase(),
  episodeSlug: '$anime-episode-$nomor',
  episodeTitle: 'Episode $nomor',
  positionMs: positionMs,
  durationMs: durationMs,
  updatedAt: updatedAt,
);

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
    app = AppState(prefs, cloud: cloud)
      ..user = UserProfile.fromJson({'id': 'user-a'});
  });
  tearDown(() => app.dispose());

  test('nomor episode = angka terakhir slug', () {
    expect(episodeNumberFromSlug('5039__judul-anime__episode-2'), 2);
    expect(episodeNumberFromSlug('judul-episode-12'), 12);
    expect(episodeNumberFromSlug('tanpa-angka'), -1);
  });

  test('riwayat dikelompokkan per anime, lanjut = episode tertinggi', () async {
    // Episode 1 dibuka paling baru, tapi perkembangan sudah episode 5.
    app.history = [
      _ep('a', 1, updatedAt: 900),
      _ep('b', 2, updatedAt: 800),
      _ep('a', 5, updatedAt: 300),
      _ep('a', 3, updatedAt: 200),
    ];
    final grup = app.historyByAnime;
    expect(grup.map((g) => g.animeSlug), ['a', 'b']);
    expect(grup.first.episodes.map((e) => e.episodeSlug), [
      'a-episode-5',
      'a-episode-3',
      'a-episode-1',
    ]);
    expect(grup.first.lanjut.episodeSlug, 'a-episode-5');
    expect(app.resumeFor('a')?.episodeSlug, 'a-episode-5');
  });

  test('lanjut = tertinggi belum selesai, semua selesai = tertinggi', () {
    app.history = [
      _ep('a', 5, positionMs: 990), // selesai (>=95%)
      _ep('a', 3, positionMs: 500),
      _ep('a', 1, positionMs: 100, updatedAt: 999),
    ];
    expect(app.resumeFor('a')?.episodeSlug, 'a-episode-3');
    app.history = [_ep('a', 5, positionMs: 990), _ep('a', 3, positionMs: 1000)];
    expect(app.resumeFor('a')?.episodeSlug, 'a-episode-5');
    expect(app.resumeFor('tidak-ada'), null);
  });

  test(
    'hapus grup offline: tombstone menyaring server, lalu terkirim',
    () async {
      cloud.entries = [_ep('a', 1), _ep('a', 2), _ep('b', 1)];
      await app.sync();
      expect(app.historyByAnime.map((g) => g.animeSlug), ['a', 'b']);
      cloud.failDelete = true;
      await app.deleteHistoryAnime('a');
      expect(app.history.map((e) => e.animeSlug), ['b']);
      // Server masih mengembalikan episode lama: tetap tersaring.
      await app.sync();
      expect(app.history.map((e) => e.animeSlug), ['b']);
      cloud.failDelete = false;
      await app.sync();
      expect(cloud.deletedAnime, ['a']);
      expect(app.history.map((e) => e.animeSlug), ['b']);
    },
  );

  test(
    'tonton lagi setelah hapus: entri baru sah, entri lama tetap hilang',
    () async {
      cloud.entries = [_ep('a', 1), _ep('a', 5)];
      await app.sync();
      cloud.failDelete = true;
      await app.deleteHistoryAnime('a');
      expect(app.history, isEmpty);
      final baru = _ep(
        'a',
        2,
        updatedAt: DateTime.now().millisecondsSinceEpoch + 100000,
      );
      await app.saveProgress(baru);
      cloud.failDelete = false;
      await app.sync();
      // Hapus terkirim (menyapu server), entri baru dipertahankan lokal
      // dan dikirim naik lagi; episode lama tidak hidup kembali.
      expect(app.history.map((e) => e.episodeSlug), ['a-episode-2']);
      expect(cloud.entries.map((e) => e.episodeSlug), ['a-episode-2']);
    },
  );

  test(
    'hapus satu episode: grup bertahan, lanjut turun ke episode lain',
    () async {
      cloud.entries = [_ep('a', 5), _ep('a', 3)];
      await app.sync();
      cloud.failDelete = true;
      await app.deleteHistoryEpisode(_ep('a', 5));
      expect(app.historyByAnime.single.lanjut.episodeSlug, 'a-episode-3');
      await app.sync();
      expect(app.history.map((e) => e.episodeSlug), ['a-episode-3']);
      cloud.failDelete = false;
      await app.sync();
      expect(cloud.deletedEpisodes, ['a-episode-5']);
    },
  );

  test('hapus semua offline lalu tonton lagi: yang baru selamat', () async {
    cloud.entries = [_ep('a', 1), _ep('b', 1)];
    await app.sync();
    cloud.failDelete = true;
    await app.clearHistory();
    expect(app.history, isEmpty);
    await app.saveProgress(
      _ep('c', 1, updatedAt: DateTime.now().millisecondsSinceEpoch + 100000),
    );
    cloud.failDelete = false;
    await app.sync();
    expect(cloud.clearCalls, 1);
    expect(app.history.map((e) => e.animeSlug), ['c']);
    expect(cloud.entries.map((e) => e.animeSlug), ['c']);
  });

  test('gabung riwayat: terbaru menang, lokal-saja dikirim naik', () async {
    app.history = [_ep('a', 1, updatedAt: 500, positionMs: 700), _ep('b', 1)];
    cloud.entries = [_ep('a', 1, updatedAt: 900, positionMs: 100)];
    await app.sync();
    expect(app.entryFor('a-episode-1')?.positionMs, 100);
    expect(cloud.entries.map((e) => e.episodeSlug), contains('b-episode-1'));
  });
}
