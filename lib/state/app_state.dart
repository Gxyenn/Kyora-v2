import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import '../core/title_pref.dart';
import '../data/cache_swr.dart';
import '../data/catalog_api.dart';
import '../data/cloud_api.dart';
import '../data/download_service.dart';
import '../data/models.dart';
import '../data/extra_models.dart';
import '../data/media_upload.dart';
import '../data/notifikasi_lokal.dart';
import '../data/premium_popup.dart';
import '../data/push_payload.dart';
import '../data/push_service.dart';

/// Nomor episode dari slug: angka **terakhir** (slug berbentuk
/// `5039__judul__episode-2`), `-1` bila tidak ada angka. Persis
/// `episodeNumberFrom` Kotlin.
int episodeNumberFromSlug(String slug) =>
    int.tryParse(RegExp(r'(\d+)(?!.*\d)').firstMatch(slug)?.group(1) ?? '') ??
    -1;

/// Urutan wakil grup: episode tertinggi menang, seri → paling baru diubah.
int _bandingEpisode(WatchEntry a, WatchEntry b) {
  final nomor = episodeNumberFromSlug(
    b.episodeSlug,
  ).compareTo(episodeNumberFromSlug(a.episodeSlug));
  return nomor != 0 ? nomor : b.updatedAt.compareTo(a.updatedAt);
}

/// Entri lanjut dari daftar episode satu anime: episode tertinggi yang
/// belum selesai; bila semua selesai, episode tertinggi (diputar ulang
/// dari awal). Bukan yang paling baru dibuka — membuka ulang episode 1
/// tidak memundurkan perkembangan tontonan.
WatchEntry? _lanjutDari(List<WatchEntry> episodes) {
  if (episodes.isEmpty) return null;
  final urut = [...episodes]..sort(_bandingEpisode);
  return urut.where((e) => !e.completed).firstOrNull ?? urut.first;
}

/// Riwayat satu anime: seluruh episode yang pernah ditonton di dalam
/// satu grup, diwakili entri [lanjut] pada daftar Koleksi.
class HistoryGroup {
  HistoryGroup(this.animeSlug, List<WatchEntry> episodes)
    : episodes = ([...episodes]..sort(_bandingEpisode));
  final String animeSlug;

  /// Episode-episode dalam grup, tertinggi di depan.
  final List<WatchEntry> episodes;

  /// Wakil grup sekaligus tujuan ketuk kartu (lanjut menonton).
  WatchEntry get lanjut => _lanjutDari(episodes)!;

  /// Aktivitas terakhir grup (episode mana pun) — kunci urutan daftar.
  int get updatedAt =>
      episodes.fold(0, (m, e) => e.updatedAt > m ? e.updatedAt : m);
}

