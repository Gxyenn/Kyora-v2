import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/download_service.dart';
import 'data/push_service.dart';
import 'state/app_state.dart';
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
import 'ui/widgets/xp_popup.dart';
import 'ui/widgets/kyora_nav_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  try {
    await PushService.instance.init(preferences);
  } catch (_) {
    // Tanpa Firebase app tetap jalan; notifikasi lokal/polling menyusul.
  }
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
        debugShowCheckedModeBanner: false,
        theme: K.theme,
        navigatorKey: kunciNavigatorKyora,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final width = media.size.width;
          return MediaQuery(
            data: media.copyWith(
              disableAnimations:
                  reduced || MediaQuery.disableAnimationsOf(context),
              textScaler: skalaFontAman(media.textScaler),
            ),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(width),
              child: KyoraBackdrop(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: child!,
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

final kunciNavigatorKyora = GlobalKey<NavigatorState>();

enum _EntryGate { splash, onboarding, login, app }

/// Pekerjaan selama splash: sesi dulu, lalu isi Beranda dipanaskan ke cache
/// (hanya halaman pertama) supaya Beranda langsung terisi.
Future<void> _siapkan(AppState app, void Function(String) status) async {
  await app.initialize(onStatus: status);
  status('Memuat update terbaru');
  try {
    await Future.wait<Object>([
      app.catalog.list('ongoing'),
      app.catalog.list('completed'),
      app.catalog.genres(),
    ]).timeout(const Duration(seconds: 8));
  } catch (_) {
    // Beranda memuat ulang sendiri bila gagal atau kelamaan.
  }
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
  bool _tiraiSplash = false;
  int _putaranSplash = 0;
  bool _routingPush = false;
  bool _izinDiminta = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PushService.instance.targetTertunda.addListener(_cobaRoutingPush);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    PushService.instance.targetTertunda.removeListener(_cobaRoutingPush);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final app = context.read<AppState>();
    app.appDiDepan = state == AppLifecycleState.resumed;
    if (app.appDiDepan) {
      unawaited(PushService.instance.izinAktif());
      unawaited(app.segarkanBadgeNotifikasi());
      _cobaRoutingPush();
    }
  }

  /// Target tap ditahan sampai gate app siap (login/maintenance/ban lewat).
  void _cobaRoutingPush() {
    if (!mounted || _routingPush) return;
    final target = PushService.instance.targetTertunda.value;
    if (target == null) return;
    final app = context.read<AppState>();
    if (_tiraiSplash ||
        _gate != _EntryGate.app ||
        app.user == null ||
        app.maintenance ||
        app.banInfo?.banned == true ||
        app.availableUpdate?.mandatory == true) {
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
      } else if (app.user == null) {
        _gate = _EntryGate.login;
      } else {
        _gate = _EntryGate.app;
      }
      app.clearMasukLagi();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    // Keluar dari akun memutar ulang seluruh alur pembuka: splash → kebijakan → login.
    if (app.masukLagi && _gate != _EntryGate.splash && !_tiraiSplash) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _putaranSplash++;
          _gate = _EntryGate.splash;
        });
      });
    }

    // Bila sesi kedaluwarsa saat sudah berada di aplikasi, arahkan ke login.
    final efektif = (_gate == _EntryGate.app && app.user == null)
        ? (app.termsAccepted ? _EntryGate.login : _EntryGate.onboarding)
        : (_gate == _EntryGate.login && app.user != null)
        ? _EntryGate.app
        : _gate;

    if (efektif == _EntryGate.app && app.user != null) {
      _mintaIzinSekali(app);
      WidgetsBinding.instance.addPostFrameCallback((_) => _cobaRoutingPush());
    }
    final dasar = switch (efektif) {
      _EntryGate.splash => const SizedBox.expand(),
      _EntryGate.onboarding => OnboardingScreen(
        onAccepted: () => setState(() {
          _gate = app.user == null ? _EntryGate.login : _EntryGate.app;
        }),
      ),
      _EntryGate.login => LoginScreen(
        onSignedIn: () => setState(() => _gate = _EntryGate.app),
      ),
      _EntryGate.app => _Shell(key: ValueKey(app.user!.id)),
    };
    final tujuan = app.maintenance
        ? const MaintenanceScreen()
        : (app.user != null && app.banInfo?.banned == true)
        ? const BanScreen()
        : (app.user != null && app.availableUpdate?.mandatory == true)
        ? UpdateScreen(mandatory: true, update: app.availableUpdate)
        : dasar;

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          child: KeyedSubtree(key: ValueKey(efektif), child: tujuan),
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
  const _Shell({super.key});
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int tab = 0;
  final Set<int> visited = {0};
  String _broadcastShown = '';
  bool _offline = false, _offlineDismissed = false;
  Timer? _netTimer;

  @override
  void initState() {
    super.initState();
    _cekNet();
    _netTimer = Timer.periodic(const Duration(seconds: 20), (_) => _cekNet());
  }

  @override
  void dispose() {
    _netTimer?.cancel();
    super.dispose();
  }

  Future<void> _cekNet() async {
    final ok = await cekKoneksiInternet();
    if (!mounted) return;
    if (ok && _offline) {
      setState(() {
        _offline = false;
        _offlineDismissed = false;
      });
    } else if (!ok && !_offline) {
      setState(() => _offline = true);
    }
  }

  void _maybeBroadcast(AppState app) {
    final b = app.broadcastToShow;
    if (b == null) return;
    final key = b.id.isNotEmpty ? b.id : b.message.hashCode.toString();
    if (_broadcastShown == key) return;
    _broadcastShown = key;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showBroadcastDialog(
        context,
        b,
        onDismiss: () => app.dismissBroadcast(),
      );
    });
  }

  void select(int value) => setState(() {
    tab = value;
    visited.add(value);
  });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    _maybeBroadcast(app);
    final dimens = KyoraDimensScope.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reserved =
        dimens.navBarTinggi + dimens.navBarPaddingV * 2 + bottomInset + 14;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // Konten lewat di bawah navbar (melayang, seperti Kotlin). Ruang gulir
            // bawah diteruskan lewat MediaQuery ke tiap tab.
            MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: MediaQuery.paddingOf(
                  context,
                ).copyWith(bottom: reserved),
              ),
              child: IndexedStack(
                key: ValueKey(app.contentMode),
                index: tab,
                children: [
                  TickerMode(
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
                  visited.contains(1)
                      ? TickerMode(
                          enabled: tab == 1,
                          child: const ExploreScreen(),
                        )
                      : const SizedBox.shrink(),
                  visited.contains(2)
                      ? TickerMode(
                          enabled: tab == 2,
                          child: const ScheduleScreen(),
                        )
                      : const SizedBox.shrink(),
                  visited.contains(3)
                      ? TickerMode(
                          enabled: tab == 3,
                          child: const CollectionScreen(embedded: true),
                        )
                      : const SizedBox.shrink(),
                  visited.contains(4)
                      ? TickerMode(
                          enabled: tab == 4,
                          child: const ProfileScreen(),
                        )
                      : const SizedBox.shrink(),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom:
                  dimens.navBarTinggi +
                  dimens.navBarPaddingV * 2 +
                  bottomInset +
                  14,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: const MiniPlayerBar(),
                ),
              ),
            ),
            if (_offline && !_offlineDismissed)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: OfflineBanner(
                  jumlahSiap: DownloadManager.instance.tasks
                      .where((d) => d.status == 'done')
                      .length,
                  onOpenDownloads: () =>
                      openPage(context, const DownloadsScreen()),
                  onDismiss: () => setState(() => _offlineDismissed = true),
                ),
              ),
            FloatingChatButton(bottom: reserved + 80),
            if (app.xpPopup != null)
              XpPopupOverlay(gain: app.xpPopup!, onClose: app.clearXpPopup),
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
    );
  }
}
