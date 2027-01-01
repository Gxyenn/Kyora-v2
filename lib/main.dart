import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/title_pref.dart';
import 'data/download_service.dart';
import 'data/models.dart' show teksPreviewPesan;
import 'data/push_payload.dart';
import 'data/push_service.dart';
import 'state/app_state.dart';
import 'state/kyroom_session.dart';
import 'state/mini_player.dart';
import 'ui/gate_logic.dart';
import 'ui/screens/downloads_screen.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/maintenance_screen.dart';
import 'ui/screens/update_screen.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/explore_screen.dart';
import 'ui/screens/search_screen.dart';
import 'ui/screens/profile_screen.dart';
import 'ui/screens/schedule_screen.dart';
import 'ui/screens/splash_screen.dart';
import 'ui/push_routing.dart';
import 'ui/theme.dart';
import 'ui/widgets/broadcast_offline.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/floating_chat.dart';
import 'ui/widgets/mini_player.dart';
import 'ui/widgets/popup_premium.dart';
import 'ui/widgets/xp_popup.dart';
import 'ui/widgets/kyora_nav_bar.dart';
import 'ui/widgets/kyroom_overlay.dart';
import 'ui/widgets/mode_ringan.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // HP RAM kecil: cache gambar terdekode dibatasi 64MB/300 gambar
  // (bawaan 100MB) supaya poster tidak menendang halaman dari memori.
  PaintingBinding.instance.imageCache
    ..maximumSizeBytes = 64 << 20
    ..maximumSize = 300;
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final preferences = await SharedPreferences.getInstance();
  await DownloadManager.instance.init(preferences);
  await ThemeController.instance.load(preferences);
  final state = AppState(preferences);
  // Unduh komik mengambil isi chapter segar dari katalog saat tugasnya
  // benar-benar jalan (URL gambar bisa kedaluwarsa).
  DownloadManager.instance.pengambilChapter = state.catalog.chapter;
  DownloadManager.instance.katalogBersama = state.catalog;
  try {
    await PushService.instance.init(preferences);
  } catch (_) {
    // Tanpa Firebase app tetap jalan; notifikasi lokal/polling menyusul.
  }
  // Ketukan notifikasi unduhan membuka halaman Unduhan.
  DownloadManager.instance.bukaUnduhan.addListener(() {
    void buka() {
      final ctx = kunciNavigatorKyora.currentContext;
      if (ctx != null && ctx.mounted) {
        unawaited(openPage(ctx, const DownloadsScreen()));
      }
    }

    if (kunciNavigatorKyora.currentContext == null) {
      // Cold start dari notifikasi: navigator belum siap.
      Future<void>.delayed(const Duration(milliseconds: 900), buka);
    } else {
      buka();
    }
  });
  runApp(ChangeNotifierProvider.value(value: state, child: const KyoraApp()));
}

