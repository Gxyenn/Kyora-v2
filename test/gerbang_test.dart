import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/gate_logic.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeCloud extends CloudApi {
  bool failMe401 = false;
  int profileSaves = 0;
  int updateChecks = 0;
  String? bioTersimpan;
  String? tokenUnregister;
  RemoteConfig config = RemoteConfig.fromJson({});
  AppUpdate updateHasil = AppUpdate.fromJson(null);

  @override
  Future<UserProfile> me() async {
    if (failMe401) throw const AppFailure('Sesi ditolak', status: 401);
    return UserProfile.fromJson({
      'id': 'user-a',
      'name': 'Nakama',
      'email': 'a@example.test',
      'handle': 'nakama',
    });
  }

  @override
  Future<String> saveBio(String bio) async {
    bioTersimpan = bio;
    return bio.trim();
  }

  @override
  Future<UserProfile> saveProfile(Json payload) async {
    profileSaves++;
    return UserProfile.fromJson({...payload, 'id': 'user-a'});
  }

  @override
  Future<List<Anime>> bookmarks(String sub) async => const [];

  @override
  Future<List<WatchEntry>> history(String sub) async => const [];

  @override
  Future<int?> fetchXp(String userId) async => null;

  @override
  Future<RemoteConfig> remoteConfig() async => config;

  @override
  Future<AppUpdate> refreshUpdate() async {
    updateChecks++;
    return updateHasil;
  }

  @override
  Future<BanInfo> banStatus() async => BanInfo.fromJson({'banned': false});

  @override
  Future<MuteInfo> muteStatus({String? userId}) async =>
      MuteInfo.fromJson({'muted': false});

  @override
  Future<void> presencePing() async {}

  @override
  Future<InboxState> inbox({int limit = 100}) async =>
      InboxState.fromJson({'items': const []});

  @override
  Future<void> unregisterDevice({String? token}) async {
    tokenUnregister = token;
  }

  @override
  Future<void> logout() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FakeCloud cloud;
  late AppState app;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cloud = FakeCloud();
    app = AppState(prefs, cloud: cloud);
  });
  tearDown(() => app.dispose());

  test('maintenance parse enabled/title/message/until dan blocksNow', () {
    final m = MaintenanceInfo.fromJson({
      'enabled': true,
      'title': 'Istirahat dulu',
      'message': 'Server dirawat',
      'until_ms': 2000,
    });
    expect(m.enabled, true);
    expect(m.title, 'Istirahat dulu');
    expect(m.message, 'Server dirawat');
    expect(m.untilMs, 2000);
    expect(m.blocksNow(1999), true);
    expect(m.blocksNow(2000), false);
    expect(m.remainingMs(1500), 500);

    final tanpaBatas = MaintenanceInfo.fromJson({'enabled': true});
    expect(tanpaBatas.title, 'Kyora sedang dirawat');
    expect(tanpaBatas.blocksNow(999999999), true);
    expect(MaintenanceInfo.fromJson({'enabled': false}).blocksNow(1), false);
    // Field legacy active tidak lagi menghidupkan maintenance.
    expect(MaintenanceInfo.fromJson({'active': true}).enabled, false);
  });

  test('urutan gerbang Ban > masuk-ulang > Maintenance > Update > Shell', () {
    GerbangAplikasi pilih({
      bool ban = false,
      bool masukUlang = false,
      bool maintenance = false,
      bool update = false,
    }) => pilihGerbangAplikasi(
      banned: ban,
      perluMasukUlang: masukUlang,
      maintenance: maintenance,
      adaUpdate: update,
    );

    expect(
      pilih(ban: true, masukUlang: true, maintenance: true, update: true),
      GerbangAplikasi.ban,
    );
    expect(
      pilih(masukUlang: true, maintenance: true, update: true),
      GerbangAplikasi.masukUlang,
    );
    expect(pilih(maintenance: true, update: true), GerbangAplikasi.maintenance);
    expect(pilih(update: true), GerbangAplikasi.update);
    expect(pilih(), GerbangAplikasi.shell);
  });

  test('broadcast parse delay/show_once/link dan fingerprint', () {
    final b = BroadcastInfo.fromJson({
      'enabled': true,
      'title': 'Info',
      'message': 'Halo',
      'link': 'https://example.test',
      'link_label': 'Buka',
      'delay_seconds': 99,
      'show_once': false,
    });
    expect(b.hasContent, true);
    expect(b.delaySeconds, 60);
    expect(b.showOnce, false);
    expect(b.link, 'https://example.test');
    expect(b.linkLabel, 'Buka');
    expect(b.fingerprint, 'Info|Halo|https://example.test');

    final sekali = BroadcastInfo.fromJson({
      'enabled': true,
      'id': 'b1',
      'message': 'Halo',
    });
    expect(sekali.delaySeconds, 2);
    expect(sekali.showOnce, true);
    expect(sekali.fingerprint, 'b1');
  });

  test('broadcast show_once dihormati AppState', () async {
    app.remoteConfig = RemoteConfig.fromJson({
      'broadcast': {
        'enabled': true,
        'id': 'b1',
        'message': 'Halo',
        'show_once': true,
      },
    });
    expect(app.broadcastToShow?.id, 'b1');
    await app.dismissBroadcast();
    expect(app.broadcastToShow, null);

    app.remoteConfig = RemoteConfig.fromJson({
      'broadcast': {
        'enabled': true,
        'id': 'b1',
        'message': 'Halo',
        'show_once': false,
      },
    });
    expect(app.broadcastToShow?.id, 'b1');
  });

  test('chat_filter disabled_base mematikan kata bawaan saja', () {
    final rc = RemoteConfig.fromJson({
      'chat_filter': {
        'enabled': true,
        'extra_words': ['Tambahan', 'tambahan'],
        'base_words': ['Bawaan', 'tetap'],
        'base_words_short': ['xyz'],
        'disabled_base': [' bawaan ', 'XYZ'],
      },
    });
    expect(rc.chatFilterEnabled, true);
    expect(rc.chatFilterWords, ['Tambahan', 'tetap']);

    final legacy = RemoteConfig.fromJson({
      'chat_filter': {
        'words': ['lama'],
        'base_words': ['bawaan'],
        'disabled_base': ['bawaan'],
      },
    });
    expect(legacy.chatFilterWords, ['lama']);

    // disabled_base tidak bisa mematikan extra_words (semantik server).
    final extraTetap = RemoteConfig.fromJson({
      'chat_filter': {
        'extra_words': ['bawaan'],
        'base_words': ['bawaan', 'lain'],
        'disabled_base': ['bawaan'],
      },
    });
    expect(extraTetap.chatFilterWords, ['bawaan', 'lain']);
  });

  test('bio disimpan lewat PUT /profile/bio', () async {
    http.Request? terlihat;
    final api = CloudApi(
      baseUrl: 'https://kyora-backend.test/functions/v1/kyora',
      appToken: 'test',
      client: MockClient((r) async {
        terlihat = r;
        return http.Response('{"data":{"bio":"halo"}}', 200);
      }),
    );
    expect(await api.saveBio(' halo '), 'halo');
    expect(terlihat?.method, 'PUT');
    expect(terlihat?.url.path, '/functions/v1/kyora/profile/bio');
    expect(jsonDecode(terlihat!.body), {'bio': ' halo '});
    api.dispose();
  });

  test('updateBio AppState tidak memakai saveProfile', () async {
    app.user = UserProfile.fromJson({'id': 'user-a', 'bio': 'lama'});
    await app.updateBio('  bio baru  ');
    expect(cloud.bioTersimpan, 'bio baru');
    expect(cloud.profileSaves, 0);
    expect(app.user?.data['bio'], 'bio baru');
  });

  test('update lebih baru memblokir walau tidak mandatory', () async {
    cloud.config = RemoteConfig.fromJson({
      'update': {
        'version': '9.9.9',
        'version_code': AppConfig.appVersionCode + 1,
        'url': 'https://example.test/app.apk',
        'mandatory': false,
      },
    });
    await app.loadRemoteConfig();
    expect(app.availableUpdate, isNotNull);
    expect(app.availableUpdate?.mandatory, false);

    cloud.config = RemoteConfig.fromJson({
      'update': {
        'version': '0.0.1',
        'version_code': 1,
        'url': 'https://example.test/app.apk',
      },
    });
    await app.loadRemoteConfig();
    expect(app.availableUpdate, null);
  });

  test('cek update latar throttle 60 detik', () async {
    cloud.updateHasil = AppUpdate.fromJson({
      'version_code': AppConfig.appVersionCode + 1,
      'url': 'https://example.test/app.apk',
    });
    await app.refreshUpdateCepat();
    await app.refreshUpdateCepat();
    expect(cloud.updateChecks, 1);
    expect(app.availableUpdate, isNotNull);
    await app.refreshUpdateCepat(paksa: true);
    expect(cloud.updateChecks, 2);
  });

  test('token ada profil hilang dipulihkan via /me', () async {
    FlutterSecureStorage.setMockInitialValues({'kyora-session': 'sesi-1'});
    await app.initialize();
    expect(app.user?.id, 'user-a');
    expect(app.perluMasukUlang, false);
    expect(cloud.session, 'sesi-1');
  });

  test('boot 401 dengan profil tersimpan tidak auto-logout', () async {
    FlutterSecureStorage.setMockInitialValues({
      'kyora-session': 'sesi-1',
      'kyora-profile': jsonEncode({'id': 'user-a', 'name': 'Cached'}),
    });
    cloud.failMe401 = true;
    await app.initialize();
    expect(app.user?.id, 'user-a');
    expect(cloud.session, 'sesi-1');
    expect(app.perluMasukUlang, false);
  });

  test('logout wipe seperti baru dipasang, unduhan dipertahankan', () async {
    app.user = UserProfile.fromJson({'id': 'user-a'});
    cloud.session = 'sesi-1';
    await prefs.setBool('terms-v1', true);
    await prefs.setString('content_mode', 'manga');
    await prefs.setString('kyora_aksen', 'sakura');
    await prefs.setString('search_history', 'naruto');
    await prefs.setString('broadcast_seen', 'b1');
    await prefs.setString('bookmarks:user-b', '[{"slug":"other"}]');
    await prefs.setString('catalog:ongoing', 'cache');
    await prefs.setString('push_token', 'token-push');
    await prefs.setString('downloads:v1', '[{"episodeSlug":"a-1"}]');

    await app.signOut();

    expect(cloud.tokenUnregister, 'token-push');
    expect(app.user, null);
    expect(cloud.session, null);
    expect(app.masukLagi, true);
    expect(app.termsAccepted, false);
    expect(app.contentMode, 'anime');
    expect(app.catalog.mode, 'anime');
    expect(prefs.getString('kyora_aksen'), null);
    expect(prefs.getString('search_history'), null);
    expect(prefs.getString('broadcast_seen'), null);
    expect(prefs.getString('bookmarks:user-b'), null);
    expect(prefs.getString('catalog:ongoing'), null);
    expect(prefs.getString('push_token'), null);
    expect(prefs.getString('downloads:v1'), '[{"episodeSlug":"a-1"}]');
  });

  test('ganti mode menaikkan revisi hanya bila berubah', () async {
    expect(app.revisiMode, 0);
    await app.setContentMode('anime');
    expect(app.revisiMode, 0);
    await app.setContentMode('manga');
    expect(app.revisiMode, 1);
    expect(app.catalog.mode, 'manga');
  });
}
