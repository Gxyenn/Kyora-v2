import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import '../core/title_pref.dart';
import '../data/catalog_api.dart';
import '../data/cloud_api.dart';
import '../data/models.dart';
import '../data/clan.dart';
import '../data/extra_models.dart';
import '../data/notifikasi_lokal.dart';
import '../data/push_payload.dart';
import '../data/push_service.dart';

class AppState extends ChangeNotifier {
  AppState(
    this.preferences, {
    CatalogApi? catalog,
    CloudApi? cloud,
    FlutterSecureStorage? storage,
    GoogleSignIn? google,
  }) : catalog = catalog ?? CatalogApi(preferences),
       cloud = cloud ?? CloudApi(),
       storage =
           storage ??
           const FlutterSecureStorage(
             aOptions: AndroidOptions(encryptedSharedPreferences: true),
           ),
       google =
           google ??
           GoogleSignIn(
             serverClientId: AppConfig.googleClientId,
             scopes: const ['email', 'profile'],
           ) {
    this.cloud.refreshSession = _refreshSession;
    this.catalog.mode = preferences.getString('content_mode') ?? 'anime';
    PushService.instance.saatTokenBerubah = (t) =>
        unawaited(_daftarTokenAman(t));
    PushService.instance.saatGift = () => unawaited(_segarkanProfil());
    PushService.instance.revisi.addListener(_revisiNotifikasi);
  }
  final SharedPreferences preferences;
  final CatalogApi catalog;
  final CloudApi cloud;
  final FlutterSecureStorage storage;
  final GoogleSignIn google;
  UserProfile? user;
  int? userXp;
  XpGain? xpPopup;
  int _watchSeconds = 0;
  int _secondsSinceXpPopup = 0;
  bool booting = true, busy = false, masukLagi = false;
  RemoteConfig? remoteConfig;
  BanInfo? banInfo;
  MuteInfo? muteInfo;
  AppUpdate? availableUpdate;
  String statusMuat = '';
  String? authError, syncError;
  List<Anime> bookmarks = [];
  List<WatchEntry> history = [];
  bool get termsAccepted => preferences.getBool('terms-v1') ?? false;
  bool get autoplay => preferences.getBool('autoplay') ?? true;
  String get quality => preferences.getString('quality') ?? '720p';
  bool get reducedMotion => preferences.getBool('reduced-motion') ?? false;
  bool get gestures => preferences.getBool('gestures') ?? true;
  bool get englishTitlesPref => preferences.getBool('judul_english') ?? false;
  int get serverUtama => (preferences.getInt('server_utama') ?? 1).clamp(1, 3);
  double get playbackSpeed =>
      (preferences.getDouble('playback_speed') ?? 1).clamp(0.5, 2);
  bool get popupXp => preferences.getBool('popup_xp') ?? true;
  bool get popupLevel => preferences.getBool('popup_level') ?? true;

  /// Satu sakelar gabungan (kunci `notif_gabungan`, sama dengan Kotlin).
  /// Nilai lama `notif`/`notif_reply` dipakai sebagai migrasi sekali.
  bool get notifPref =>
      preferences.getBool('notif_gabungan') ??
      ((preferences.getBool('notif') ?? true) &&
          (preferences.getBool('notif_reply') ?? true));

  /// Sakelar hanya dianggap menyala bila izin sistem juga diberikan.
  bool get notificationsEnabled =>
      notifPref && PushService.instance.izinDiberikan;
  bool get replyPushEnabled => notificationsEnabled;
  NotifikasiLokal get kotakNotifikasi => NotifikasiLokal(preferences);
  int notifUnread = 0;
  int clanNotifUnread = 0;
  bool appDiDepan = true;

  /// Sesi ada tetapi profil tidak bisa dipulihkan sama sekali; layar
  /// masuk-ulang tampil di gerbang (setelah ban). Tidak pernah diisi
  /// hanya karena kegagalan jaringan sesaat.
  bool perluMasukUlang = false;

  /// Naik tiap ganti mode konten; gerbang menutup player + ulang splash.
  int revisiMode = 0;
  Timer? _timerPresence;
  Timer? _timerBerkala;
  Timer? _timerRetrySesi;
  int _sesiTerakhirDiperiksa = 0;
  int _generation = 0;
  Future<void>? _bootFuture;

  /// Maintenance berlaku untuk semua kecuali owner (cermin Kotlin),
  /// supaya owner selalu bisa masuk untuk mematikannya.
  bool get maintenance =>
      (remoteConfig?.maintenance.blocksNow() ?? false) &&
      !AppConfig.isOwner(user?.email ?? '');
  String get contentMode => preferences.getString('content_mode') ?? 'anime';
  bool get premiumAccess {
    final u = user;
    if (u == null) return false;
    return u.isPremium ||
        u.isAdmin ||
        u.isDeveloper ||
        AppConfig.isOwner(u.email);
  }

  /// Popup chat mengambang khusus Premium/admin/Developer — nonaktif bawaan.
  bool get chatPopupAktif =>
      premiumAccess && (preferences.getBool('chat_popup') ?? false);
  bool get chatIkonDisembunyikan =>
      preferences.getBool('chat_ikon_disembunyi') ?? false;

  Future<void> setChatPopupAktif(bool value) async {
    final boleh = value && premiumAccess;
    await preferences.setBool('chat_popup', boleh);
    notifyListeners();
  }

  Future<void> setChatIkonDisembunyikan(bool value) async {
    await preferences.setBool('chat_ikon_disembunyi', value);
    notifyListeners();
  }