class KyoraApp extends StatelessWidget {
  const KyoraApp({super.key});
  @override
  Widget build(BuildContext context) {
    final reduced = context.select<AppState, bool>((s) => s.reducedMotion);
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Kyora',
        // State restoration persis rememberSaveable Kotlin untuk permukaan
        // yang memang direstorasi (tab shell, gulir tab, tab Library, cari).
        restorationScopeId: 'kyora',
        debugShowCheckedModeBanner: false,
        theme: K.theme,
        navigatorKey: kunciNavigatorKyora,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final width = media.size.width;
          return MediaQuery(
            data: media.copyWith(textScaler: skalaFontAman(media.textScaler)),
            child: ModeRingan(
              aktif: reduced,
              child: KyoraDimensScope(
                dimens: KyoraDimens.hitung(width),
                child: KyoraBackdrop(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1200),
                      // Judul English reaktif: sakelar di Settings langsung
                      // mengubah judul di semua layar (state tetap utuh,
                      // hanya build yang diulang).
                      child: ValueListenableBuilder<bool>(
                        valueListenable: englishTitles,
                        builder: (_, _, anak) => anak!,
                        // Sesi Kyroom global di atas Navigator: room penuh
                        // menutupi semua layar, diperkecil jadi bilah/
                        // mini player yang tetap terlihat di route mana pun.
                        child: XpPopupLapisan(
                          child: MiniPlayerOverlay(
                            child: KyroomOverlay(child: child!),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        home: const _Gate(),
      ),
    );
  }
}

enum _EntryGate { splash, onboarding, login, app }

/// Pekerjaan selama splash, semua dipusatkan dan paralel: pemulihan sesi
/// berjalan bersamaan dengan preload katalog Beranda (ongoing, completed,
/// genre mode awal) ke cache yang sama dengan Beranda,
/// jadi masuk Beranda data sudah siap tanpa request dobel.
///
/// Splash tidak menggantung: preload ditunggu maks. 6 detik; lewat itu
/// tetap masuk Beranda (skeleton) dan request yang sama menyusul mengisi
/// cache — Beranda bergabung ke request berjalan, bukan mengulang.
Future<void> _siapkan(AppState app, void Function(String) status) async {
  status('Memuat update terbaru');
  Future<void> aman(Future<Object?> kerja) async {
    try {
      await kerja;
    } catch (_) {
      // Satu bagian gagal tidak menjatuhkan preload lain; Beranda
      // memuat ulang sendiri bagian itu.
    }
  }

  final preload = Future.wait([
    aman(app.catalog.list('ongoing')),
    aman(app.catalog.list('completed')),
    aman(app.catalog.genres()),
  ]);
  await Future.wait([
    app.initialize(onStatus: status),
    preload.timeout(const Duration(seconds: 6), onTimeout: () => []),
  ]);
}

/// Gerbang masuk aplikasi — port `EntryGate` di `MainActivity.kt`.
/// Alur: **splash → syarat & perkenalan → login Google → aplikasi**.
/// Pengguna yang sudah menyetujui syarat dan punya sesi login langsung masuk.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> with WidgetsBindingObserver {
  _EntryGate _gate = _EntryGate.splash;
  _EntryGate _efektifTerakhir = _EntryGate.splash;
  bool _tiraiSplash = false;
  int _putaranSplash = 0;
  bool _routingPush = false;
  bool _izinDiminta = false;
  bool _evaluasiTerjadwal = false;
  int _revisiModeTerakhir = 0;
  bool _masukLagiDitangani = false;
  GerbangAplikasi? _gerbangTerakhir;

  // Keadaan offline global (semua gate): cek 2 detik, konfirmasi 2x.
  Timer? _timerOffline;
  bool _offline = false;
  bool _pernahOnline = false;
  bool _popupOfflineDitutup = false;
  bool _bannerOfflineDitutup = false;
  int _gagalBeruntun = 0;
  bool _cekOfflineBerjalan = false;
  Route<void>? _rutePopupOffline;
  bool _popupOfflineSedangDitutup = false;

  Timer? _timerBroadcast;
  String? _broadcastTerjadwal;
  bool _dialogPremiumTerbuka = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.targetTertunda.addListener(_cobaRoutingPush);
    halamanLuringAktif.addListener(_jadwalEvaluasi);
    permintaanMuatUlang.addListener(_ulangSplash);
    unawaited(_cekOffline());
  }

  /// Cek santai (15 detik) saat koneksi sehat supaya radio HP bisa tidur;
  /// rapat (2 detik) begitu ada gagal atau sedang offline.
  void _jadwalCekOffline() {
    _timerOffline?.cancel();
    if (!mounted) return;
    final jeda = Duration(seconds: _offline || _gagalBeruntun > 0 ? 2 : 15);
    _timerOffline = Timer(jeda, () {
      if (context.read<AppState>().appDiDepan) {
        unawaited(_cekOffline());
      } else {
        _jadwalCekOffline();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushService.instance.targetTertunda.removeListener(_cobaRoutingPush);
    halamanLuringAktif.removeListener(_jadwalEvaluasi);
    permintaanMuatUlang.removeListener(_ulangSplash);
    _timerOffline?.cancel();
    _timerBroadcast?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final app = context.read<AppState>();
    app.appDiDepan = state == AppLifecycleState.resumed;
    if (app.appDiDepan) {
      unawaited(PushService.instance.izinAktif());
      unawaited(app.segarkanBadgeNotifikasi());
      unawaited(_cekOffline());
      if (app.user != null) {
        // Kembali ke depan: segarkan gerbang tanpa menunggu timer 60 detik.
        unawaited(app.loadRemoteConfig());
        unawaited(app.refreshBanStatus());
        unawaited(app.loadMuteStatus());
        unawaited(app.pastikanSesi());
        unawaited(app.refreshUpdateCepat());
        // Gift/pembayaran yang disetujui saat aplikasi di latar:
        // popup Unlock Premium dinilai begitu kembali ke depan.
        unawaited(app.periksaPopupPremium());
      }
      _cobaRoutingPush();
      _jadwalEvaluasi();
    }
  }

  GerbangAplikasi _keputusan(AppState app) => pilihGerbangAplikasi(
    banned: app.user != null && app.banInfo?.banned == true,
    perluMasukUlang: app.perluMasukUlang,
    maintenance: app.maintenance,
    adaUpdate: app.user != null && app.availableUpdate != null,
  );

  /// Target tap ditahan sampai shell benar-benar tampil.
  void _cobaRoutingPush() {
    if (!mounted || _routingPush) return;
    final target = PushService.instance.targetTertunda.value;
    if (target == null) return;
    final app = context.read<AppState>();
    if (_tiraiSplash ||
        _efektifTerakhir != _EntryGate.app ||
        _keputusan(app) != GerbangAplikasi.shell ||
        app.user == null ||
        _rutePopupOffline != null) {
      return;
    }
    _routingPush = true;
    PushService.instance.targetTertunda.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctx = kunciNavigatorKyora.currentContext;
      if (ctx != null && ctx.mounted) {
        await bukaTujuanPush(ctx, target, app);
      }
      _routingPush = false;
    });
  }

  void _mintaIzinSekali(AppState app) {
    if (_izinDiminta) return;
    _izinDiminta = true;
    Future<void>.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) unawaited(app.mintaIzinNotifikasiSekali());
    });
  }

