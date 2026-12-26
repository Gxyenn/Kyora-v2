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
  Timer? _timerPresence;
  int _generation = 0;
  Future<void>? _bootFuture;

  bool get maintenance => remoteConfig?.maintenance.active ?? false;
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
    if (b == null || !b.active || b.message.isEmpty) return null;
    final seen = preferences.getString('broadcast_seen') ?? '';
    final key = b.id.isNotEmpty ? b.id : b.message.hashCode.toString();
    return seen == key ? null : b;
  }

  Future<void> dismissBroadcast() async {
    final b = remoteConfig?.broadcast;
    if (b == null) return;
    final key = b.id.isNotEmpty ? b.id : b.message.hashCode.toString();
    await preferences.setString('broadcast_seen', key);
    notifyListeners();
  }

  Future<void> setContentMode(String mode) async {
    await preferences.setString('content_mode', mode);
    catalog.mode = mode;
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
      if (update.url.isNotEmpty && update.newerThan(AppConfig.appVersionCode)) {
        availableUpdate = update;
      }
      notifyListeners();
    } catch (_) {
      // Konfigurasi jauh opsional; kegagalan tidak menghentikan aplikasi.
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
      if (raw != null && cloud.session != null) {
        onStatus?.call('Memulihkan sesi');
        user = UserProfile.fromJson(objectOf(jsonDecode(raw)));
        _readCollections();
        try {
          user = await cloud.me();
          await _storeProfile();
          onStatus?.call('Menyelaraskan koleksi');
          await sync();
        } on AppFailure catch (e) {
          if (e.status == 401 || e.status == 403) {
            await _clearSession();
            authError = e.message;
          } else {
            syncError = e.message;
          }
        }
      }
    } catch (_) {
      await _clearSession();
      authError = 'Sesi lokal belum bisa dipulihkan. Silakan masuk kembali.';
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
      await cloud.createSession(token);
      statusMuat = 'Memuat profil';
      notifyListeners();
      final payload = <String, dynamic>{
        'id': account.id,
        'email': account.email,
        'name': account.displayName ?? account.email.split('@').first,
        'avatar_url': account.photoUrl ?? '',
      };
      // Match the source login sync: never overwrite background or server roles.
      user = await cloud.saveProfile(payload);
      if (user!.id.isEmpty) user = await cloud.me();
      await storage.write(key: 'kyora-session', value: cloud.session);
      await _storeProfile();
      _generation++;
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
      unawaited(sinkronNotifikasi());
      unawaited(imporLegacySekali());
    } catch (e) {
      authError = friendlyError(e);
      await _clearSession();
    } finally {
      statusMuat = '';
      busy = false;
      notifyListeners();
    }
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
      return generation == _generation;
    } catch (_) {
      return false;
    }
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
    user = await cloud.saveProfile({...current.loginPayload, 'bio': bersih});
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
    _watchSeconds = 0;
    _secondsSinceXpPopup = 0;
    bookmarks = [];
    history = [];
    cloud.session = null;
    cloud.idToken = null;
    ChatAktif.userIdSaya = null;
    _timerPresence?.cancel();
    _timerPresence = null;
    await preferences.setBool('chat_popup', false);
    await preferences.setBool('chat_ikon_disembunyi', false);
    await preferences.setBool('chat_popup', false);
    await preferences.setBool('chat_ikon_disembunyi', false);
    await storage.delete(key: 'kyora-session');
    await storage.delete(key: 'kyora-profile');
  }

  Future<void> signOut() async {
    busy = true;
    notifyListeners();
    final id = user?.id;
    try {
      final token = preferences.getString('push_token') ?? '';
      await cloud.unregisterDevice(token: token.isEmpty ? null : token);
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
    if (id != null) {
      await preferences.remove(_key('bookmarks', id));
      await preferences.remove(_key('history', id));
      await preferences.remove(_key('history-deleted', id));
      await preferences.remove(_key('history-deleted-ep', id));
    }
    _historyDeleted.clear();
    _historyDeletedEpisodes.clear();
    await catalog.clearCache();
    syncError = null;
    masukLagi = true;
    busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    catalog.dispose();
    cloud.dispose();
    super.dispose();
  }
}
