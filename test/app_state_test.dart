import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryCloud extends CloudApi {
  bool failBookmarks = false, failMe = false, failDeleteHistory = false;
  int progressWrites = 0;
  List<Anime> saved = [];
  List<WatchEntry> entries = [];
  final List<String> deletedAnime = [];
  final List<String> deletedEpisodes = [];
  final List<Json> profileSaves = [];
  final List<String> frameCalls = [];
  final List<String> tagCalls = [];
  int clearHistoryCalls = 0;
  bool failXp = false;
  XpGain xpGain = XpGain.fromJson({
    'gained': 120,
    'total': 2100,
    'kyrstal': 25,
  });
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
  Future<void> deleteHistoryAnime(String sub, String animeSlug) async {
    if (failDeleteHistory) throw const AppFailure('Offline');
    deletedAnime.add(animeSlug);
    entries = entries.where((e) => e.animeSlug != animeSlug).toList();
  }

  @override
  Future<void> deleteHistoryEpisode(String sub, String episodeSlug) async {
    if (failDeleteHistory) throw const AppFailure('Offline');
    deletedEpisodes.add(episodeSlug);
    entries = entries.where((e) => e.episodeSlug != episodeSlug).toList();
  }

  @override
  Future<UserProfile> saveProfile(Json payload) async {
    profileSaves.add(payload);
    return UserProfile.fromJson({...payload, 'id': 'user-a'});
  }

  @override
  Future<void> setAvatarFrame(String style) async {
    frameCalls.add(style);
  }

  @override
  Future<void> setTagStyle(String style, {bool premium = false}) async {
    tagCalls.add('$style:${premium ? 'premium' : 'regular'}');
  }

  @override
  Future<XpGain> xpAdd(int seconds) async {
    if (failXp) throw const AppFailure('Offline');
    return xpGain;
  }

  @override
  Future<void> clearHistory(String sub) async {
    clearHistoryCalls++;
    entries = [];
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
  test('boot 401 keeps cached user and session (no auto-logout)', () async {
    FlutterSecureStorage.setMockInitialValues({
      'kyora-session': 'expired',
      'kyora-profile': jsonEncode({'id': 'user-a'}),
    });
    cloud.failMe = true;
    await app.initialize();
    expect(app.user?.id, 'user-a');
    expect(cloud.session, 'expired');
    expect(app.perluMasukUlang, false);
  });
  test(
    'bookmark lokal-dulu: gagal server tetap tampil dan antre sinkron',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      cloud.failBookmarks = true;
      await app.toggleBookmark(const Anime(slug: 'a', title: 'Anime'));
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 1);
      await app.sync();
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 1);
      cloud.failBookmarks = false;
      await app.sync();
      expect(app.isBookmarked('a'), true);
      expect(app.bookmarkPendingCount, 0);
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
  test('logout wipes preferences like a fresh install', () async {
    app.user = UserProfile.fromJson({'id': 'user-a'});
    await prefs.setString('bookmarks:user-a', '[]');
    await prefs.setString('bookmarks:user-b', '[{"slug":"other"}]');
    await app.signOut();
    expect(app.user, null);
    expect(app.history, isEmpty);
    expect(cloud.session, null);
    expect(prefs.getString('bookmarks:user-a'), null);
    expect(prefs.getString('bookmarks:user-b'), null);
    expect(app.masukLagi, true);
  });

  test(
    'deleting history hides the anime locally and retries cloud deletion on sync',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      cloud.entries = [
        WatchEntry.fromJson({
          'anime_slug': 'a',
          'anime_title': 'A',
          'episode_slug': 'a-1',
          'updated_at': 200,
        }),
        WatchEntry.fromJson({
          'anime_slug': 'b',
          'anime_title': 'B',
          'episode_slug': 'b-1',
          'updated_at': 100,
        }),
      ];
      await app.sync();
      expect(app.history.length, 2);
      cloud.failDeleteHistory = true;
      await app.deleteHistoryAnime('a');
      expect(app.history.map((e) => e.animeSlug), ['b']);
      expect(cloud.deletedAnime, isEmpty);
      // Server masih mengembalikan entri lama: harus tetap tersaring lokal.
      await app.sync();
      expect(app.history.map((e) => e.animeSlug), ['b']);
      // Saat server kembali online, sync mengirim ulang penghapusan.
      cloud.failDeleteHistory = false;
      await app.sync();
      expect(cloud.deletedAnime, ['a']);
      expect(cloud.entries.map((e) => e.animeSlug), ['b']);
    },
  );
  test(
    'clear history empties local entries and calls the cloud once',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      await app.saveProgress(
        WatchEntry.fromJson({
          'anime_slug': 'a',
          'episode_slug': 'a-1',
          'updated_at': 10,
        }),
      );
      await app.clearHistory();
      expect(app.history, isEmpty);
      expect(cloud.clearHistoryCalls, 1);
    },
  );
  test('removing a bookmark uses the same server-backed mutation', () async {
    app.user = UserProfile.fromJson({'id': 'user-a'});
    const anime = Anime(slug: 'slug', title: 'Anime');
    await app.toggleBookmark(anime);
    expect(app.isBookmarked('slug'), true);
    await app.removeBookmark(anime);
    expect(app.isBookmarked('slug'), false);
  });
  test('gesture preference defaults on and persists per device', () async {
    expect(app.gestures, true);
    await app.setGestures(false);
    expect(app.gestures, false);
    expect(prefs.getBool('gestures'), false);
  });
  test(
    'rename validation matches original backend maximum of 24 characters',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      await expectLater(app.rename('x' * 25), throwsA(isA<AppFailure>()));
      // Kotlin hanya menolak nama kosong di perangkat (tanpa minimum 3).
      await expectLater(app.rename('   '), throwsA(isA<AppFailure>()));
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

  test(
    'deleting one history episode hides it locally and retries cloud deletion',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      cloud.entries = [
        WatchEntry.fromJson({
          'anime_slug': 'a',
          'episode_slug': 'a-1',
          'updated_at': 200,
        }),
        WatchEntry.fromJson({
          'anime_slug': 'a',
          'episode_slug': 'a-2',
          'updated_at': 100,
        }),
      ];
      await app.sync();
      cloud.failDeleteHistory = true;
      final target = app.history.firstWhere((e) => e.episodeSlug == 'a-1');
      await app.deleteHistoryEpisode(target);
      expect(app.history.map((e) => e.episodeSlug), ['a-2']);
      await app.sync();
      expect(app.history.map((e) => e.episodeSlug), ['a-2']);
      cloud.failDeleteHistory = false;
      await app.sync();
      expect(cloud.deletedEpisodes, ['a-1']);
      expect(cloud.entries.map((e) => e.episodeSlug), ['a-2']);
    },
  );
  test(
    'profile avatar, background, frame and badge update account state',
    () async {
      app.user = UserProfile.fromJson({
        'id': 'user-a',
        'name': 'Nakama',
        // Background khusus Premium/admin/Developer (simpanBackground Kotlin).
        'premium_until': DateTime.now().millisecondsSinceEpoch + 86400000,
      });
      await app.updateAvatar('https://img.test/a.png');
      expect(app.user?.avatar, 'https://img.test/a.png');
      expect(cloud.profileSaves.last['avatar_set'], true);
      // Balasan saveProfile palsu tidak membawa premium_until; server asli
      // mengembalikan profil lengkap.
      app.user = UserProfile.fromJson({
        ...app.user!.data,
        'premium_until': DateTime.now().millisecondsSinceEpoch + 86400000,
      });
      await app.updateBackground(
        url: 'https://img.test/bg.gif',
        blur: true,
        type: 'gif',
        scale: 1.3,
        shiftX: 0.2,
        shiftY: -0.1,
      );
      expect(app.user?.background, 'https://img.test/bg.gif');
      expect(app.user?.backgroundBlur, true);
      expect(app.user?.backgroundType, 'gif');
      expect(app.user?.backgroundScale, 1.3);
      await app.setAvatarFrame('dev_gold');
      expect(app.user?.avatarFrame, 'dev_gold');
      expect(cloud.frameCalls, ['dev_gold']);
      await app.setTagStyle('neon', premium: true);
      expect(cloud.tagCalls, ['neon:premium']);
    },
  );
  test('english title, popup and notification preferences persist', () async {
    expect(app.englishTitlesPref, false);
    await app.setEnglishTitles(true);
    await app.setPopupXp(false);
    await app.setPopupLevel(false);
    await app.setNotificationsEnabled(false);
    expect(app.englishTitlesPref, true);
    expect(app.popupXp, false);
    expect(app.popupLevel, false);
    expect(app.notificationsEnabled, false);
    expect(prefs.getBool('judul_english'), true);
    expect(prefs.getBool('popup_xp'), false);
    expect(prefs.getBool('popup_level'), false);
    expect(prefs.getBool('notif_gabungan'), false);
  });
  test(
    'popup chat and hidden icon preferences follow premium access',
    () async {
      expect(app.premiumAccess, false);
      expect(app.chatPopupAktif, false);
      await app.setChatPopupAktif(true);
      expect(app.chatPopupAktif, false);
      expect(prefs.getBool('chat_popup'), false);
      app.user = UserProfile.fromJson({'id': 'user-a', 'premium_aktif': true});
      expect(app.premiumAccess, true);
      expect(app.chatPopupAktif, false);
      await app.setChatPopupAktif(true);
      expect(app.chatPopupAktif, true);
      expect(prefs.getBool('chat_popup'), true);
      expect(app.chatIkonDisembunyikan, false);
      await app.setChatIkonDisembunyikan(true);
      expect(app.chatIkonDisembunyikan, true);
      app.user = UserProfile.fromJson({'id': 'user-a'});
      expect(app.premiumAccess, false);
      expect(app.chatPopupAktif, false);
      await app.setChatPopupAktif(true);
      expect(app.chatPopupAktif, false);
    },
  );

  test(
    'watch session sends seconds and raises XP popup only when allowed',
    () async {
      app.user = UserProfile.fromJson({'id': 'user-a'});
      app.recordWatchSeconds(60);
      await app.finishWatchSession();
      expect(app.userXp, 2100);
      expect(app.xpPopup?.gained, 120);
      app.clearXpPopup();
      expect(app.xpPopup, null);
      // Kurang dari 60 detik tidak memunculkan popup.
      app.recordWatchSeconds(20);
      await app.finishWatchSession();
      expect(app.xpPopup, null);
      // Popup XP mati tetapi naik level + popup_level hidup: popup
      // gain yang menunggu tetap tampil sebagai perayaan naik level.
      await app.setPopupXp(false);
      cloud.xpGain = XpGain.fromJson({'gained': 100, 'total': 1200});
      app.recordWatchSeconds(60);
      await app.finishWatchSession();
      expect(app.xpPopup?.naikLevel, true);
      expect(app.xpPopup?.rayakanLevel, true);
    },
  );

  test('player server and playback speed preferences persist', () async {
    expect(app.serverUtama, 1);
    expect(app.playbackSpeed, 1);
    await app.setServerUtama(2);
    await app.setPlaybackSpeed(1.5);
    expect(app.audioPilihan, 'sub');
    await app.setAudioPilihan('dub');
    expect(app.audioPilihan, 'dub');
    expect(prefs.getString('audio_pilihan'), 'dub');
    expect(app.serverUtama, 2);
    expect(app.playbackSpeed, 1.5);
    expect(prefs.getInt('server_utama'), 2);
    expect(prefs.getDouble('playback_speed'), 1.5);
  });
}