  void _tentukanTujuan(AppState app) {
    setState(() {
      _tiraiSplash = true;
      if (app.masukLagi || !app.termsAccepted) {
        _gate = _EntryGate.onboarding;
      } else if (app.perluMasukUlang) {
        _gate = _EntryGate.app;
      } else if (app.user == null) {
        _gate = _EntryGate.login;
      } else {
        _gate = _EntryGate.app;
      }
      app.clearMasukLagi();
    });
  }

  Future<void> _cekOffline() async {
    if (_cekOfflineBerjalan) return;
    _cekOfflineBerjalan = true;
    try {
      final ok = await cekKoneksiInternet();
      if (!mounted) return;
      if (ok) {
        _gagalBeruntun = 0;
        _pernahOnline = true;
        if (_offline) {
          setState(() {
            _offline = false;
            _popupOfflineDitutup = false;
            _bannerOfflineDitutup = false;
          });
          koneksiOffline.value = false;
          _tutupPopupOffline();
          _jadwalEvaluasi();
        }
      } else {
        _gagalBeruntun++;
        if (_gagalBeruntun >= 2 && !_offline) {
          setState(() {
            _offline = true;
            _popupOfflineDitutup = false;
            _bannerOfflineDitutup = false;
          });
          koneksiOffline.value = true;
          _jadwalEvaluasi();
        }
      }
    } finally {
      _cekOfflineBerjalan = false;
      _jadwalCekOffline();
    }
  }

  void _tandaiOnline() {
    _gagalBeruntun = 0;
    _pernahOnline = true;
    if (!_offline) return;
    setState(() {
      _offline = false;
      _popupOfflineDitutup = false;
      _bannerOfflineDitutup = false;
    });
    koneksiOffline.value = false;
    _jadwalEvaluasi();
  }

  void _tutupPopupOffline() {
    final rute = _rutePopupOffline;
    if (rute == null || _popupOfflineSedangDitutup) return;
    _popupOfflineSedangDitutup = true;
    kunciNavigatorKyora.currentState?.removeRoute(rute);
  }

  void _tampilkanPopupOffline() {
    final navigator = kunciNavigatorKyora.currentState;
    if (navigator == null) return;
    final bisaUnduhan =
        _efektifTerakhir == _EntryGate.splash ||
        _efektifTerakhir == _EntryGate.app;
    late final Route<void> rute;
    rute = rutePopupOffline(
      context: context,
      saatBuka: !_pernahOnline,
      jumlahSiap: DownloadManager.instance.tasks.where((d) => d.done).length,
      bisaUnduhan: bisaUnduhan,
      onOpenDownloads: () {
        _popupOfflineSedangDitutup = true;
        if (!mounted) return;
        setState(() {
          // Popup ditinggalkan ke Unduhan: banner in-layout mengambil
          // alih di shell, popup tidak muncul lagi episode offline ini.
          _popupOfflineDitutup = true;
          _bannerOfflineDitutup = false;
        });
        final ctx = kunciNavigatorKyora.currentContext;
        if (ctx != null && ctx.mounted) {
          unawaited(openPage(ctx, const DownloadsScreen()));
        }
      },
      onOnline: () {
        _popupOfflineSedangDitutup = true;
        _tandaiOnline();
      },
    );
    _rutePopupOffline = rute;
    _popupOfflineSedangDitutup = false;
    unawaited(
      navigator.push<void>(rute).whenComplete(() {
        if (identical(_rutePopupOffline, rute)) {
          _rutePopupOffline = null;
          _popupOfflineSedangDitutup = false;
        }
        _jadwalEvaluasi();
      }),
    );
  }