  List<Anime> get bookmarksMode => bookmarks
      .where((a) => CatalogApi.modeSlug(a.slug) == contentMode)
      .toList();
  List<WatchEntry> get historyMode => history
      .where((h) => CatalogApi.modeSlug(h.animeSlug) == contentMode)
      .toList();
  List<String> get savedGifs =>
      preferences.getStringList('chat_gif_saved') ?? const [];
  String get appModeLabel => switch (contentMode) {
    'donghua' => 'Donghua',
    'manga' => 'Manga',
    'manhwa' => 'Manhwa',
    'manhua' => 'Manhua',
    _ => 'Anime',
  };

  BroadcastInfo? get broadcastToShow {
    final b = remoteConfig?.broadcast;
    if (b == null || !b.hasContent) return null;
    if (!b.showOnce) return b;
    final seen = preferences.getString('broadcast_seen') ?? '';
    return seen == b.fingerprint ? null : b;
  }

  Future<void> dismissBroadcast() async {
    final b = remoteConfig?.broadcast;
    if (b == null) return;
    await preferences.setString('broadcast_seen', b.fingerprint);
    notifyListeners();
  }

  Future<void> setContentMode(String mode) async {
    if (mode == contentMode) return;
    await preferences.setString('content_mode', mode);
    catalog.mode = mode;
    // Gerbang mendengarkan revisi ini: tutup player lalu ulang splash,
    // sama seperti ganti mode di Kotlin.
    revisiMode++;
    notifyListeners();
  }

  Future<void> saveGif(String url) async {
    final list = [...savedGifs];
    if (list.contains(url)) return;
    list.insert(0, url);
    await preferences.setStringList('chat_gif_saved', list.take(60).toList());
    notifyListeners();
  }

  Future<void> removeGif(String url) async {
    final list = [...savedGifs]..remove(url);
    await preferences.setStringList('chat_gif_saved', list);
    notifyListeners();
  }

  Future<void> loadRemoteConfig() async {
    try {
      final config = await cloud.remoteConfig();
      remoteConfig = config;
      final update = config.update;
      availableUpdate = update.newerThan(AppConfig.appVersionCode)
          ? update
          : null;
      notifyListeners();
    } catch (_) {
      // Konfigurasi jauh opsional; kegagalan tidak menghentikan aplikasi.
    }
  }

  /// Cek rilis terbaru di latar; hasil diingat 60 detik (cermin
  /// `refreshUpdateInfoCepat` Kotlin) supaya buka-tutup app tidak
  /// membanjiri server. Semua rilis lebih baru memblokir, bukan hanya
  /// yang ditandai mandatory.
  Future<void> refreshUpdateCepat({bool paksa = false}) async {
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    final terakhir = preferences.getInt('update_checked_at') ?? 0;
    if (!paksa && sekarang - terakhir < 60000) return;
    await preferences.setInt('update_checked_at', sekarang);
    try {
      final update = await cloud.refreshUpdate();
      availableUpdate = update.newerThan(AppConfig.appVersionCode)
          ? update
          : null;
      notifyListeners();
    } catch (_) {
      // Gagal cek update tidak menghentikan aplikasi.
    }
  }

