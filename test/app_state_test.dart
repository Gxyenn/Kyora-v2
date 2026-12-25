import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryCloud extends CloudApi {
  bool failBookmarks = false, failMe = false;
  int progressWrites = 0;
  List<Anime> saved = [];
  List<WatchEntry> entries = [];
  @override
  Future<UserProfile> me() async {
    if (failMe) throw const AppFailure('Sesi habis', status: 401);
    return UserProfile.fromJson({
      'id': 'user-a',
      'name': 'Nakama',
      'email': 'a@example.test',
    });
  }

  @override
  Future<List<Anime>> bookmarks(String sub) async => saved;
  @override
  Future<List<WatchEntry>> history(String sub) async => entries;
  @override
  Future<void> bookmark(String sub, Anime anime, bool add) async {
    if (failBookmarks) throw const AppFailure('Gagal menyimpan');
  }

  @override
  Future<void> progress(String sub, WatchEntry entry) async {
    progressWrites++;
  }

  @override
  Future<void> logout() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late MemoryCloud cloud;
  late AppState app;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cloud = MemoryCloud();
    app = AppState(prefs, cloud: cloud);
  });
  tearDown(() => app.dispose());
  test(
    'no secure session starts signed out even if old preferences exist',
    () async {
      await prefs.setString('bookmarks:user-a', '[{"slug":"a"}]');
      await app.initialize();
      expect(app.user, null);
      expect(app.bookmarks, isEmpty);
      expect(app.booting, false);
    },
  );
  test(
    'restores server identity and collections using secure Kyora session',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'kyora-session': 'session-test',
        'kyora-profile': jsonEncode({'id': 'user-a', 'name': 'Cached'}),
      });
      cloud.saved = [const Anime(slug: 'real', title: 'Saved')];
      await app.initialize();
      expect(app.user?.name, 'Nakama');
      expect(cloud.session, 'session-test');
      expect(app.bookmarks.single.slug, 'real');
    },
  );
  test('expired server session cannot leave a cached user signed in', () async {
    FlutterSecureStorage.setMockInitialValues({
      'kyora-session': 'expired',
      'kyora-profile': jsonEncode({'id': 'user-a'}),
    });
    cloud.failMe = true;
    await app.initialize();
    expect(app.user, null);
    expect(cloud.session, null);
    expect(app.authError, isNotNull);
  });
  test(
    'failed bookmark mutation is not shown as a successful bookmark',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      cloud.failBookmarks = true;
      await expectLater(
        app.toggleBookmark(const Anime(slug: 'a', title: 'Anime')),
        throwsA(isA<AppFailure>()),
      );
      expect(app.bookmarks, isEmpty);
    },
  );
  test(
    'bookmark mutations use the original slug and persist only for current user',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      const anime = Anime(slug: 'slug', title: 'Anime');
      await app.toggleBookmark(anime);
      expect(app.isBookmarked('slug'), true);
      expect(prefs.getString('bookmarks:user-a'), contains('slug'));
      expect(prefs.getString('bookmarks:user-b'), null);
      await app.toggleBookmark(anime);
      expect(app.isBookmarked('slug'), false);
    },
  );
  test(
    'local progress is retained and newer progress wins during cloud merge',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      final local = WatchEntry.fromJson({
        'anime_slug': 'a',
        'episode_slug': 'ep',
        'updated_at': 200,
        'position_ms': 500,
        'duration_ms': 1000,
      });
      await app.saveProgress(local);
      cloud.entries = [
        WatchEntry.fromJson({
          'anime_slug': 'a',
          'episode_slug': 'ep',
          'updated_at': 100,
        }),
      ];
      await app.sync();
      expect(app.resumeFor('a')?.positionMs, 500);
      expect(cloud.progressWrites, 2);
    },
  );
  test(
    'logout clears sensitive state without deleting another account preferences',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      await prefs.setString('bookmarks:user-a', '[]');
      await prefs.setString('bookmarks:user-b', '[{"slug":"other"}]');
      await app.signOut();
      expect(app.user, null);
      expect(app.history, isEmpty);
      expect(cloud.session, null);
      expect(prefs.getString('bookmarks:user-a'), null);
      expect(prefs.getString('bookmarks:user-b'), contains('other'));
    },
  );
  test(
    'rename validation matches original backend maximum of 24 characters',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      await expectLater(app.rename('x' * 25), throwsA(isA<AppFailure>()));
      await expectLater(app.rename('ab'), throwsA(isA<AppFailure>()));
    },
  );
  test('preferences persist without changing service configuration', () async {
    await app.setQuality('1080p');
    await app.setAutoplay(false);
    await app.setReducedMotion(true);
    expect(app.quality, '1080p');
    expect(app.autoplay, false);
    expect(app.reducedMotion, true);
    expect(AppConfig.googleClientId, isNotEmpty);
  });
  test('handle validation matches backend 3-20 alphanumeric rule', () async {
    app.user = UserProfile.fromJson({'id': 'user-a'});
    await expectLater(app.setHandle('ab'), throwsA(isA<AppFailure>()));
    await expectLater(app.setHandle('bad_handle!'), throwsA(isA<AppFailure>()));
  });
}