  void _ulangSplash({bool bersihkanTema = false}) {
    final app = context.read<AppState>();
    unawaited(MiniPlayerSession.instance.clear(total: true));
    unawaited(KyroomSession.instance.keluarDanTunggu());
    _tutupPopupOffline();
    kunciNavigatorKyora.currentState?.popUntil((r) => r.isFirst);
    if (bersihkanTema) {
      unawaited(ThemeController.instance.load(app.preferences));
    }
    _timerBroadcast?.cancel();
    _broadcastTerjadwal = null;
    setState(() {
      _putaranSplash++;
      _gate = _EntryGate.splash;
      _tiraiSplash = false;
      _gerbangTerakhir = null;
    });
    _jadwalEvaluasi();
  }

  void _jadwalEvaluasi() {
    if (_evaluasiTerjadwal || !mounted) return;
    _evaluasiTerjadwal = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _evaluasiTerjadwal = false;
      if (mounted) _evaluasi();
    });
  }

  void _evaluasi() {
    final app = context.read<AppState>();

    // Ganti mode konten: tutup player + ulang splash (cermin Kotlin).
    // Pengecualian: Pencarian sedang terbuka — popUntil + splash ulang
    // di situ menutup rute Pencarian dan membangun ulang shell, yang
    // terasa seperti crash dan menghilangkan kueri. Layar Pencarian
    // menyesuaikan mode sendiri (riwayat/hasil per mode, kueri tetap);
    // tab shell tetap dibuat ulang lewat ValueKey(contentMode).
    if (app.revisiMode != _revisiModeTerakhir) {
      _revisiModeTerakhir = app.revisiMode;
      if (_gate != _EntryGate.splash && !_tiraiSplash) {
        if (jumlahPencarianTerbuka.value > 0) {
          unawaited(MiniPlayerSession.instance.clear(total: true));
        } else {
          _ulangSplash();
          return;
        }
      }
    }

    // Keluar akun: splash -> onboarding -> login, tema ikut ter-reset.
    if (app.masukLagi && !_masukLagiDitangani) {
      _masukLagiDitangani = true;
      if (_gate != _EntryGate.splash || _tiraiSplash) {
        _ulangSplash(bersihkanTema: true);
        return;
      }
    }
    if (!app.masukLagi) _masukLagiDitangani = false;

    final keputusan = _keputusan(app);
    final diApp = _efektifTerakhir == _EntryGate.app;

    // Gerbang keras yang baru aktif menutup rute di atas shell supaya
    // ban/maintenance/update benar-benar menutupi aplikasi.
    if (diApp &&
        keputusan != GerbangAplikasi.shell &&
        _gerbangTerakhir != keputusan) {
      _tutupPopupOffline();
      kunciNavigatorKyora.currentState?.popUntil((r) => r.isFirst);
      // Overlay Kyroom di atas Navigator: gerbang keras menutup sesinya
      // supaya room tidak menutupi layar ban/maintenance/update.
      unawaited(KyroomSession.instance.keluarDanTunggu());
    }
    _gerbangTerakhir = diApp ? keputusan : null;

    // Popup offline di semua gate kecuali halaman luring.
    if (halamanLuringAktif.value > 0) {
      _tutupPopupOffline();
    } else if (_offline && !_popupOfflineDitutup && _rutePopupOffline == null) {
      _tampilkanPopupOffline();
    }

    final shellAktif =
        diApp && keputusan == GerbangAplikasi.shell && !_tiraiSplash;
    if (shellAktif && app.user != null) {
      _mintaIzinSekali(app);
      _cobaRoutingPush();
    }

    // Popup Unlock Premium: di atas shell (dialog navigator akar,
    // jadi tetap tampil walau pengguna sedang di halaman Premium),
    // sebelum broadcast. Saat popup
    // offline tampil, tunggu sampai ia tertutup.
    final popupPremium = shellAktif && !_offline && _rutePopupOffline == null
        ? app.premiumPopup
        : null;
    if (popupPremium != null) {
      _timerBroadcast?.cancel();
      _broadcastTerjadwal = null;
      if (!_dialogPremiumTerbuka) {
        _dialogPremiumTerbuka = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final ctx = kunciNavigatorKyora.currentContext;
          if (ctx != null && ctx.mounted) {
            await tampilPopupPremium(ctx, popupPremium);
          }
          _dialogPremiumTerbuka = false;
          if (mounted) {
            context.read<AppState>().tutupPopupPremium();
            _jadwalEvaluasi();
          }
        });
      }
      return;
    }

    // Broadcast: hanya shell, hormati delay/show_once/link (dialog).
    final broadcast = shellAktif && !_offline ? app.broadcastToShow : null;
    if (broadcast == null) {
      _timerBroadcast?.cancel();
      _broadcastTerjadwal = null;
      return;
    }
    if (_broadcastTerjadwal == broadcast.fingerprint) return;
    _timerBroadcast?.cancel();
    _broadcastTerjadwal = broadcast.fingerprint;
    _timerBroadcast = Timer(Duration(seconds: broadcast.delaySeconds), () {
      if (!mounted) return;
      final sekarang = context.read<AppState>();
      if (_efektifTerakhir != _EntryGate.app ||
          _keputusan(sekarang) != GerbangAplikasi.shell ||
          _tiraiSplash ||
          _offline ||
          sekarang.broadcastToShow?.fingerprint != broadcast.fingerprint) {
        _broadcastTerjadwal = null;
        _jadwalEvaluasi();
        return;
      }
      unawaited(
        showBroadcastDialog(
          context,
          broadcast,
          onDismiss: () => unawaited(sekarang.dismissBroadcast()),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    // Sesi yang belum pulih tetap di cabang app (layar masuk-ulang);
    // tanpa itu, user kosong berarti login/onboarding.
    final efektif =
        (_gate == _EntryGate.app && app.user == null && !app.perluMasukUlang)
        ? (app.termsAccepted ? _EntryGate.login : _EntryGate.onboarding)
        : (_gate == _EntryGate.login && app.user != null)
        ? _EntryGate.app
        : _gate;
    _efektifTerakhir = efektif;
    _jadwalEvaluasi();

    final keputusan = _keputusan(app);
    final dasar = switch (efektif) {
      _EntryGate.splash => const SizedBox.expand(),
      _EntryGate.onboarding => OnboardingScreen(
        onAccepted: () => setState(() {
          _gate = (app.user == null && !app.perluMasukUlang)
              ? _EntryGate.login
              : _EntryGate.app;
        }),
      ),
      _EntryGate.login => LoginScreen(
        onSignedIn: () => setState(() => _gate = _EntryGate.app),
      ),
      // Urutan gerbang keras hanya di dalam cabang app:
      // Ban > masuk-ulang > Maintenance > Update > Shell.
      _EntryGate.app => switch (keputusan) {
        GerbangAplikasi.ban => const BanScreen(),
        GerbangAplikasi.masukUlang => const PerluMasukUlangScreen(),
        GerbangAplikasi.maintenance => const MaintenanceScreen(),
        GerbangAplikasi.update => UpdateScreen(
          mandatory: true,
          update: app.availableUpdate,
        ),
        GerbangAplikasi.shell => _Shell(
          key: ValueKey('${app.user!.id}-${app.ruangAkun}'),
          tampilBannerOffline:
              _offline && _popupOfflineDitutup && !_bannerOfflineDitutup,
          onTutupBannerOffline: () =>
              setState(() => _bannerOfflineDitutup = true),
        ),
      },
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          child: KeyedSubtree(
            key: ValueKey('${efektif.name}-${keputusan.name}'),
            child: dasar,
          ),
        ),
        if (_gate == _EntryGate.splash || _tiraiSplash)
          SplashScreen(
            key: ValueKey(_putaranSplash),
            prepare: (status) => _siapkan(app, status),
            onFinished: () => _tentukanTujuan(app),
            onSelesai: () => setState(() => _tiraiSplash = false),
          ),
      ],
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell({
    super.key,
    required this.tampilBannerOffline,
    required this.onTutupBannerOffline,
  });
  final bool tampilBannerOffline;
  final VoidCallback onTutupBannerOffline;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> with RestorationMixin {
  // Tab aktif direstorasi (pagerState Kotlin saveable).
  final RestorableInt _tab = RestorableInt(0);
  final Set<int> visited = {0};

  /// Sub-layar Explore dalam tab terbuka: navbar disembunyikan
  /// (Kotlin `gameLayarPenuh` untuk Afinitas/Clan/Game/Kyroom).
  bool _exploreSubLayar = false;

  int get tab => _tab.value;

  @override
  String? get restorationId => 'shell';

  @override
  void restoreState(RestorationBucket? oldBucket, bool initialRestore) {
    registerForRestoration(_tab, 'tab');
    visited.add(_tab.value);
  }

  @override
  void dispose() {
    if (PushService.instance.saatChatMasuk == _tampilChatMasuk) {
      PushService.instance.saatChatMasuk = null;
    }
    _timerChatMasuk?.cancel();
    _kolomBalas.dispose();
    _tab.dispose();
    super.dispose();
  }

  /// Arah perpindahan tab terakhir, untuk geseran tipis transisi tab.
  int _arahTab = 1;

  /// Banner balas cepat pesan pribadi yang masuk saat app di depan.
  PushPayload? _chatMasuk;
  Timer? _timerChatMasuk;
  bool _balasTerbuka = false;
  bool _mengirimBalas = false;
  final _kolomBalas = TextEditingController();

  @override
  void initState() {
    super.initState();
    PushService.instance.saatChatMasuk = _tampilChatMasuk;
  }

  bool _tampilChatMasuk(PushPayload payload) {
    if (!mounted || payload.dari.isEmpty) return false;
    _timerChatMasuk?.cancel();
    setState(() {
      _chatMasuk = payload;
      _balasTerbuka = false;
      _kolomBalas.clear();
    });
    _jadwalTutupChat();
    return true;
  }

  void _jadwalTutupChat() {
    _timerChatMasuk?.cancel();
    _timerChatMasuk = Timer(const Duration(seconds: 7), () {
      if (mounted && !_balasTerbuka) {
        setState(() => _chatMasuk = null);
      }
    });
  }

  void _tutupChatMasuk() {
    _timerChatMasuk?.cancel();
    setState(() {
      _chatMasuk = null;
      _balasTerbuka = false;
      _kolomBalas.clear();
    });
  }

  Future<void> _kirimBalasChat() async {
    final payload = _chatMasuk;
    final teks = _kolomBalas.text.trim();
    if (payload == null || teks.isEmpty || _mengirimBalas) return;
    setState(() => _mengirimBalas = true);
    try {
      await context.read<AppState>().cloud.sendDirectMessage(
        payload.dari,
        teks,
      );
      if (!mounted) return;
      _tutupChatMasuk();
      message(context, 'Balasan terkirim');
    } catch (e) {
      // Gagal: banner tetap terbuka supaya teks tidak hilang.
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => _mengirimBalas = false);
    }
  }

  Widget _bannerChatMasuk(PushPayload payload) {
    final nama = payload.nama.isEmpty ? 'Pesan baru' : payload.nama;
    return Material(
      color: K.elevated,
      borderRadius: BorderRadius.circular(20),
      elevation: 8,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: K.surface,
                  backgroundImage: payload.avatar.startsWith('http')
                      ? NetworkImage(payload.avatar)
                      : null,
                  child: payload.avatar.startsWith('http')
                      ? null
                      : Text(
                          nama.characters.first.toUpperCase(),
                          style: const TextStyle(
                            color: K.text,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      _tutupChatMasuk();
                      bukaTujuanPush(
                        context,
                        payload,
                        context.read<AppState>(),
                      );
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.text,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          teksPreviewPesan(payload.body),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!_balasTerbuka)
                  TextButton(
                    onPressed: () {
                      _timerChatMasuk?.cancel();
                      setState(() => _balasTerbuka = true);
                    },
                    child: const Text(
                      'Balas',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: _tutupChatMasuk,
                  icon: const Icon(Icons.close, size: 18, color: K.muted),
                ),
              ],
            ),
            if (_balasTerbuka) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _kolomBalas,
                      autofocus: true,
                      maxLines: 3,
                      minLines: 1,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _kirimBalasChat(),
                      style: const TextStyle(color: K.text, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Balas $nama…',
                        hintStyle: const TextStyle(color: K.muted),
                        filled: true,
                        fillColor: K.input,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Kirim balasan',
                    onPressed: _mengirimBalas ? null : _kirimBalasChat,
                    icon: _mengirimBalas
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.send, color: K.accent, size: 20),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void select(int value) => setState(() {
    if (value != _tab.value) _arahTab = value > _tab.value ? 1 : -1;
    _tab.value = value;
    visited.add(value);
  });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final dimens = KyoraDimensScope.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final navbarSembunyi = tab == 1 && _exploreSubLayar;
    // Navbar sembunyi: ruang bawah aman saja (ruangBawahAman Kotlin),
    // tanpa menyisakan ruang kosong untuk navbar.
    final reserved = navbarSembunyi
        ? bottomInset + 14
        : dimens.navBarTinggi + dimens.navBarPaddingV * 2 + bottomInset + 14;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Banner offline in-layout: mendorong konten turun, tampil
            // setelah popup offline ditinggalkan ke Unduhan.
            if (widget.tampilBannerOffline)
              OfflineBanner(
                jumlahSiap: DownloadManager.instance.tasks
                    .where((d) => d.status == 'done')
                    .length,
                onOpenDownloads: () =>
                    openPage(context, const DownloadsScreen()),
                onDismiss: widget.onTutupBannerOffline,
              ),
            Expanded(
              child: Stack(
                children: [
                  // Konten lewat di bawah navbar (melayang, seperti Kotlin). Ruang gulir
                  // bawah diteruskan lewat MediaQuery ke tiap tab.
                  MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      padding: MediaQuery.paddingOf(
                        context,
                      ).copyWith(top: 0, bottom: reserved),
                    ),
                    child: IndexedStack(
                      key: ValueKey(app.contentMode),
                      index: tab,
                      children: [
                        TabMasukHalus(
                          aktif: tab == 0,
                          arah: _arahTab,
                          child: TickerMode(
                            enabled: tab == 0,
                            child: HomeScreen(
                              onSearch: () => openPage(
                                context,
                                const KyoraBackdrop(
                                  child: Scaffold(
                                    body: SafeArea(child: SearchScreen()),
                                  ),
                                ),
                              ),
                              onProfile: () => select(4),
                            ),
                          ),
                        ),
                        visited.contains(1)
                            ? TabMasukHalus(
                                aktif: tab == 1,
                                penuh: true,
                                arah: _arahTab,
                                child: TickerMode(
                                  enabled: tab == 1,
                                  child: ExploreScreen(
                                    onSubLayar: (sub) {
                                      if (mounted && sub != _exploreSubLayar) {
                                        setState(() => _exploreSubLayar = sub);
                                      }
                                    },
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                        visited.contains(2)
                            ? TabMasukHalus(
                                aktif: tab == 2,
                                arah: _arahTab,
                                child: TickerMode(
                                  enabled: tab == 2,
                                  child: const ScheduleScreen(),
                                ),
                              )
                            : const SizedBox.shrink(),
                        visited.contains(3)
                            ? TabMasukHalus(
                                aktif: tab == 3,
                                arah: _arahTab,
                                child: TickerMode(
                                  enabled: tab == 3,
                                  child: const CollectionScreen(embedded: true),
                                ),
                              )
                            : const SizedBox.shrink(),
                        visited.contains(4)
                            ? TabMasukHalus(
                                aktif: tab == 4,
                                arah: _arahTab,
                                child: TickerMode(
                                  enabled: tab == 4,
                                  child: const ProfileScreen(),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ],
                    ),
                  ),
                  // Clearance popup dinamis: ruang navbar + mini player
                  // hanya bila mini benar-benar tampil (beserta
                  // geserannya), bukan tambahan tetap.
                  ListenableBuilder(
                    listenable: MiniPlayerSession.instance,
                    builder: (_, _) {
                      final mini = MiniPlayerSession.instance;
                      return FloatingChatButton(
                        bottom: reserved,
                        miniTampil: mini.visible && mini.controller != null,
                        geserMini: mini.geser,
                      );
                    },
                  ),
                  if (_chatMasuk != null)
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 8,
                      child: _bannerChatMasuk(_chatMasuk!),
                    ),
                  if (!navbarSembunyi)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: KyoraNavBar(
                        selectedIndex: tab,
                        onSelect: select,
                        dimens: dimens,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