  Future<void> refreshBanStatus() async {
    if (user == null) {
      banInfo = null;
      return;
    }
    try {
      banInfo = await cloud.banStatus();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadMuteStatus() async {
    if (user == null) {
      muteInfo = null;
      return;
    }
    try {
      muteInfo = await cloud.muteStatus();
      notifyListeners();
    } catch (_) {}
  }

  String _key(String name, [String? id]) =>
      '$name:${id ?? user?.id ?? 'guest'}';

  Future<void> initialize({void Function(String)? onStatus}) =>
      _bootFuture ??= _doInitialize(onStatus);

  Future<void> _doInitialize(void Function(String)? onStatus) async {
    try {
      cloud.session = await storage.read(key: 'kyora-session');
      final raw = await storage.read(key: 'kyora-profile');
      UserProfile? tersimpan;
      if (raw != null) {
        try {
          tersimpan = UserProfile.fromJson(objectOf(jsonDecode(raw)));
          if (tersimpan.id.isEmpty) tersimpan = null;
        } catch (_) {
          tersimpan = null;
        }
      }
      if (tersimpan != null) {
        user = tersimpan;
        _readCollections();
      }
      if (cloud.session != null || tersimpan != null) {
        onStatus?.call('Memulihkan sesi');
        try {
          user = await cloud.me();
          perluMasukUlang = false;
          _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
          await _storeProfile();
          _readCollections();
          onStatus?.call('Menyelaraskan koleksi');
          await sync();
        } on AppFailure catch (e) {
          if (e.status == 401 || e.status == 403) {
            // Refresh dulu, jangan clear sesi/auto-logout: sesi Kyora
            // permanen dan penolakan sesaat tidak mengeluarkan pengguna.
            final pulih = await _refreshSession();
            var berhasil = false;
            if (pulih) {
              try {
                user = await cloud.me();
                berhasil = true;
                await _storeProfile();
                _readCollections();
                await sync();
              } catch (_) {}
            }
            if (berhasil) {
              perluMasukUlang = false;
              _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
            } else if (tersimpan == null) {
              // Token ada tapi profil hilang dan tidak bisa dipulihkan.
              perluMasukUlang = cloud.session != null;
              authError = e.message;
            } else {
              // Profil tersimpan tetap dipakai; dicoba lagi berkala.
              syncError = e.message;
            }
          } else if (tersimpan == null && cloud.session != null) {
            perluMasukUlang = true;
            authError = e.message;
          } else {
            syncError = e.message;
          }
        } catch (e) {
          if (user == null && cloud.session != null) {
            perluMasukUlang = true;
            authError = friendlyError(e);
          } else {
            syncError = friendlyError(e);
          }
        }
      }
    } catch (_) {
      // Kegagalan baca lokal tidak menghapus sesi yang mungkin masih sah.
      if (user == null) {
        authError = 'Sesi lokal belum bisa dipulihkan. Silakan masuk kembali.';
      }
    } finally {
      englishTitles.value = englishTitlesPref;
      await loadRemoteConfig();
      if (user != null) {
        await refreshBanStatus();
        await loadMuteStatus();
      }
      booting = false;
      ChatAktif.userIdSaya = user?.id;
      _aturPresence();
      _aturBerkala();
      unawaited(refreshUpdateCepat());
      unawaited(sinkronNotifikasi());
      unawaited(imporLegacySekali());
      await segarkanBadgeNotifikasi();
      notifyListeners();
    }
  }

  Future<void> acceptTerms(bool value) async {
    await preferences.setBool('terms-v1', value);
    if (value) masukLagi = false;
    notifyListeners();
  }

  void clearMasukLagi() {
    if (!masukLagi) return;
    masukLagi = false;
    notifyListeners();
  }

  Future<void> signIn({bool forcePicker = false}) async {
    if (busy || !termsAccepted) return;
    busy = true;
    authError = null;
    statusMuat = 'Menghubungkan server';
    notifyListeners();
    try {
      if (forcePicker) {
        try {
          await google.signOut();
        } catch (_) {}
      }
      final account = await google.signIn();
      if (account == null) return;
      final token = (await account.authentication).idToken;
      if (token == null) {
        throw const AppFailure(
          'Google belum memberikan izin. Coba pilih akun kembali.',
        );
      }
      // ID token disimpan lebih dulu supaya permintaan beridentitas tetap
      // terbukti walau pembuatan sesi permanen gagal sementara.
      cloud.idToken = token;
      // Sesi akun sebelumnya tidak boleh ikut terpakai bila pembuatan
      // sesi baru gagal; retry latar yang akan membentuk sesi baru.
      cloud.session = null;
      final sesi = await _buatSesiAwal(token);
      statusMuat = 'Memuat profil';
      notifyListeners();
      final payload = <String, dynamic>{
        'id': account.id,
        'email': account.email,
        'name': account.displayName ?? account.email.split('@').first,
        'avatar_url': account.photoUrl ?? '',
      };
      // Match the source login sync: never overwrite background or server roles.
      // Profil server gagal diambil pun pengguna tetap masuk dengan profil
      // Google (cermin Kotlin), diselaraskan lagi di latar.
      try {
        user = await cloud.saveProfile(payload);
        if (user!.id.isEmpty) user = await cloud.me();
      } catch (e) {
        user = UserProfile.fromJson(payload);
        syncError = friendlyError(e);
      }
      if (cloud.session != null) {
        await storage.write(key: 'kyora-session', value: cloud.session);
      } else {
        await storage.delete(key: 'kyora-session');
      }
      await _storeProfile();
      _generation++;
      final generation = _generation;
      perluMasukUlang = false;
      if (sesi == null) _jadwalkanRetrySesi(token, generation);
      _readCollections();
      statusMuat = 'Menyelaraskan koleksi';
      notifyListeners();
      await sync();
      await loadRemoteConfig();
      await refreshBanStatus();
      await loadMuteStatus();
      masukLagi = false;
      ChatAktif.userIdSaya = user?.id;
      _aturPresence();
      _aturBerkala();
      unawaited(refreshUpdateCepat());
      unawaited(sinkronNotifikasi());
      unawaited(imporLegacySekali());
    } catch (e) {
      // Gagal memilih akun/token tidak menghapus sesi lama yang masih sah.
      authError = friendlyError(e);
    } finally {
      statusMuat = '';
      busy = false;
      notifyListeners();
    }
  }

  /// Tukar ID token jadi sesi permanen, coba ulang singkat (cermin
  /// `buatSesiDenganPemulihan` Kotlin: 5x, jeda 700ms bertahap).
  Future<String?> _buatSesiAwal(String token) async {
    for (var percobaan = 0; percobaan < 5; percobaan++) {
      try {
        return await cloud.createSession(token);
      } catch (_) {
        if (percobaan < 4) {
          await Future<void>.delayed(
            Duration(milliseconds: 700 * (percobaan + 1)),
          );
        }
      }
    }
    return null;
  }

  /// Pembuatan sesi gagal saat login: ulangi di latar 8 kali — langsung,
  /// lalu jeda 3 detik berlipat maks 240 detik (cermin Kotlin). Pengguna
  /// tetap masuk selama itu.
  void _jadwalkanRetrySesi(String token, int generation) {
    _timerRetrySesi?.cancel();
    var jeda = Duration.zero;
    var sisa = 8;
    void jadwal() {
      _timerRetrySesi = Timer(jeda, () async {
        if (generation != _generation || user == null) return;
        if (cloud.session != null) return;
        try {
          final sesi = await cloud.createSession(cloud.idToken ?? token);
          if (generation != _generation) {
            // Akun sudah berganti/keluar selama percobaan: jangan
            // tinggalkan sesi akun lama di memori.
            if (cloud.session == sesi) {
              cloud.session = null;
              cloud.idToken = null;
            }
            return;
          }
          await storage.write(key: 'kyora-session', value: sesi);
          perluMasukUlang = false;
          _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
          notifyListeners();
          return;
        } catch (_) {}
        if (--sisa <= 0) return;
        jeda = jeda == Duration.zero
            ? const Duration(seconds: 3)
            : Duration(
                milliseconds: (jeda.inMilliseconds * 2).clamp(0, 240000),
              );
        jadwal();
      });
    }

    jadwal();
  }

  Future<bool> _refreshSession() async {
    final generation = _generation;
    try {
      final account = await google.signInSilently(reAuthenticate: true);
      final token = (await account?.authentication)?.idToken;
      if (token == null || generation != _generation) return false;
      final refreshed = await cloud.createSession(token);
      if (generation != _generation) {
        if (cloud.session == refreshed) {
          cloud.session = null;
          cloud.idToken = null;
        }
        return false;
      }
      await storage.write(key: 'kyora-session', value: refreshed);
      perluMasukUlang = false;
      return generation == _generation;
    } catch (_) {
      return false;
    }
  }

  /// Pulihkan profil dari token sesi yang masih tersimpan (token ada,
  /// profil hilang). Berhasil: pengguna kembali masuk tanpa login ulang.
  /// Gagal: tetap di layar masuk-ulang, sesi tidak dihapus.
  Future<bool> cobaPulihkanSesi() async {
    if (user != null) {
      perluMasukUlang = false;
      return true;
    }
    cloud.session ??= await storage.read(key: 'kyora-session');
    if (cloud.session == null) return false;
    UserProfile? pulih;
    try {
      pulih = await cloud.me();
    } on AppFailure catch (e) {
      if (e.status == 401 || e.status == 403) {
        if (await _refreshSession()) {
          try {
            pulih = await cloud.me();
          } catch (_) {}
        }
      }
    } catch (_) {}
    if (pulih == null || pulih.id.isEmpty) return false;
    user = pulih;
    perluMasukUlang = false;
    authError = null;
    _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
    await _storeProfile();
    _readCollections();
    await sync();
    await refreshBanStatus();
    await loadMuteStatus();
    ChatAktif.userIdSaya = user?.id;
    _aturPresence();
    _aturBerkala();
    unawaited(sinkronNotifikasi());
    notifyListeners();
    return true;
  }

  /// Pastikan sesi masih bisa dipakai; konservatif seperti Kotlin:
  /// kegagalan jaringan/sementara tidak pernah mengeluarkan pengguna.
  Future<bool> pastikanSesi({bool paksa = false}) async {
    if (user == null) return cobaPulihkanSesi();
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    if (!paksa && sekarang - _sesiTerakhirDiperiksa < 10 * 60 * 1000) {
      return true;
    }
    if (cloud.session == null) {
      await _refreshSession();
    }
    try {
      banInfo = await cloud.banStatus();
      perluMasukUlang = false;
      _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
      notifyListeners();
      return true;
    } on AppFailure catch (e) {
      if (e.status == 401 || e.status == 403) {
        if (await _refreshSession()) {
          _sesiTerakhirDiperiksa = DateTime.now().millisecondsSinceEpoch;
        }
      }
      // Token lama tetap dipakai; pemeriksaan berikutnya mencoba lagi.
      return user != null;
    } catch (_) {
      return user != null;
    }
  }

  /// Refresh berkala selama app terbuka: config+ban+mute tiap 60 detik,
  /// sesi tiap 10 menit (di dalam [pastikanSesi] sendiri).
  void _aturBerkala() {
    _timerBerkala?.cancel();
    _timerBerkala = null;
    if (user == null) return;
    _timerBerkala = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!appDiDepan || user == null) return;
      unawaited(loadRemoteConfig());
      unawaited(refreshBanStatus());
      unawaited(loadMuteStatus());
      unawaited(pastikanSesi());
      unawaited(refreshUpdateCepat());
    });
  }

  Future<void> _storeProfile() => storage.write(
    key: 'kyora-profile',
    value: user == null ? null : jsonEncode(user!.data),
  );

  void _readCollections() {
    List<Json> read(String name) {
      try {
        return objectsOf(jsonDecode(preferences.getString(_key(name)) ?? '[]'));
      } catch (_) {
        return [];
      }
    }

    bookmarks = read('bookmarks').map(Anime.fromJson).toList();
    history = read('history').map(WatchEntry.fromJson).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _historyDeleted
      ..clear()
      ..addAll(
        (preferences.getStringList(_key('history-deleted')) ?? const []).where(
          (slug) => slug.isNotEmpty,
        ),
      );
    _historyDeletedEpisodes
      ..clear()
      ..addAll(
        (preferences.getStringList(_key('history-deleted-ep')) ?? const [])
            .where((slug) => slug.isNotEmpty),
      );
    history = history
        .where(
          (e) =>
              !_historyDeleted.contains(e.animeSlug) &&
              !_historyDeletedEpisodes.contains(e.episodeSlug),
        )
        .toList();
  }

  final Set<String> _historyDeleted = {};
  final Set<String> _historyDeletedEpisodes = {};

  Future<void> _persistHistoryDeleted() async {
    final id = user?.id;
    if (id == null) return;
    await preferences.setStringList(
      _key('history-deleted', id),
      _historyDeleted.toList(),
    );
    await preferences.setStringList(
      _key('history-deleted-ep', id),
      _historyDeletedEpisodes.toList(),
    );
  }

  Future<void> _persistCollections() async {
    final id = user?.id;
    if (id == null) return;
    final savedBookmarks = jsonEncode(
      bookmarks.map((a) => a.toJson()).toList(),
    );
    final savedHistory = jsonEncode(history.map((a) => a.toJson()).toList());
    await preferences.setString(_key('bookmarks', id), savedBookmarks);
    await preferences.setString(_key('history', id), savedHistory);
  }

  Future<void> sync() async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    try {
      // Kirim dulu penghapusan riwayat yang tertunda supaya server tidak
      // mengembalikan entri yang sudah dihapus pengguna.
      for (final slug in _historyDeleted.toList()) {
        try {
          await cloud.deleteHistoryAnime(current.id, slug);
          if (generation != _generation) return;
          _historyDeleted.remove(slug);
        } catch (_) {
          // Tetap disaring lokal; dicoba lagi pada sinkronisasi berikutnya.
        }
      }
      for (final slug in _historyDeletedEpisodes.toList()) {
        try {
          await cloud.deleteHistoryEpisode(current.id, slug);
          if (generation != _generation) return;
          _historyDeletedEpisodes.remove(slug);
        } catch (_) {
          // Tetap disaring lokal; dicoba lagi pada sinkronisasi berikutnya.
        }
      }
      await _persistHistoryDeleted();
      final remoteBookmarks = await cloud.bookmarks(current.id);
      final remoteHistory = await cloud.history(current.id);
      if (generation != _generation) return;
      bookmarks = remoteBookmarks;
      final merged = {
        for (final h in remoteHistory)
          if (!_historyDeleted.contains(h.animeSlug) &&
              !_historyDeletedEpisodes.contains(h.episodeSlug))
            h.episodeSlug: h,
      };
      for (final local in history) {
        if (_historyDeleted.contains(local.animeSlug) ||
            _historyDeletedEpisodes.contains(local.episodeSlug)) {
          continue;
        }
        if (local.updatedAt > (merged[local.episodeSlug]?.updatedAt ?? 0)) {
          merged[local.episodeSlug] = local;
          await cloud.progress(current.id, local);
        }
      }
      if (generation != _generation) return;
      history = merged.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      await _persistCollections();
      syncError = null;
    } catch (e) {
      if (generation == _generation) syncError = friendlyError(e);
    }
    try {
      final xp = await cloud.fetchXp(current.id);
      if (generation == _generation && xp != null) userXp = xp;
    } catch (_) {}
    notifyListeners();
  }

  bool isBookmarked(String slug) => bookmarks.any((a) => a.slug == slug);
  final Set<String> _bookmarkBusy = {};
  Future<void> toggleBookmark(Anime anime) async {
    final current = user;
    if (current == null || _bookmarkBusy.contains(anime.slug)) return;
    final generation = _generation;
    _bookmarkBusy.add(anime.slug);
    final add = !isBookmarked(anime.slug);
    try {
      // Commit server first; a failed mutation must not look synchronized.
      await cloud.bookmark(current.id, anime, add);
      if (generation != _generation) return;
      bookmarks = [
        if (add) anime,
        ...bookmarks.where((a) => a.slug != anime.slug),
      ];
      await _persistCollections();
      notifyListeners();
    } finally {
      _bookmarkBusy.remove(anime.slug);
    }
  }

  WatchEntry? resumeFor(String animeSlug) {
    for (final entry in history) {
      if (entry.animeSlug == animeSlug) return entry;
    }
    return null;
  }

  WatchEntry? entryFor(String episodeSlug) {
    for (final entry in history) {
      if (entry.episodeSlug == episodeSlug) return entry;
    }
    return null;
  }

  Future<void> _progressQueue = Future<void>.value();
  Future<void> saveProgress(WatchEntry entry) async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    if (_historyDeleted.remove(entry.animeSlug) ||
        _historyDeletedEpisodes.remove(entry.episodeSlug)) {
      await _persistHistoryDeleted();
    }
    history = [
      entry,
      ...history.where((h) => h.episodeSlug != entry.episodeSlug),
    ].take(200).toList();
    await _persistCollections();
    notifyListeners();
    // Serialize writes so an older slow request cannot overwrite newer progress.
    _progressQueue = _progressQueue.then((_) async {
      if (generation != _generation) return;
      try {
        await cloud.progress(current.id, entry);
      } catch (e) {
        if (generation == _generation) {
          syncError = friendlyError(e);
          notifyListeners();
        }
      }
    });
    await _progressQueue;
  }

  /// Detik tontonan nyata dari pemutar; dikirim ke server saat sesi selesai.
  void recordWatchSeconds(int seconds) {
    if (seconds <= 0 || user == null) return;
    _watchSeconds += seconds;
    _secondsSinceXpPopup += seconds;
  }

  /// Kirim detik tontonan yang terkumpul lalu siapkan popup XP bila syaratnya terpenuhi.
  Future<void> finishWatchSession() async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    final seconds = _watchSeconds;
    if (seconds <= 0) return;
    _watchSeconds = 0;
    try {
      final hasil = await cloud.xpAdd(seconds);
      if (generation != _generation) return;
      if (hasil.total > 0) userXp = hasil.total;
      final bolehPopup = hasil.gained > 0
          ? (hasil.naikLevel ? popupLevel || popupXp : popupXp)
          : false;
      if (bolehPopup && _secondsSinceXpPopup >= 60) {
        _secondsSinceXpPopup = 0;
        xpPopup = hasil;
      }
      notifyListeners();
    } catch (_) {
      // Gagal jaringan: simpan detiknya supaya dicoba lagi pada sesi berikutnya.
      _watchSeconds += seconds;
    }
  }

  void clearXpPopup() {
    if (xpPopup == null) return;
    xpPopup = null;
    notifyListeners();
  }

  Future<void> removeBookmark(Anime anime) async {
    if (!isBookmarked(anime.slug)) return;
    await toggleBookmark(anime);
  }

  /// Hapus semua riwayat tontonan satu judul (lokal + server).
  /// Bila server sedang offline, penghapusan tetap disaring lokal dan dikirim ulang saat sync.
  Future<void> deleteHistoryAnime(String animeSlug) async {
    final current = user;
    final generation = _generation;
    if (current == null || animeSlug.isEmpty) return;
    history = history.where((h) => h.animeSlug != animeSlug).toList();
    _historyDeleted.add(animeSlug);
    await _persistCollections();
    await _persistHistoryDeleted();
    notifyListeners();
    try {
      await cloud.deleteHistoryAnime(current.id, animeSlug);
      if (generation != _generation) return;
      _historyDeleted.remove(animeSlug);
      await _persistHistoryDeleted();
    } catch (e) {
      if (generation == _generation) {
        syncError = friendlyError(e);
        notifyListeners();
      }
    }
  }

  /// Hapus satu episode dari riwayat (lokal + server).
  Future<void> deleteHistoryEpisode(WatchEntry entry) async {
    final current = user;
    final generation = _generation;
    if (current == null || entry.episodeSlug.isEmpty) return;
    history = history.where((h) => h.episodeSlug != entry.episodeSlug).toList();
    _historyDeletedEpisodes.add(entry.episodeSlug);
    await _persistCollections();
    await _persistHistoryDeleted();
    notifyListeners();
    try {
      await cloud.deleteHistoryEpisode(current.id, entry.episodeSlug);
      if (generation != _generation) return;
      _historyDeletedEpisodes.remove(entry.episodeSlug);
      await _persistHistoryDeleted();
    } catch (e) {
      if (generation == _generation) {
        syncError = friendlyError(e);
        notifyListeners();
      }
    }
  }

  /// Hapus seluruh riwayat tontonan akun.
  Future<void> clearHistory() async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    final slugs = history.map((h) => h.animeSlug).where((s) => s.isNotEmpty);
    final episodes = history
        .map((h) => h.episodeSlug)
        .where((s) => s.isNotEmpty);
    history = [];
    _historyDeleted.addAll(slugs);
    _historyDeletedEpisodes.addAll(episodes);
    await _persistCollections();
    await _persistHistoryDeleted();
    notifyListeners();
    try {
      await cloud.clearHistory(current.id);
      if (generation != _generation) return;
      _historyDeleted.clear();
      _historyDeletedEpisodes.clear();
      await _persistHistoryDeleted();
    } catch (e) {
      if (generation == _generation) {
        syncError = friendlyError(e);
        notifyListeners();
      }
    }
  }

  Future<void> updateAvatar(String url) async {
    final current = user;
    if (current == null) return;
    final updated = await cloud.saveProfile({
      ...current.loginPayload,
      'avatar_url': url,
      'avatar_set': true,
    });
    user = updated;
    await _storeProfile();
    notifyListeners();
  }

  Future<void> updateBackground({
    required String url,
    required bool blur,
    required String type,
    required double scale,
    required double shiftX,
    required double shiftY,
  }) async {
    final current = user;
    if (current == null) return;
    final updated = await cloud.saveProfile({
      ...current.loginPayload,
      'background_url': url,
      'background_blur': blur,
      'background_type': type,
      'background_scale': scale,
      'background_shift_x': shiftX,
      'background_shift_y': shiftY,
    });
    user = updated;
    await _storeProfile();
    notifyListeners();
  }

  Future<void> setAvatarFrame(String style) async {
    final current = user;
    if (current == null) return;
    await cloud.setAvatarFrame(style);
    user = UserProfile.fromJson({...current.data, 'avatar_frame': style});
    await _storeProfile();
    notifyListeners();
  }

  Future<void> setTagStyle(String style, {bool premium = false}) async {
    final current = user;
    if (current == null) return;
    await cloud.setTagStyle(style, premium: premium);
    final key = premium
        ? 'premium_tag_style'
        : current.isDeveloper
        ? 'dev_tag_style'
        : 'admin_tag_style';
    user = UserProfile.fromJson({...current.data, key: style});
    await _storeProfile();
    notifyListeners();
  }

  Future<void> rename(String name) async {
    final clean = name.trim();
    if (clean.length < 3 || clean.length > 24) {
      throw const AppFailure('Nama harus berisi 3–24 karakter.');
    }
    if (user == null) return;
    user = await cloud.saveProfile({...user!.loginPayload, 'username': clean});
    await _storeProfile();
    notifyListeners();
  }

  static final RegExp _polaHandle = RegExp(r'^[a-zA-Z0-9]{3,20}$');
  Future<void> setHandle(String raw) async {
    final bersih = raw.trim().replaceFirst(RegExp(r'^@+'), '');
    if (!_polaHandle.hasMatch(bersih)) {
      throw const AppFailure(
        'Username 3–20 karakter: hanya huruf biasa (a–z) dan angka.',
      );
    }
    final current = user;
    if (current == null) return;
    final saved = await cloud.saveHandle(current.id, bersih.toLowerCase());
    user = UserProfile.fromJson({...current.data, 'handle': saved});
    await _storeProfile();
    notifyListeners();
  }

  Future<void> updateBio(String raw) async {
    final bersih = raw.trim();
    if (bersih.length > 160) {
      throw const AppFailure('Bio maksimal 160 karakter.');
    }
    final current = user;
    if (current == null) return;
    final tersimpan = await cloud.saveBio(bersih);
    user = UserProfile.fromJson({...current.data, 'bio': tersimpan});
    await _storeProfile();
    notifyListeners();
  }

  Future<void> setAutoplay(bool value) async {
    await preferences.setBool('autoplay', value);
    notifyListeners();
  }

  Future<void> setQuality(String value) async {
    await preferences.setString('quality', value);
    notifyListeners();
  }

  Future<void> setServerUtama(int value) async {
    await preferences.setInt('server_utama', value.clamp(1, 3));
    notifyListeners();
  }

  Future<void> setPlaybackSpeed(double value) async {
    await preferences.setDouble('playback_speed', value.clamp(0.5, 2));
    notifyListeners();
  }

  Future<void> setReducedMotion(bool value) async {
    await preferences.setBool('reduced-motion', value);
    notifyListeners();
  }

  Future<void> setGestures(bool value) async {
    await preferences.setBool('gestures', value);
    notifyListeners();
  }

  Future<void> setEnglishTitles(bool value) async {
    await preferences.setBool('judul_english', value);
    englishTitles.value = value;
    notifyListeners();
  }

  Future<void> setPopupXp(bool value) async {
    await preferences.setBool('popup_xp', value);
    notifyListeners();
  }

  Future<void> setPopupLevel(bool value) async {
    await preferences.setBool('popup_level', value);
    notifyListeners();
  }

  /// Sakelar tunggal Settings. Menyalakan meminta izin sistem; bila
  /// ditolak sakelar tetap mati. Mengembalikan nilai efektif.
  Future<bool> setNotificationsEnabled(bool value) async {
    var efektif = value;
    if (value && !await PushService.instance.izinAktif()) {
      efektif = await PushService.instance.mintaIzin();
    }
    await preferences.setBool('notif_gabungan', efektif);
    await sinkronNotifikasi();
    notifyListeners();
    return efektif && PushService.instance.izinDiberikan;
  }

  Future<void> setReplyPushEnabled(bool value) =>
      setNotificationsEnabled(value);

  /// Izin diminta sekali saat pertama masuk app (cermin Kotlin);
  /// penolakan tidak diminta lagi dari sini — Settings yang meminta.
  Future<void> mintaIzinNotifikasiSekali() async {
    if (preferences.getBool('izin_notif_diminta') ?? false) return;
    if (await PushService.instance.izinAktif()) {
      await preferences.setBool('izin_notif_diminta', true);
      await sinkronNotifikasi();
      return;
    }
    final diberi = await PushService.instance.mintaIzin();
    await preferences.setBool('izin_notif_diminta', true);
    if (diberi) await preferences.setBool('notif_gabungan', true);
    await sinkronNotifikasi();
    notifyListeners();
  }

  /// Daftarkan token FCM perangkat ini (device_id = ANDROID_ID, satu
  /// token aktif per perangkat). Tanpa token: fallback /push/enabled.
  Future<void> sinkronNotifikasi() async {
    if (user == null || !PushService.instance.siap) return;
    final token = await PushService.instance.tokenFcm();
    if (token == null || token.isEmpty) {
      try {
        await cloud.setPushEnabled(notificationsEnabled);
      } catch (_) {}
      return;
    }
    await _daftarTokenAman(token);
  }

  Future<void> _daftarTokenAman(String token) async {
    if (user == null || token.isEmpty) return;
    try {
      final lama = preferences.getString('push_token') ?? '';
      if (lama.isNotEmpty && lama != token) {
        try {
          await cloud.unregisterDevice(token: lama);
        } catch (_) {}
      }
      await cloud.registerDevice(
        token: token,
        enabled: notificationsEnabled,
        reply: notificationsEnabled,
        deviceId: await PushService.instance.androidId(),
      );
      await preferences.setString('push_token', token);
    } catch (_) {
      // Jaringan gagal: sinkron berikutnya (buka app/login) mencoba lagi.
    }
  }

  /// Dipanggil integrasi FCM saat token perangkat tersedia.
  Future<void> registerPushToken(String token) => _daftarTokenAman(token);

  Future<void> _segarkanProfil() async {
    if (user == null) return;
    try {
      user = await cloud.me();
      await _storeProfile();
      notifyListeners();
    } catch (_) {}
  }

  void _revisiNotifikasi() => unawaited(segarkanBadgeNotifikasi());

  Future<void> segarkanBadgeNotifikasi() async {
    await preferences.reload();
    final lokal = kotakNotifikasi.belumDibaca;
    if (lokal != notifUnread) {
      notifUnread = lokal;
      notifyListeners();
    }
  }

  /// Impor sekali baris legacy /inbox ke kotak lokal. GET /inbox
  /// menghapus baris reply lama di server setelah dibaca, jadi ini
  /// hanya boleh jalan satu kali.
  Future<void> imporLegacySekali() async {
    if (user == null || kotakNotifikasi.imporSelesai) return;
    try {
      final state = await cloud.inbox(limit: 100);
      await kotakNotifikasi.imporLama(state.items);
      await kotakNotifikasi.tandaiImporSelesai();
      await segarkanBadgeNotifikasi();
    } catch (_) {
      // Gagal jaringan: coba lagi buka app berikutnya.
    }
  }

  /// Sinkron balasan komentar dengan watermark (cadangan push).
  Future<void> sinkronBalasanKomentar() async {
    if (user == null) return;
    final kotak = kotakNotifikasi;
    final mulai = DateTime.now().millisecondsSinceEpoch;
    final sejak =
        kotak.balasanSejak ?? mulai - const Duration(days: 3).inMilliseconds;
    try {
      final balasan = await cloud.balasanKomentar(sejak);
      balasan.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      for (final b in balasan) {
        await kotak.tambah(
          judul: '${b.nama.isEmpty ? 'Seseorang' : b.nama} membalas komentarmu',
          isi: b.isi,
          slugEpisode: b.episode,
          komentarId: b.id,
          dariId: b.dariId,
          dariNama: b.nama,
          dariAvatar: b.avatar,
          dariPeran: b.peran,
          dariFrame: b.bingkai,
          waktu: b.createdAt,
        );
      }
      await kotak.simpanBalasanSejak(mulai - 60000);
      await segarkanBadgeNotifikasi();
    } catch (_) {}
  }

  /// Permintaan teman/afinitas masuk: catat lokal; yang pertama kali
  /// terlihat juga jadi notifikasi sistem Terima/Tolak (cadangan push).
  Future<void> periksaPermintaanMasuk() async {
    if (user == null) return;
    final kotak = kotakNotifikasi;
    try {
      final afinitas = await cloud.affinityState();
      for (final a in afinitas.incoming) {
        final judul = 'Ajakan jadi ${a.kind.label}';
        final isi =
            '${a.name} mengajakmu menjalin hubungan sebagai '
            '${a.kind.label.toLowerCase()}.';
        final baru = await kotak.tambahPermintaan(
          kind: 'affinity',
          refId: a.id,
          eventId: a.id,
          judul: judul,
          isi: isi,
          dariId: a.userId,
          dariNama: a.name,
          dariAvatar: a.avatarUrl,
          dariPeran: a.role,
          dariFrame: a.avatarFrame,
        );
        if (baru != null && PushService.instance.siap) {
          await PushService.instance.tampilkan(
            PushPayload({
              'jenis': 'afinitas',
              'aksi': 'request',
              'kind': a.kind.wire,
              'relasi': a.id,
              'dari': a.userId,
              'nama': a.name,
              'avatar': a.avatarUrl,
              'peran': a.role,
              'bingkai': a.avatarFrame,
              'title': judul,
              'body': isi,
            }),
          );
        }
      }
    } catch (_) {}
    try {
      final teman = await cloud.friends();
      for (final f in teman.incoming) {
        const judul = 'Permintaan teman baru';
        final isi = '${f.name} ingin menambahkanmu sebagai teman.';
        final baru = await kotak.tambahPermintaan(
          kind: 'friend',
          refId: f.requestId,
          eventId: f.requestId,
          judul: judul,
          isi: isi,
          dariId: f.id,
          dariNama: f.name,
          dariAvatar: f.avatar,
          dariPeran: f.role,
          dariFrame: f.avatarFrame,
        );
        if (baru != null && PushService.instance.siap) {
          await PushService.instance.tampilkan(
            PushPayload({
              'jenis': 'friend',
              'aksi': 'request',
              'relasi': f.requestId,
              'dari': f.id,
              'nama': f.name,
              'avatar': f.avatar,
              'peran': f.role,
              'bingkai': f.avatarFrame,
              'title': judul,
              'body': isi,
            }),
          );
        }
      }
    } catch (_) {}
    try {
      final (_, belum) = await cloud.clanNotifications();
      if (belum != clanNotifUnread) {
        clanNotifUnread = belum;
        notifyListeners();
      }
    } catch (_) {}
    await segarkanBadgeNotifikasi();
  }

  void _aturPresence() {
    _timerPresence?.cancel();
    _timerPresence = null;
    if (user == null) return;
    unawaited(_pingPresence());
    _timerPresence = Timer.periodic(const Duration(seconds: 30), (_) {
      if (appDiDepan && user != null) unawaited(_pingPresence());
    });
  }

  Future<void> _pingPresence() async {
    try {
      await cloud.presencePing();
    } catch (_) {}
  }

  Future<void> _clearSession() async {
    _generation++;
    user = null;
    userXp = null;
    xpPopup = null;
    banInfo = null;
    muteInfo = null;
    availableUpdate = null;
    perluMasukUlang = false;
    _watchSeconds = 0;
    _secondsSinceXpPopup = 0;
    bookmarks = [];
    history = [];
    cloud.session = null;
    cloud.idToken = null;
    ChatAktif.userIdSaya = null;
    ChatAktif.peer = null;
    ChatAktif.room = null;
    _timerPresence?.cancel();
    _timerPresence = null;
    _timerBerkala?.cancel();
    _timerBerkala = null;
    _timerRetrySesi?.cancel();
    _timerRetrySesi = null;
    await storage.delete(key: 'kyora-session');
    await storage.delete(key: 'kyora-profile');
  }

  /// Keluar = seperti baru dipasang (cermin `bersihkanUntukKeluar`
  /// Kotlin): seluruh prefs dibersihkan (terms/mode/tema/search/
  /// broadcast/koleksi/notifikasi lokal/cache katalog), unduhan
  /// dipertahankan karena milik perangkat.
  Future<void> signOut() async {
    busy = true;
    notifyListeners();
    try {
      var token = preferences.getString('push_token') ?? '';
      if (token.isEmpty) {
        token = await PushService.instance.tokenFcm() ?? '';
      }
      // Tanpa token yang diketahui, jangan kirim body kosong: server
      // menafsirkannya sebagai hapus semua token perangkat akun ini.
      if (token.isNotEmpty) {
        await cloud.unregisterDevice(token: token);
      }
    } catch (_) {}
    try {
      await cloud.logout();
    } catch (_) {
      /* Local logout must still work offline. */
    }
    try {
      await google.signOut();
    } catch (_) {
      /* Provider can be unavailable offline. */
    }
    await _clearSession();
    _historyDeleted.clear();
    _historyDeletedEpisodes.clear();
    await catalog.clearCache();
    final unduhan = preferences.getString('downloads:v1');
    await preferences.clear();
    if (unduhan != null) {
      await preferences.setString('downloads:v1', unduhan);
    }
    catalog.mode = 'anime';
    englishTitles.value = false;
    remoteConfig = null;
    notifUnread = 0;
    clanNotifUnread = 0;
    syncError = null;
    masukLagi = true;
    busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timerPresence?.cancel();
    _timerBerkala?.cancel();
    _timerRetrySesi?.cancel();
    catalog.dispose();
    cloud.dispose();
    super.dispose();
  }
}
