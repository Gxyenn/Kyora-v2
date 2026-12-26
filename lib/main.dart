import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/download_service.dart';
import 'state/app_state.dart';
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
import 'ui/theme.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/floating_chat.dart';
import 'ui/widgets/mini_player.dart';
import 'ui/widgets/xp_popup.dart';
import 'ui/kyora_icons.dart';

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

enum _EntryGate { splash, onboarding, login, app }

/// Gerbang masuk aplikasi — port `EntryGate` di `MainActivity.kt`.
/// Alur: **splash → syarat & perkenalan → login Google → aplikasi**.
/// Pengguna yang sudah menyetujui syarat dan punya sesi login langsung masuk.
class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  _EntryGate _gate = _EntryGate.splash;
  bool _tiraiSplash = false;
  int _putaranSplash = 0;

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
            prepare: (status) => app.initialize(onStatus: status),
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

  void _maybeBroadcast(AppState app) {
    final b = app.broadcastToShow;
    if (b == null) return;
    final key = b.id.isNotEmpty ? b.id : b.message.hashCode.toString();
    if (_broadcastShown == key) return;
    _broadcastShown = key;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (d) => AlertDialog(
          backgroundColor: K.sheetSurface,
          title: Text(
            b.title.isEmpty ? 'Pengumuman' : b.title,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            b.message,
            style: const TextStyle(color: K.muted, fontSize: 13, height: 1.5),
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(d);
                app.dismissBroadcast();
              },
              child: const Text('Mengerti'),
            ),
          ],
        ),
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
            FloatingChatButton(bottom: reserved + 80),
            if (app.xpPopup != null)
              XpPopupOverlay(gain: app.xpPopup!, onClose: app.clearXpPopup),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _KyoraNavBar(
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

class _KyoraNavBar extends StatelessWidget {
  const _KyoraNavBar({
    required this.selectedIndex,
    required this.onSelect,
    required this.dimens,
  });
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final KyoraDimens dimens;

  static const _tabs = [
    ('Home', KyoraIcons.home),
    ('Explore', KyoraIcons.apps),
    ('Schedule', KyoraIcons.calendarMonth),
    ('Library', KyoraIcons.bookmark),
    ('Profile', KyoraIcons.person),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final radius = dimens.navBarTinggi / 2;
    return Padding(
      padding: EdgeInsets.only(
        left: dimens.navBarPaddingH,
        right: dimens.navBarPaddingH,
        bottom: dimens.navBarPaddingV + bottomInset,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: dimens.navBarMaksLebar.isFinite
                ? dimens.navBarMaksLebar
                : double.infinity,
          ),
          child: Container(
            height: dimens.navBarTinggi,
            decoration: BoxDecoration(
              color: K.sheetSurface,
              borderRadius: BorderRadius.circular(radius),
            ),
            padding: EdgeInsets.symmetric(
              horizontal: dimens.kompak ? 6 : 8,
              vertical: dimens.kompak ? 6 : 8,
            ),
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final selected = i == selectedIndex;
                final tab = _tabs[i];
                return Expanded(
                  flex: selected
                      ? (dimens.navBarBobotAktif * 100).round()
                      : 100,
                  child: Semantics(
                    selected: selected,
                    button: true,
                    label: tab.$1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onSelect(i);
                      },
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : K.motion,
                        curve: Curves.easeOutCubic,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          gradient: selected ? K.primaryBrush : null,
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: K.action.withValues(alpha: .22),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ]
                              : null,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: selected ? 8 : 0,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              tab.$2,
                              size: dimens.navBarIkon,
                              color: selected ? Colors.white : K.muted,
                            ),
                            if (selected) ...[
                              SizedBox(width: dimens.kompak ? 5 : 7),
                              Flexible(
                                child: Text(
                                  tab.$1,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: dimens.navBarLabelSp,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