/// Satu perubahan bookmark yang belum sampai ke server (antrean sinkron).
/// `add=false` sekaligus tombstone: slug ini tidak boleh hidup lagi dari
/// salinan server selama penghapusannya belum terkirim.
class _BookmarkPending {
  const _BookmarkPending({
    required this.slug,
    required this.add,
    required this.ts,
    this.anime,
  });
  final String slug;
  final bool add;
  final int ts;
  final Anime? anime;
}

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
       _googleSuntikan = google != null,
       _googleClientIdAktif =
           preferences.getString('google_client_id') ??
           AppConfig.googleClientId,
       google =
           google ??
           GoogleSignIn(
             // Cache terakhir dari server; disegarkan sebelum login.
             serverClientId:
                 preferences.getString('google_client_id') ??
                 AppConfig.googleClientId,
             scopes: const ['email', 'profile'],
           ) {
    this.cloud.refreshSession = _refreshSession;
    this.catalog.mode = preferences.getString('content_mode') ?? 'anime';
    PushService.instance.saatTokenBerubah = (t) =>
        unawaited(_daftarTokenAman(t));
    PushService.instance.saatGift = (p) => unawaited(_tanganiGiftPush(p));
    PushService.instance.revisi.addListener(_revisiNotifikasi);
    // Unduhan per-akun: ruang unduhan mengikuti akun yang masuk
    // (cermin DownloadStore kunci per akun Kotlin).
    addListener(_sinkronAkunUnduhan);
  }

  String? _akunUnduhanTerakhir;
  String? _ruangCacheUid;
  int _ruangCacheGenerasi = -1;
  bool _ruangCacheAwal = true;

  /// Samakan ruang cache (uid+generasi) ke cloud/catalog/cache statis.
  /// Setiap perubahan ruang — logout, ganti akun, masuk ulang dengan
  /// akun yang sama — membuang cache chat/statis akun sebelumnya supaya
  /// tidak bocor ke akun berikutnya.
  void _sinkronRuangCache() {
    final id = user?.id;
    if (!_ruangCacheAwal &&
        id == _ruangCacheUid &&
        _generation == _ruangCacheGenerasi) {
      return;
    }
    _ruangCacheAwal = false;
    _ruangCacheUid = id;
    _ruangCacheGenerasi = _generation;
    cloud.aturRuangCache(id, _generation);
    catalog.aturRuangCache(id, _generation);
    CacheStatisAkun.bersihkanSemua();
    ChatAktif.peer = null;
    ChatAktif.room = null;
    ChatAktif.userIdSaya = id;
  }

  void _sinkronAkunUnduhan() {
    _sinkronRuangCache();
    final id = user?.id;
    if (id == _akunUnduhanTerakhir) return;
    _akunUnduhanTerakhir = id;
    unawaited(DownloadManager.instance.setAccount(id));
  }

  final SharedPreferences preferences;
  final CatalogApi catalog;
  final CloudApi cloud;
  final FlutterSecureStorage storage;
  GoogleSignIn google;
  final bool _googleSuntikan;
  String _googleClientIdAktif;
  UserProfile? user;
  int? userXp;
  XpGain? xpPopup;

  /// Popup Unlock Premium yang menunggu ditampilkan gerbang aplikasi
  /// (beli disetujui / gift ke penerima yang belum Premium).
  PopupPremiumData? premiumPopup;
  Timer? _timerPremium;
  bool _premiumMenunggu = false;
  bool _periksaPremiumBerjalan = false;
  int _watchSeconds = 0;
  int _secondsSinceXpPopup = 0;

  // Gain XP/Kyrstal yang sudah terkirim server tetapi popup-nya belum
  // boleh tampil (pemutar masih jalan / belum 60 detik): diakumulasi,
  // tidak dibuang, sampai syarat tampil terpenuhi.
  XpGain? _gainMenunggu;

  // Keadaan pemutar untuk syarat popup: tampil hanya saat pindah
  // episode atau pemutar tertutup total.
  int _watchAktif = 0;
  int _readerAktif = 0;
  bool _miniTampil = false;
  bool _nobarAktif = false;

  bool get _pemutarTertutup =>
      _watchAktif == 0 && _readerAktif == 0 && !_miniTampil && !_nobarAktif;
  bool booting = true, busy = false, masukLagi = false;
  RemoteConfig? remoteConfig;
  BanInfo? banInfo;
  MuteInfo? muteInfo;
  AppUpdate? availableUpdate;
  String statusMuat = '';
  String? authError, syncError;
  List<Anime> bookmarks = [];
  List<WatchEntry> history = [];

  /// Sinkron koleksi (bookmark+riwayat) sedang berjalan — layar Koleksi
  /// memakai ini untuk keadaan memuat/galat tanpa menutupi data lokal.
  bool koleksiSyncing = false;

  /// Jumlah perubahan bookmark yang masih antre terkirim ke server.
  int get bookmarkPendingCount => _bookmarkPending.length;
  bool get termsAccepted => preferences.getBool('terms-v1') ?? false;
  bool get autoplay => preferences.getBool('autoplay') ?? true;
  String get quality => preferences.getString('quality') ?? '720p';
  bool get reducedMotion => preferences.getBool('reduced-motion') ?? false;
  bool get gestures => preferences.getBool('gestures') ?? true;
  bool get englishTitlesPref => preferences.getBool('judul_english') ?? false;
  int get serverUtama => (preferences.getInt('server_utama') ?? 1).clamp(1, 3);

  /// Pilihan audio player yang diingat: `sub` (bawaan) atau `dub`.
  String get audioPilihan =>
      preferences.getString('audio_pilihan') == 'dub' ? 'dub' : 'sub';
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
  NotifikasiLokal get kotakNotifikasi {
    final id = user?.id ?? '';
    // Push latar membaca akun aktif dari prefs untuk kotak yang sama.
    if (id.isNotEmpty &&
        preferences.getString('kyora_notif_akun') != id) {
      preferences.setString('kyora_notif_akun', id);
    }
    return NotifikasiLokal(preferences, akun: id);
  }
  int notifUnread = 0;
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

  /// Berubah tiap ganti akun/keluar/masuk ulang: shell dibangun ulang supaya
  /// semua tab meminta data ke server lagi.
  int get ruangAkun => _generation;
  Future<void>? _bootFuture;

  /// Maintenance berlaku untuk semua kecuali owner (cermin Kotlin),
  /// supaya owner selalu bisa masuk untuk mematikannya.
  bool get maintenance =>
      (remoteConfig?.maintenance.blocksNow() ?? false) &&
      !AppConfig.isOwner(user?.email ?? '');
  String get contentMode =>
      CatalogApi.normalisasiMode(preferences.getString('content_mode'));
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

  /// Posisi popup chat yang diingat persisten sebagai fraksi 0..1 dari
  /// ruang geraknya (bukan piksel), jadi tetap masuk akal sesudah rotasi/
  /// ganti ukuran layar. [jendela] = jendela popup, selain itu gelembung.
  ({double x, double y})? posisiFraksiPopupChat({required bool jendela}) {
    final awalan = jendela ? 'chat_popup_jendela' : 'chat_popup_ikon';
    final x = preferences.getDouble('${awalan}_x');
    final y = preferences.getDouble('${awalan}_y');
    if (x == null || y == null) return null;
    return (x: x.clamp(0.0, 1.0), y: y.clamp(0.0, 1.0));
  }

  Future<void> simpanPosisiFraksiPopupChat({
    required bool jendela,
    required double x,
    required double y,
  }) async {
    final awalan = jendela ? 'chat_popup_jendela' : 'chat_popup_ikon';
    await preferences.setDouble('${awalan}_x', x.clamp(0.0, 1.0));
    await preferences.setDouble('${awalan}_y', y.clamp(0.0, 1.0));
  }

  List<Anime> get bookmarksMode => bookmarks
      .where((a) => CatalogApi.modeSlug(a.slug) == contentMode)
      .toList();
  List<WatchEntry> get historyMode => history
      .where((h) => CatalogApi.modeSlug(h.animeSlug) == contentMode)
      .toList();

  /// Riwayat untuk ditampilkan: satu grup per anime (bukan per episode),
  /// grup paling baru aktif di depan. Cermin `historyByAnime` Kotlin,
  /// ditambah daftar episode di dalam grup.
  List<HistoryGroup> get historyByAnime {
    final grup = <String, List<WatchEntry>>{};
    for (final e in historyMode) {
      grup.putIfAbsent(e.animeSlug, () => []).add(e);
    }
    return grup.entries.map((e) => HistoryGroup(e.key, e.value)).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  List<String> get savedGifs =>
      preferences.getStringList('chat_gif_saved') ?? const [];
  String get appModeLabel => switch (contentMode) {
    'donghua' => 'Donghua',
    'film' => 'Film',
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
    final m = CatalogApi.normalisasiMode(mode);
    if (m == contentMode) return;
    await preferences.setString('content_mode', m);
    catalog.mode = m;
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
        _sinkronRuangCache();
        _readCollections();
      }
      if (cloud.session != null || tersimpan != null) {
        onStatus?.call('Memulihkan sesi');
        try {
          user = await cloud.me();
          _sinkronRuangCache();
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
                _sinkronRuangCache();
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

  /// Samakan client ID Google dengan server sebelum login: server sumber
  /// kebenaran (`GET /app/config`), hasil di-cache di preferences. Server
  /// tidak terjangkau → cache terakhir, terakhir fallback tertanam.
  /// Instance suntikan test tidak pernah ditimpa.
  Future<void> _siapkanGoogleDariServer() async {
    if (_googleSuntikan) return;
    String id;
    try {
      id = (await cloud.googleClientId()).trim();
    } catch (_) {
      return;
    }
    if (!id.endsWith('.apps.googleusercontent.com')) return;
    await preferences.setString('google_client_id', id);
    if (id == _googleClientIdAktif) return;
    _googleClientIdAktif = id;
    google = GoogleSignIn(
      serverClientId: id,
      scopes: const ['email', 'profile'],
    );
  }

  Future<void> signIn({bool forcePicker = false}) async {
    if (busy || !termsAccepted) return;
    busy = true;
    authError = null;
    statusMuat = 'Menghubungkan server';
    notifyListeners();
    try {
      await _siapkanGoogleDariServer();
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
        // Sinkron login gagal (mis. jeda foto 24 jam) bukan berarti profil
        // hilang: ambil profil asli lewat /me supaya @username, ID publik,
        // dan lainnya tetap terbawa. Profil Google polos hanya cadangan
        // terakhir — dulu langsung dipakai, sehingga pengguna disuruh
        // mengatur @username lagi setiap masuk ulang.
        try {
          user = await cloud.me();
        } catch (_) {
          user = UserProfile.fromJson(payload);
          syncError = friendlyError(e);
        }
      }
      // Ruang cache diganti sebelum data akun baru dimuat: cache chat/
      // statis akun sebelumnya tidak boleh ikut terbaca akun ini.
      _generation++;
      _sinkronRuangCache();
      if (cloud.session != null) {
        await storage.write(key: 'kyora-session', value: cloud.session);
      } else {
        await storage.delete(key: 'kyora-session');
      }
      await _storeProfile();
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
      await _siapkanGoogleDariServer();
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
    _generation++;
    _sinkronRuangCache();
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
    _aturPeriksaPremium();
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
    _historyTombstone
      ..clear()
      ..addAll(_readTombstone('history-tombstone', 'history-deleted'));
    _historyEpisodeTombstone
      ..clear()
      ..addAll(_readTombstone('history-tombstone-ep', 'history-deleted-ep'));
    history = history.where((e) => !_sudahDihapus(e)).toList();
    _bookmarkPending
      ..clear()
      ..addAll(
        read('bookmark-pending')
            .map(
              (j) => _BookmarkPending(
                slug: textOf(j['slug']),
                add: j['add'] == true,
                ts: intOf(j['ts']),
                anime: j['anime'] is Map
                    ? Anime.fromJson(objectOf(j['anime']))
                    : null,
              ),
            )
            .where((op) => op.slug.isNotEmpty),
      );
    // Antrean adalah kebenaran terakhir bila aplikasi mati di tengah
    // penulisan: hapus yang antre menyingkirkan salinan lokal, tambah
    // yang antre memastikan judulnya ada.
    final antreHapus = {
      for (final op in _bookmarkPending)
        if (!op.add) op.slug,
    };
    final terlihat = <String>{};
    bookmarks = bookmarks
        .where(
          (a) =>
              a.slug.isNotEmpty &&
              !antreHapus.contains(a.slug) &&
              terlihat.add(a.slug),
        )
        .toList();
    for (final op in _bookmarkPending) {
      final anime = op.anime;
      if (op.add && anime != null && terlihat.add(op.slug)) {
        bookmarks.add(anime);
      }
    }
  }

  final List<_BookmarkPending> _bookmarkPending = [];

  /// Bentuk simpanan lokal bookmark: info kartu yang tidak punya kolom
  /// di database cloud ikut disimpan (sinopsis/genre/studio/tanggal),
  /// persis `toJsonLokal` Kotlin. `aired` dipakai karena `Anime.fromJson`
  /// membaca tanggal dari kunci itu.
  Json _bookmarkJson(Anime a) => {
    ...a.toJson(),
    if (a.synopsis.isNotEmpty) 'synopsis': a.synopsis,
    if (a.studio.isNotEmpty) 'studio': a.studio,
    if (a.genres.isNotEmpty) 'genres': a.genres,
    if (a.tanggal.isNotEmpty) 'aired': a.tanggal,
    if (a.totalEpisodes.isNotEmpty) 'total_episodes': a.totalEpisodes,
  };

  Future<void> _persistBookmarkPending(String userId) async {
    await preferences.setString(
      _key('bookmark-pending', userId),
      jsonEncode([
        for (final op in _bookmarkPending)
          {
            'slug': op.slug,
            'add': op.add,
            'ts': op.ts,
            if (op.anime != null) 'anime': _bookmarkJson(op.anime!),
          },
      ]),
    );
  }

  /// Masukkan perubahan ke antrean; perubahan terakhir per slug menang
  /// (tambah→hapus→tambah saat offline cukup satu operasi terkirim).
  void _enqueueBookmark(Anime anime, bool add) {
    _bookmarkPending.removeWhere((op) => op.slug == anime.slug);
    _bookmarkPending.add(
      _BookmarkPending(
        slug: anime.slug,
        add: add,
        ts: DateTime.now().millisecondsSinceEpoch,
        anime: add ? anime : null,
      ),
    );
  }

  Future<Object?>? _bookmarkFlushFuture;
  bool _bookmarkFlushAgain = false;

  /// Kirim antrean bookmark ke server. Yang gagal tetap antre (offline
  /// tidak menghilangkan perubahan); mengembalikan galat terakhir.
  Future<Object?> _flushBookmarkPending(String userId, int generation) async {
    final berjalan = _bookmarkFlushFuture;
    if (berjalan != null) {
      _bookmarkFlushAgain = true;
      return berjalan;
    }
    final work = _flushBookmarkPendingInner(userId, generation);
    _bookmarkFlushFuture = work;
    try {
      return await work;
    } finally {
      _bookmarkFlushFuture = null;
      if (_bookmarkFlushAgain) {
        _bookmarkFlushAgain = false;
        final current = user;
        if (current != null && _bookmarkPending.isNotEmpty) {
          unawaited(_flushBookmarkPending(current.id, _generation));
        }
      }
    }
  }

  Future<Object?> _flushBookmarkPendingInner(
    String userId,
    int generation,
  ) async {
    Object? galat;
    final dicoba = <String>{};
    while (true) {
      final ops = _bookmarkPending
          .where((op) => !dicoba.contains('${op.slug}:${op.ts}:${op.add}'))
          .toList();
      if (ops.isEmpty) break;
      for (final op in ops) {
        dicoba.add('${op.slug}:${op.ts}:${op.add}');
        if (generation != _generation) return galat;
        try {
          await cloud.bookmark(
            userId,
            op.anime ?? Anime(slug: op.slug, title: ''),
            op.add,
          );
          if (generation != _generation) return galat;
          _bookmarkPending.removeWhere(
            (o) => o.slug == op.slug && o.ts == op.ts && o.add == op.add,
          );
        } catch (e) {
          galat = e;
        }
      }
      await _persistBookmarkPending(userId);
    }
    return galat;
  }

  /// Penanda hapus riwayat (tombstone): slug anime (atau `*` = semua) →
  /// waktu dihapus (ms). Sinkron dua arah tanpa penanda ini membuat entri
  /// yang baru dihapus "hidup lagi" dari server/perangkat lain. Entri
  /// dengan `updatedAt` SETELAH waktu hapus (ditonton lagi) tetap sah —
  /// persis `tombstoneRiwayat`/`sudahDihapus` Kotlin.
  final Map<String, int> _historyTombstone = {};
  final Map<String, int> _historyEpisodeTombstone = {};

  bool _sudahDihapus(WatchEntry e) {
    var waktu = _historyTombstone[e.animeSlug] ?? 0;
    final semua = _historyTombstone['*'] ?? 0;
    if (semua > waktu) waktu = semua;
    final episode = _historyEpisodeTombstone[e.episodeSlug] ?? 0;
    if (episode > waktu) waktu = episode;
    return waktu > 0 && e.updatedAt <= waktu;
  }

  Map<String, int> _readTombstone(String name, String legacyName) {
    final hasil = <String, int>{};
    try {
      final raw = objectOf(
        jsonDecode(preferences.getString(_key(name)) ?? '{}'),
      );
      raw.forEach((slug, waktu) {
        final ts = intOf(waktu);
        if (slug.isNotEmpty && ts > 0) hasil[slug] = ts;
      });
    } catch (_) {}
    // Format lama: daftar slug tanpa waktu. Anggap dihapus sekarang —
    // entri lama tetap tersaring, tontonan baru sesudah ini tetap sah.
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    for (final slug
        in preferences.getStringList(_key(legacyName)) ?? const <String>[]) {
      if (slug.isNotEmpty) hasil.putIfAbsent(slug, () => sekarang);
    }
    return hasil;
  }

  Future<void> _persistHistoryDeleted() async {
    final id = user?.id;
    if (id == null) return;
    await preferences.setString(
      _key('history-tombstone', id),
      jsonEncode(_historyTombstone),
    );
    await preferences.setString(
      _key('history-tombstone-ep', id),
      jsonEncode(_historyEpisodeTombstone),
    );
    await preferences.remove(_key('history-deleted', id));
    await preferences.remove(_key('history-deleted-ep', id));
  }

  /// Kirim penanda hapus yang belum sampai ke server; yang berhasil
  /// dibuang dari antrean. Mengembalikan galat terakhir (null = bersih).
  Future<Object?> _kirimHapusRiwayat(String userId, int generation) async {
    Object? galat;
    // Hapus-semua dulu: bila berhasil, penanda per-anime yang lebih lama
    // ikut gugur.
    final kunci = _historyTombstone.keys.toList()
      ..sort((a, b) => a == '*' ? -1 : (b == '*' ? 1 : 0));
    for (final slug in kunci) {
      final ts = _historyTombstone[slug];
      if (ts == null) continue;
      try {
        if (slug == '*') {
          await cloud.clearHistory(userId);
        } else {
          await cloud.deleteHistoryAnime(userId, slug);
        }
        if (generation != _generation) return galat;
        if (_historyTombstone[slug] == ts) _historyTombstone.remove(slug);
        if (slug == '*') {
          _historyTombstone.removeWhere((_, waktu) => waktu <= ts);
          _historyEpisodeTombstone.removeWhere((_, waktu) => waktu <= ts);
        }
      } catch (e) {
        galat = e;
      }
    }
    for (final slug in _historyEpisodeTombstone.keys.toList()) {
      final ts = _historyEpisodeTombstone[slug];
      if (ts == null) continue;
      try {
        await cloud.deleteHistoryEpisode(userId, slug);
        if (generation != _generation) return galat;
        if (_historyEpisodeTombstone[slug] == ts) {
          _historyEpisodeTombstone.remove(slug);
        }
      } catch (e) {
        galat = e;
      }
    }
    await _persistHistoryDeleted();
    return galat;
  }

  Future<void> _persistCollections() async {
    final id = user?.id;
    if (id == null) return;
    final savedBookmarks = jsonEncode(bookmarks.map(_bookmarkJson).toList());
    final savedHistory = jsonEncode(history.map((a) => a.toJson()).toList());
    await preferences.setString(_key('bookmarks', id), savedBookmarks);
    await preferences.setString(_key('history', id), savedHistory);
  }

  Future<void>? _syncFuture;

  /// Sinkronkan bookmark & riwayat dengan server — dua arah, lokal-dulu.
  /// Panggilan yang tumpang tindih digabung jadi satu jalan.
  /// [lengkapiBookmark] melengkapi data kartu bookmark lama dari detail
  /// (dipakai layar Koleksi, persis `lengkapiBookmark` Kotlin).
  Future<void> sync({bool lengkapiBookmark = false}) async {
    final berjalan = _syncFuture;
    if (berjalan != null) {
      await berjalan;
      if (!lengkapiBookmark) return;
      return sync(lengkapiBookmark: true);
    }
    final current = user;
    if (current == null) return;
    final generation = _generation;
    koleksiSyncing = true;
    notifyListeners();
    final work = _syncKoleksi(
      current,
      generation,
      lengkapiBookmark: lengkapiBookmark,
    );
    _syncFuture = work;
    try {
      await work;
    } finally {
      if (identical(_syncFuture, work)) _syncFuture = null;
      koleksiSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncKoleksi(
    UserProfile current,
    int generation, {
    required bool lengkapiBookmark,
  }) async {
    Object? galat;
    // Antrean perubahan dikirim dulu supaya server tidak mengembalikan
    // yang sudah dihapus. Yang gagal tetap antre/tersaring lokal oleh
    // tombstone dan dicoba lagi sinkron berikutnya.
    galat = await _flushBookmarkPending(current.id, generation);
    if (generation != _generation) return;
    galat ??= await _kirimHapusRiwayat(current.id, generation);
    if (generation != _generation) return;

    // ── bookmark: gabung union lokal ∪ server, bukan menimpa ──────────
    try {
      final remote = await cloud.bookmarks(current.id);
      if (generation != _generation) return;
      final antreHapus = {
        for (final op in _bookmarkPending)
          if (!op.add) op.slug,
      };
      final lokal = <String, Anime>{};
      for (final a in bookmarks) {
        lokal.putIfAbsent(a.slug, () => a);
      }
      final terlihat = <String>{};
      final gabung = <Anime>[];
      for (final r in remote) {
        if (r.slug.isEmpty ||
            antreHapus.contains(r.slug) ||
            !terlihat.add(r.slug)) {
          continue;
        }
        // Salinan lokal yang sudah lengkap menang atas data cloud yang
        // tipis, supaya info kartu tidak hilang tiap sinkron.
        final l = lokal[r.slug];
        gabung.add(l != null && l.synopsis.trim().isNotEmpty ? l : r);
      }
      final lokalSaja = <Anime>[];
      for (final a in bookmarks) {
        if (a.slug.isEmpty ||
            antreHapus.contains(a.slug) ||
            !terlihat.add(a.slug)) {
          continue;
        }
        gabung.add(a);
        lokalSaja.add(a);
      }
      bookmarks = gabung;
      // Operasi antre yang tujuannya sudah tercapai di server gugur:
      // tambah yang sudah ada, hapus yang sudah tidak ada.
      final remoteSlugs = remote.map((a) => a.slug).toSet();
      _bookmarkPending.removeWhere(
        (op) => op.add == remoteSlugs.contains(op.slug),
      );
      await _persistBookmarkPending(current.id);
      await _persistCollections();
      notifyListeners();
      // Yang hanya ada lokal dikirim naik; gagal → tetap antre.
      for (final a in lokalSaja) {
        if (generation != _generation) return;
        if (!isBookmarked(a.slug)) continue;
        try {
          await cloud.bookmark(current.id, a, true);
          _bookmarkPending.removeWhere((op) => op.slug == a.slug && op.add);
        } catch (e) {
          galat ??= e;
          if (!_bookmarkPending.any((op) => op.slug == a.slug)) {
            _enqueueBookmark(a, true);
          }
        }
      }
      await _persistBookmarkPending(current.id);
      if (lengkapiBookmark) await _lengkapiBookmark(generation);
    } catch (e) {
      galat ??= e;
    }
    if (generation != _generation) return;

    // ── riwayat ───────────────────────────────────────────────────────
    try {
      final remoteHistory = await cloud.history(current.id);
      if (generation != _generation) return;
      // Gabung dua arah per episode: updatedAt terbaru menang (seri →
      // lokal, persis Kotlin), tombstone menyaring kedua sisi, entri
      // lokal yang belum ada/lebih baru di server dikirim naik.
      final merged = <String, WatchEntry>{
        for (final h in history)
          if (!_sudahDihapus(h)) h.episodeSlug: h,
      };
      final remoteSlugs = <String>{};
      for (final remote in remoteHistory) {
        if (_sudahDihapus(remote)) continue;
        remoteSlugs.add(remote.episodeSlug);
        final local = merged[remote.episodeSlug];
        if (local == null || remote.updatedAt > local.updatedAt) {
          merged[remote.episodeSlug] = remote;
        }
      }
      for (final local in history) {
        if (_sudahDihapus(local)) continue;
        final remote = remoteHistory
            .where((h) => h.episodeSlug == local.episodeSlug)
            .firstOrNull;
        if (!remoteSlugs.contains(local.episodeSlug) ||
            local.updatedAt > (remote?.updatedAt ?? 0)) {
          try {
            await cloud.progress(current.id, local);
          } catch (_) {
            // Tetap ada lokal; sinkron berikutnya mengirim lagi.
          }
        }
      }
      if (generation != _generation) return;
      // Simpan/hapus yang masuk selagi sinkron berjalan tidak boleh
      // tertimpa hasil gabungan: entri lokal terkini ikut digabung lagi,
      // tombstone terkini menyaring ulang.
      for (final local in history) {
        final ada = merged[local.episodeSlug];
        if (ada == null || local.updatedAt > ada.updatedAt) {
          merged[local.episodeSlug] = local;
        }
      }
      history = merged.values.where((e) => !_sudahDihapus(e)).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      history = history.take(200).toList();
      await _persistCollections();
    } catch (e) {
      galat ??= e;
    }
    if (generation == _generation) {
      syncError = galat == null ? null : friendlyError(galat);
    }
    try {
      final xp = await cloud.fetchXp(current.id);
      if (generation == _generation && xp != null) userXp = xp;
    } catch (_) {}
    notifyListeners();
  }

  /// Lengkapi bookmark yang datanya masih tipis (belum ada sinopsis)
  /// dari detail anime, maks 12 sekali jalan — cermin Kotlin.
  Future<void> _lengkapiBookmark(int generation) async {
    final kurang = bookmarks
        .where((a) => a.synopsis.trim().isEmpty)
        .take(12)
        .toList();
    var berubah = false;
    for (final a in kurang) {
      if (generation != _generation) return;
      AnimeDetail detail;
      try {
        detail = await catalog.detail(a.slug);
      } catch (_) {
        continue;
      }
      if (generation != _generation) return;
      final i = bookmarks.indexWhere((b) => b.slug == a.slug);
      if (i < 0 || bookmarks[i].synopsis.trim().isNotEmpty) continue;
      final d = detail.anime;
      String isi(String lama, String baru) => lama.isNotEmpty ? lama : baru;
      bookmarks = [...bookmarks];
      bookmarks[i] = Anime(
        slug: a.slug,
        title: a.title,
        titleEnglish: isi(a.titleEnglish, d.titleEnglish),
        poster: isi(a.poster, d.poster),
        type: isi(a.type, d.type),
        score: isi(a.score, d.score),
        episode: isi(a.episode, d.episode),
        status: isi(a.status, d.status),
        episodeSlug: isi(a.episodeSlug, d.episodeSlug),
        source: isi(a.source, d.source),
        synopsis: detail.synopsis,
        studio: isi(a.studio, d.studio),
        genres: a.genres.isNotEmpty
            ? a.genres
            : detail.genres.map((g) => g.name).toList(),
        tanggal: isi(a.tanggal, d.tanggal),
        totalEpisodes: isi(a.totalEpisodes, d.totalEpisodes),
      );
      berubah = true;
    }
    if (berubah) {
      await _persistCollections();
      notifyListeners();
    }
  }

  bool isBookmarked(String slug) => bookmarks.any((a) => a.slug == slug);

  /// Tandai/lepas bookmark: lokal berubah **langsung** (UI responsif,
  /// offline tetap jalan), perubahan masuk antrean dan disalin ke
  /// server di belakang. Tidak pernah melempar karena jaringan.
  Future<void> toggleBookmark(Anime anime) async {
    final current = user;
    if (current == null || anime.slug.isEmpty) return;
    final add = !isBookmarked(anime.slug);
    bookmarks = [
      if (add) anime,
      ...bookmarks.where((a) => a.slug != anime.slug),
    ];
    _enqueueBookmark(anime, add);
    await _persistBookmarkPending(current.id);
    await _persistCollections();
    notifyListeners();
    unawaited(_flushBookmarkPending(current.id, _generation));
  }

  /// Entri lanjut-tonton satu anime: episode tertinggi belum selesai
  /// (bukan paling baru dibuka). Cermin `historyFor` Kotlin.
  WatchEntry? resumeFor(String animeSlug) =>
      _lanjutDari(history.where((e) => e.animeSlug == animeSlug).toList());

  WatchEntry? entryFor(String episodeSlug) {
    for (final entry in history) {
      if (entry.episodeSlug == episodeSlug) return entry;
    }
    return null;
  }

  Future<void> _progressQueue = Future<void>.value();
  Future<void> saveProgress(WatchEntry entryBaru) async {
    final current = user;
    final generation = _generation;
    if (current == null || entryBaru.episodeSlug.isEmpty) return;
    // Poster/judul kosong tidak boleh menimpa data yang sudah benar
    // (cermin `saveProgress` Kotlin). Tombstone tidak dicabut: entri
    // baru yang updatedAt-nya melewati waktu hapus tetap sah, entri
    // lama sesama anime tetap tersaring.
    final lama = entryFor(entryBaru.episodeSlug);
    final entry = WatchEntry(
      animeSlug: entryBaru.animeSlug.isEmpty
          ? (lama?.animeSlug ?? '')
          : entryBaru.animeSlug,
      animeTitle: entryBaru.animeTitle.isEmpty
          ? (lama?.animeTitle ?? '')
          : entryBaru.animeTitle,
      episodeSlug: entryBaru.episodeSlug,
      episodeTitle: entryBaru.episodeTitle.isEmpty
          ? (lama?.episodeTitle ?? '')
          : entryBaru.episodeTitle,
      poster: entryBaru.poster.isEmpty
          ? (lama?.poster ?? '')
          : entryBaru.poster,
      positionMs: entryBaru.positionMs,
      durationMs: entryBaru.durationMs,
      updatedAt: entryBaru.updatedAt,
    );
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

  /// Detik tontonan/baca nyata; dikirim ke server saat sesi selesai.
  void recordWatchSeconds(int seconds) {
    if (seconds <= 0 || user == null) return;
    _watchSeconds += seconds;
    _secondsSinceXpPopup += seconds;
  }

  /// Tandai Watch/Reader/mini player/nobar aktif-tidak; begitu pemutar
  /// tertutup total, gain yang menunggu boleh dirayakan.
  void tandaiWatchAktif(bool aktif) {
    _watchAktif = (_watchAktif + (aktif ? 1 : -1)).clamp(0, 99);
    if (!aktif) _cobaTampilPopupXp();
  }

  void tandaiReaderAktif(bool aktif) {
    _readerAktif = (_readerAktif + (aktif ? 1 : -1)).clamp(0, 99);
    if (!aktif) _cobaTampilPopupXp();
  }

  void tandaiMiniTampil(bool tampil) {
    if (_miniTampil == tampil) return;
    _miniTampil = tampil;
    if (!tampil) _cobaTampilPopupXp();
  }

  void tandaiNobarAktif(bool aktif) {
    if (_nobarAktif == aktif) return;
    _nobarAktif = aktif;
    if (!aktif) _cobaTampilPopupXp();
  }

  /// Kirim detik tertunda ke server (di bawah 10 detik tetap tertunda),
  /// akumulasikan gain-nya, lalu tampilkan popup bila syaratnya penuh:
  /// minimal 60 detik sejak popup terakhir DAN (pindah episode ATAU
  /// pemutar tertutup total). Keluar Watch selagi mini player jalan
  /// tidak memicu popup; gain menunggu mini ditutup.
  Future<void> finishWatchSession({
    bool pindahEpisode = false,
    bool pemutarTertutup = false,
  }) async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    if (_watchSeconds >= 10) {
      final seconds = _watchSeconds;
      _watchSeconds = 0;
      try {
        final hasil = await cloud.xpAdd(seconds);
        if (generation != _generation) return;
        if (hasil.total > 0) userXp = hasil.total;
        if (hasil.gained > 0 || hasil.kyrstal > 0) {
          final lama = _gainMenunggu;
          _gainMenunggu = lama == null
              ? hasil
              : XpGain(
                  gained: lama.gained + hasil.gained,
                  total: hasil.total,
                  kyrstal: lama.kyrstal + hasil.kyrstal,
                );
        }
      } catch (_) {
        // Gagal jaringan: detiknya tetap tertunda untuk sesi berikutnya.
        _watchSeconds += seconds;
      }
    }
    _cobaTampilPopupXp(
      paksa: pindahEpisode || pemutarTertutup,
    );
    notifyListeners();
  }

  void _cobaTampilPopupXp({bool paksa = false}) {
    final gain = _gainMenunggu;
    if (gain == null || xpPopup != null) return;
    if (_secondsSinceXpPopup < 60) return;
    if (!paksa && !_pemutarTertutup) return;
    _gainMenunggu = null;
    _secondsSinceXpPopup = 0;
    if (gain.naikLevel) {
      if (!popupLevel && !popupXp) return;
      // Hanya popup_xp: tampil tanpa perayaan naik level.
      xpPopup = gain.salin(rayakanLevel: popupLevel);
    } else if (popupXp) {
      xpPopup = gain;
    }
    // Keduanya mati: tidak ada popup, XP sudah terkirim ke server.
    notifyListeners();
  }

  /// Popup bonus giveaway untuk PEMBERI saat giveaway-nya diklaim:
  /// hanya bila benar-benar naik level, bukan akun owner, dan salah
  /// satu saklar popup hidup. [totalBaru] total XP sesudah bonus.
  void rayakanBonusGift({
    required int gained,
    required int kyrstal,
    required int totalBaru,
  }) {
    if (user == null || user!.isOwner || gained <= 0) return;
    if (!popupLevel && !popupXp) return;
    final gain = XpGain(
      gained: gained,
      total: totalBaru,
      kyrstal: kyrstal,
      dariGift: true,
      rayakanLevel: popupLevel,
    );
    if (!gain.naikLevel) return;
    if (xpPopup == null) {
      xpPopup = gain;
    } else {
      _gainMenunggu = gain;
    }
    notifyListeners();
  }

  void clearXpPopup() {
    if (xpPopup == null) return;
    xpPopup = null;
    notifyListeners();
    // Gain lain yang menunggu (mis. bonus gift) menyusul tampil.
    _cobaTampilPopupXp(paksa: true);
  }

  /* ------------------------------------------------ Popup Unlock Premium ---- */

  String _kunciSudahPopup(String uid) => 'premium_popup_sudah_$uid';
  String _kunciStatusPopup(String uid) => 'premium_popup_status_$uid';
  String _kunciKlaimPopup(String uid) => 'premium_popup_klaim_$uid';

  /// Ada transaksi Premium yang menunggu verifikasi (bukti manual baru
  /// terkirim / pesanan Midtrans dibuat): percepat pemeriksaan popup
  /// seperti `PremiumRayakan.menunggu` Kotlin.
  void tandaiPremiumMenunggu() {
    _premiumMenunggu = true;
    _jadwalPeriksaPremium(const Duration(seconds: 12));
  }

  void _aturPeriksaPremium() {
    _timerPremium?.cancel();
    _timerPremium = null;
    if (user == null) return;
    unawaited(periksaPopupPremium());
  }

  void _jadwalPeriksaPremium(Duration jeda) {
    _timerPremium?.cancel();
    _timerPremium = null;
    if (user == null) return;
    _timerPremium = Timer(jeda, () {
      if (user == null) return;
      if (!appDiDepan) {
        _jadwalPeriksaPremium(const Duration(seconds: 300));
        return;
      }
      unawaited(periksaPopupPremium());
    });
  }

  /// Push gift pribadi masuk saat aplikasi terbuka. Status Premium
  /// sebelum gift dibaca dari profil di memori (belum disegarkan),
  /// lalu pemeriksaan yang memutuskan popup atau tidak.
  Future<void> _tanganiGiftPush(PushPayload p) async {
    final sebelum = user?.isPremium;
    await periksaPopupPremium(
      giftEventId: p.eventId,
      dariNama: p.nama,
      premiumSebelum: sebelum,
    );
    await _segarkanProfil();
  }

  /// Tandai klaim giveaway yang akan/sedang berjalan di perangkat ini
  /// supaya transisi Premium-nya tidak dirayakan sebagai gift.
  /// Penanda persisten: aplikasi mati di tengah klaim pun tetap aman.
  Future<void> tandaiKlaimPremiumMulai() async {
    final uid = user?.id;
    if (uid == null || uid.isEmpty) return;
    await preferences.setInt(
      _kunciKlaimPopup(uid),
      DateTime.now().millisecondsSinceEpoch + 15 * 60 * 1000,
    );
  }

  /// Selesaikan penanda klaim: berhasil → catat status Premium baru
  /// sebagai baseline tanpa popup; gagal → penanda dibuang.
  Future<void> tandaiKlaimPremiumSelesai({required bool berhasil}) async {
    final uid = user?.id;
    if (uid == null || uid.isEmpty) return;
    if (berhasil) await periksaPopupPremium();
    await preferences.remove(_kunciKlaimPopup(uid));
  }

  void tutupPopupPremium() {
    if (premiumPopup == null) return;
    premiumPopup = null;
    notifyListeners();
    // Peristiwa berikutnya (mis. transaksi kedua) dinilai sekarang.
    unawaited(periksaPopupPremium());
  }

  /// Periksa apakah ada perolehan Premium yang harus dirayakan popup:
  /// pembelian disetujui (Midtrans/manual), atau gift dari teman ke
  /// penerima yang belum Premium. Claim dan gift saat sudah Premium
  /// tidak dirayakan. Keputusan murninya di `putuskanPopupPremium`;
  /// di sini hanya ambil data, catat dedup/baseline persisten, dan
  /// jadwalkan pemeriksaan berikutnya (12 detik selama ada transaksi
  /// menunggu, 300 detik selain itu — sama dengan Kotlin).
  Future<void> periksaPopupPremium({
    String giftEventId = '',
    String dariNama = '',
    bool? premiumSebelum,
  }) async {
    final u = user;
    if (u == null || u.id.isEmpty || _periksaPremiumBerjalan) return;
    _periksaPremiumBerjalan = true;
    final generation = _generation;
    try {
      var info = await cloud.premiumInfo();
      if (generation != _generation || user?.id != u.id) return;
      // Pesanan Midtrans menunggu bayar: tanyakan statusnya langsung
      // supaya Premium aktif walau webhook terlambat (Kotlin).
      final tunggu = info.midtransPending;
      if (tunggu != null) {
        try {
          final baru = await cloud.premiumMidtransStatus(tunggu.orderId);
          if (baru.status != 'pending') info = await cloud.premiumInfo();
        } catch (_) {
          // Pemeriksaan berikutnya mencoba lagi.
        }
        if (generation != _generation || user?.id != u.id) return;
      }
      _premiumMenunggu =
          info.pendingRequest != null ||
          info.pending ||
          info.midtransPending != null;

      // Popup sedang tampil: peristiwa lain belum ditandai/dinilai,
      // supaya tidak hilang tertelan (persis Kotlin).
      if (premiumPopup == null) {
        final sekarang = DateTime.now().millisecondsSinceEpoch;
        final sudah =
            (preferences.getStringList(_kunciSudahPopup(u.id)) ??
                    const <String>[])
                .toSet();
        StatusPremiumTerakhir? baseline;
        try {
          final mentah = preferences.getString(_kunciStatusPopup(u.id));
          if (mentah != null) {
            baseline = StatusPremiumTerakhir.fromJson(
              Map<String, dynamic>.from(jsonDecode(mentah) as Map),
            );
          }
        } catch (_) {
          baseline = null;
        }
        // Gift yang push-nya masuk saat aplikasi tertutup tercatat di
        // kotak notifikasi lokal; ambil yang belum diproses.
        var eventId = giftEventId;
        var nama = dariNama;
        var giftPada = 0;
        if (eventId.isEmpty) {
          for (final item in kotakNotifikasi.muat()) {
            if (item.refSlug.isEmpty &&
                item.refId.startsWith('gift:') &&
                !sudah.contains(item.refId)) {
              eventId = item.refId;
              nama = item.fromName;
              giftPada = item.createdAt;
              break;
            }
          }
        }
        final klaimSampai = preferences.getInt(_kunciKlaimPopup(u.id)) ?? 0;
        final hasil = putuskanPopupPremium(
          info: info,
          baseline: baseline,
          sudah: sudah,
          sekarang: sekarang,
          premiumSebelum: premiumSebelum,
          giftEventId: eventId,
          giftPada: giftPada,
          dariNama: nama,
          klaimBaru: klaimSampai > sekarang,
        );
        if (hasil.tandai.isNotEmpty) {
          final gabung = [
            ...sudah,
            ...hasil.tandai.where((k) => !sudah.contains(k)),
          ];
          await preferences.setStringList(
            _kunciSudahPopup(u.id),
            gabung.length > 100 ? gabung.sublist(gabung.length - 100) : gabung,
          );
        }
        await preferences.setString(
          _kunciStatusPopup(u.id),
          jsonEncode(
            StatusPremiumTerakhir(until: info.until, pada: sekarang).toJson(),
          ),
        );
        if (hasil.popup != null && generation == _generation) {
          premiumPopup = hasil.popup;
          notifyListeners();
        }
      }
      // Samakan profil (centang/fitur Premium) begitu status berubah.
      if (info.until != u.premiumUntil) await _segarkanProfil();
    } catch (_) {
      // Offline/gagal sesaat: pemeriksaan berikutnya mencoba lagi,
      // pembayaran dan gift tidak pernah terhalang popup ini.
    } finally {
      _periksaPremiumBerjalan = false;
      _jadwalPeriksaPremium(Duration(seconds: _premiumMenunggu ? 12 : 300));
    }
  }

  Future<void> removeBookmark(Anime anime) async {
    if (!isBookmarked(anime.slug)) return;
    await toggleBookmark(anime);
  }

  /// Hapus riwayat satu judul — semua episodenya (lokal langsung +
  /// tombstone; server menyusul, offline tetap tersaring dan dikirim
  /// ulang saat sinkron). Level/XP tidak berubah: tabel terpisah.
  Future<void> deleteHistoryAnime(String animeSlug) =>
      deleteHistoryAnimes({animeSlug});

  /// Hapus riwayat beberapa judul sekaligus (mode pilih Koleksi):
  /// satu penulisan lokal + satu pengiriman antrean.
  Future<void> deleteHistoryAnimes(Set<String> animeSlugs) async {
    final current = user;
    final generation = _generation;
    final slugs = animeSlugs.where((s) => s.isNotEmpty).toSet();
    if (current == null || slugs.isEmpty) return;
    final sekarang = DateTime.now().millisecondsSinceEpoch;
    history = history.where((h) => !slugs.contains(h.animeSlug)).toList();
    for (final slug in slugs) {
      _historyTombstone[slug] = sekarang;
    }
    await _persistHistoryDeleted();
    await _persistCollections();
    notifyListeners();
    final galat = await _kirimHapusRiwayat(current.id, generation);
    if (galat != null && generation == _generation) {
      syncError = friendlyError(galat);
      notifyListeners();
    }
  }

  /// Hapus satu episode dari riwayat (lokal langsung + tombstone;
  /// server menyusul). Episode lain sesama anime tetap ada.
  Future<void> deleteHistoryEpisode(WatchEntry entry) async {
    final current = user;
    final generation = _generation;
    if (current == null || entry.episodeSlug.isEmpty) return;
    history = history.where((h) => h.episodeSlug != entry.episodeSlug).toList();
    _historyEpisodeTombstone[entry.episodeSlug] =
        DateTime.now().millisecondsSinceEpoch;
    await _persistHistoryDeleted();
    await _persistCollections();
    notifyListeners();
    final galat = await _kirimHapusRiwayat(current.id, generation);
    if (galat != null && generation == _generation) {
      syncError = friendlyError(galat);
      notifyListeners();
    }
  }

  /// Hapus seluruh riwayat tontonan akun (tombstone `*`, persis Kotlin).
  Future<void> clearHistory() async {
    final current = user;
    final generation = _generation;
    if (current == null) return;
    history = [];
    _historyTombstone
      ..clear()
      ..['*'] = DateTime.now().millisecondsSinceEpoch;
    _historyEpisodeTombstone.clear();
    await _persistHistoryDeleted();
    await _persistCollections();
    notifyListeners();
    final galat = await _kirimHapusRiwayat(current.id, generation);
    if (galat != null && generation == _generation) {
      syncError = friendlyError(galat);
      notifyListeners();
    }
  }

  /* ---------------------------------- jeda ganti profil 24 jam (lokal) ---- */
  // Cermin `sisaJedaGanti`/`catatGanti`/`gagalJeda` KyoraRepo.kt: jeda
  // antar-perubahan nama, foto, dan background 1× per 24 jam dicatat di
  // perangkat per akun; pemilik bebas jeda. Server tetap penjaga terakhir.

  static const int _jedaGantiMs = 24 * 60 * 60 * 1000;

  String _kunciJeda(String jenis) =>
      'jeda_ganti_${jenis}_${user?.id ?? 'anon'}';

  /// Sisa jeda (ms) sebelum [jenis] (`nama`, `foto`, `background`) boleh
  /// diganti lagi; 0 = boleh.
  int sisaJedaGanti(String jenis, {int? sekarang}) {
    if (AppConfig.isOwner(user?.email ?? '')) return 0;
    final terakhir = preferences.getInt(_kunciJeda(jenis)) ?? 0;
    if (terakhir <= 0) return 0;
    final sisa =
        terakhir +
        _jedaGantiMs -
        (sekarang ?? DateTime.now().millisecondsSinceEpoch);
    return sisa < 0 ? 0 : sisa;
  }

  Future<void> _catatGanti(String jenis) async {
    if (AppConfig.isOwner(user?.email ?? '')) return;
    await preferences.setInt(
      _kunciJeda(jenis),
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  void _gagalJeda(String jenis, String label) {
    final sisa = sisaJedaGanti(jenis);
    if (sisa <= 0) return;
    final jam = sisa ~/ 3600000;
    final menit = (sisa % 3600000) ~/ 60000;
    final teks = jam > 0
        ? '$jam jam $menit menit'
        : '${menit < 1 ? 1 : menit} menit';
    throw AppFailure(
      '$label hanya bisa diganti 1× per 24 jam. Coba lagi dalam $teks.',
    );
  }

  Future<void> updateAvatar(String url) async {
    final current = user;
    if (current == null) return;
    if (url == current.avatar) return;
    // Foto profil GIF khusus Premium/admin/Developer (`gantiAvatar` Kotlin).
    if (urlGif(url) && !premiumAccess) {
      throw const AppFailure(
        'Foto profil GIF khusus VIP. Buka VIP untuk memasangnya.',
      );
    }
    _gagalJeda('foto', 'Foto profil');
    final updated = await cloud.saveProfile({
      ...current.loginPayload,
      'avatar_url': url,
      'avatar_set': true,
    });
    user = updated;
    await _catatGanti('foto');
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
    // Background khusus Premium/admin/Developer; menghapus banner (URL
    // kosong) tetap boleh (`simpanBackground` Kotlin).
    if (url.isNotEmpty && !premiumAccess) {
      throw const AppFailure(
        'Background profil khusus VIP. Buka VIP untuk memasangnya.',
      );
    }
    // Hanya mengganti gambar/video yang kena jeda; blur/posisi bebas.
    // Akun tanpa hak yang menghapus background lama dikecualikan dari jeda
    // dan tidak memulai jeda baru.
    final gantiMedia = url != current.background;
    final bersihkanTanpaHak = url.isEmpty && !premiumAccess;
    if (gantiMedia && !bersihkanTanpaHak) {
      _gagalJeda('background', 'Background');
    }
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
    if (gantiMedia && !bersihkanTanpaHak) await _catatGanti('background');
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

  /// Pasang/lepas border koleksi gacha sebagai bingkai foto (semua pengguna,
  /// cermin `pasangBorder` KyoraRepo Kotlin). Warna nama (token `nc=`) tetap
  /// terpasang saat ganti border. Mengembalikan kode bingkai baru.
  Future<String> pasangBorderGacha(String id, {List<String>? warnaHex}) async {
    final current = user;
    if (current == null) throw const AppFailure('Belum login');
    final dasar = warnaHex != null && id.isNotEmpty
        ? '$id,w=${warnaHex.join('-')}'
        : id;
    final tokenWarna = current.avatarFrame
        .split(',')
        .map((t) => t.trim())
        .firstWhere((t) => t.startsWith('nc='), orElse: () => '');
    final kode = [dasar, tokenWarna].where((t) => t.isNotEmpty).join(',');
    await cloud.kyrstalPasang(id, warnaHex: warnaHex);
    user = UserProfile.fromJson({...current.data, 'avatar_frame': kode});
    await _storeProfile();
    notifyListeners();
    return kode;
  }

  /// Pasang/lepas warna nama koleksi gacha ([id] kosong = lepas; cermin
  /// `pasangWarnaNama` KyoraRepo Kotlin). Border terpasang tidak berubah.
  /// Mengembalikan kode bingkai baru.
  Future<String> pasangWarnaNamaGacha(String id) async {
    final current = user;
    if (current == null) throw const AppFailure('Belum login');
    final tanpa = current.avatarFrame
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty && !t.startsWith('nc='));
    final kode = [...tanpa, if (id.isNotEmpty) 'nc=$id'].join(',');
    await cloud.kyrstalPasangWarna(id);
    user = UserProfile.fromJson({...current.data, 'avatar_frame': kode});
    await _storeProfile();
    notifyListeners();
    return kode;
  }

  Future<void> setTagStyle(
    String style, {
    bool premium = false,
    bool? sebagaiDev,
  }) async {
    final current = user;
    if (current == null) return;
    await cloud.setTagStyle(style, premium: premium);
    // Developer menyimpan di devTagStyle, Admin di adminTagStyle
    // (`simpanGayaTagDev(style, sebagaiDev)` Kotlin).
    final dev =
        sebagaiDev ??
        (AppConfig.isOwner(current.email) ||
            current.isDeveloper ||
            current.tag.trim().toLowerCase() == 'developer');
    final key = premium
        ? 'premium_tag_style'
        : dev
        ? 'dev_tag_style'
        : 'admin_tag_style';
    user = UserProfile.fromJson({...current.data, key: style});
    await _storeProfile();
    notifyListeners();
  }

  /// Pasang/lepas border koleksi Kyrstal sebagai bingkai foto (semua
  /// pengguna); token warna nama (`nc=`) tetap terpasang (`pasangBorder`
  /// Kotlin). Mengembalikan kode bingkai lengkap yang kini terpasang.
  Future<String> pasangBorder(String id, {List<String>? warnaHex}) async {
    final current = user;
    if (current == null) return '';
    final dasar = warnaHex != null && id.isNotEmpty
        ? '$id,w=${warnaHex.join('-')}'
        : id;
    final tokenWarna = current.avatarFrame
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.startsWith('nc='))
        .firstOrNull;
    final kode = [dasar, ?tokenWarna].where((t) => t.isNotEmpty).join(',');
    await cloud.kyrstalPasang(id, warnaHex: warnaHex);
    user = UserProfile.fromJson({...current.data, 'avatar_frame': kode});
    await _storeProfile();
    notifyListeners();
    return kode;
  }

  /// Pasang/lepas warna nama koleksi ([id] kosong = lepas); border yang
  /// terpasang tidak berubah (`pasangWarnaNama` Kotlin).
  Future<String> pasangWarnaNama(String id) async {
    final current = user;
    if (current == null) return '';
    final tanpa = current.avatarFrame
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty && !t.startsWith('nc='));
    final kode = [...tanpa, if (id.isNotEmpty) 'nc=$id'].join(',');
    await cloud.kyrstalPasangWarna(id);
    user = UserProfile.fromJson({...current.data, 'avatar_frame': kode});
    await _storeProfile();
    notifyListeners();
    return kode;
  }

  Future<void> rename(String name) async {
    final clean = name.trim();
    // `updateUsername` Kotlin: hanya kosong yang ditolak di perangkat;
    // batas 24 karakter dijaga server (dialog membatasi ketikan 24).
    if (clean.isEmpty) {
      throw const AppFailure('Nama tidak boleh kosong');
    }
    if (clean.length > 24) {
      throw const AppFailure('Nama tampilan maksimal 24 karakter');
    }
    final current = user;
    if (current == null) return;
    if (clean == current.name) return;
    _gagalJeda('nama', 'Nama');
    user = await cloud.saveProfile({
      ...current.loginPayload,
      'username': clean,
    });
    await _catatGanti('nama');
    await _storeProfile();
    notifyListeners();
  }

  /// Galat bentuk username sebelum ke server (`TagMention.galatBentuk`
  /// Kotlin); `null` bila bentuknya sah.
  static String? galatBentukHandle(String raw) {
    final h = raw.trim().replaceFirst(RegExp(r'^@'), '').toLowerCase();
    if (h.length < 3) return 'Minimal 3 karakter.';
    if (h.length > 20) return 'Maksimal 20 karakter.';
    if (!RegExp(r'^[a-z0-9]{3,20}$').hasMatch(h)) {
      return 'Hanya huruf biasa (a–z) dan angka. Tanpa simbol, spasi, atau huruf bergaya.';
    }
    return null;
  }

  Future<void> setHandle(String raw) async {
    final mentah = raw.trim().replaceFirst(RegExp(r'^@'), '');
    if (mentah.isEmpty) {
      throw const AppFailure('Username tidak boleh kosong');
    }
    final salah = galatBentukHandle(mentah);
    if (salah != null) throw AppFailure(salah);
    final current = user;
    if (current == null) return;
    final (saved, bolehLagi) = await cloud.saveHandle(
      current.id,
      mentah.toLowerCase(),
    );
    user = UserProfile.fromJson({
      ...current.data,
      'handle': saved,
      'handle_change_available_at': bolehLagi,
    });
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

  Future<void> setAudioPilihan(String value) async {
    await preferences.setString(
      'audio_pilihan',
      value == 'dub' ? 'dub' : 'sub',
    );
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

  static const semuaModeNotif = [
    'anime',
    'donghua',
    'manga',
    'manhwa',
    'manhua',
  ];

  /// Mode yang kabar episode/chapter barunya ingin diterima (bawaan: semua).
  Set<String> get modeNotif =>
      (preferences.getStringList('notif_mode') ?? semuaModeNotif).toSet();

  Future<void> setModeNotif(String mode, bool aktif) async {
    final pilihan = modeNotif;
    aktif ? pilihan.add(mode) : pilihan.remove(mode);
    await preferences.setStringList('notif_mode', pilihan.toList());
    notifyListeners();
    await sinkronNotifikasi();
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
        modes: modeNotif.toList(),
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
          isi: teksPreviewPesan(b.isi),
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
    // Cache akun lama dibuang saat itu juga, bukan menunggu notify di
    // akhir signOut (yang bisa tertahan panggilan jaringan logout).
    _sinkronRuangCache();
    userXp = null;
    xpPopup = null;
    premiumPopup = null;
    _premiumMenunggu = false;
    banInfo = null;
    muteInfo = null;
    availableUpdate = null;
    perluMasukUlang = false;
    _watchSeconds = 0;
    _secondsSinceXpPopup = 0;
    _gainMenunggu = null;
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
    _timerPremium?.cancel();
    _timerPremium = null;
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
    _historyTombstone.clear();
    _historyEpisodeTombstone.clear();
    _bookmarkPending.clear();
    await catalog.clearCache();
    // Catatan unduhan per-akun dipertahankan (berkas milik perangkat,
    // ruangnya terisolasi per akun).
    final unduhan = {
      for (final k in preferences.getKeys())
        if (k.startsWith('downloads:')) k: preferences.getString(k),
    };
    // Catatan popup Premium per akun dipertahankan: transaksi yang
    // sudah dirayakan tidak boleh muncul lagi setelah masuk ulang.
    final popupPremium = {
      for (final k in preferences.getKeys())
        if (k.startsWith('premium_popup_')) k: preferences.get(k),
    };
    await preferences.clear();
    for (final e in unduhan.entries) {
      if (e.value != null) await preferences.setString(e.key, e.value!);
    }
    for (final e in popupPremium.entries) {
      final v = e.value;
      if (v is String) await preferences.setString(e.key, v);
      if (v is int) await preferences.setInt(e.key, v);
      if (v is List<String>) await preferences.setStringList(e.key, v);
    }
    catalog.mode = 'anime';
    englishTitles.value = false;
    remoteConfig = null;
    notifUnread = 0;
    syncError = null;
    masukLagi = true;
    busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timerPresence?.cancel();
    _timerBerkala?.cancel();
    _timerPremium?.cancel();
    _timerRetrySesi?.cancel();
    catalog.dispose();
    cloud.dispose();
    super.dispose();
  }
}
