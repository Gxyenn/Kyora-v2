import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state/app_state.dart';
import 'ui/screens/home_screen.dart';
import 'ui/screens/login_screen.dart';
import 'ui/screens/profile_screen.dart';
import 'ui/screens/search_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: K.sheetSurface,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final preferences = await SharedPreferences.getInstance();
  await ThemeController.instance.load(preferences);
  final state = AppState(preferences);
  runApp(ChangeNotifierProvider.value(value: state, child: const KyoraApp()));
  unawaited(state.initialize());
}

class KyoraApp extends StatelessWidget {
  const KyoraApp({super.key});
  @override
  Widget build(BuildContext context) {
    final reduced = context.select<AppState, bool>((s) => s.reducedMotion);
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'Kyora v2',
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

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.booting) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Brand(),
              SizedBox(height: 28),
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ],
          ),
        ),
      );
    }
    if (app.user == null) return const LoginScreen();
    return _Shell(key: ValueKey(app.user!.id));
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
  void select(int value) => setState(() {
    tab = value;
    visited.add(value);
  });

  @override
  Widget build(BuildContext context) {
    final dimens = KyoraDimensScope.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final reserved =
        dimens.navBarTinggi + dimens.navBarPaddingV * 2 + bottomInset + 14;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: reserved),
              child: IndexedStack(
                index: tab,
                children: [
                  TickerMode(
                    enabled: tab == 0,
                    child: HomeScreen(
                      onSearch: () => select(1),
                      onProfile: () => select(4),
                    ),
                  ),
                  visited.contains(1)
                      ? TickerMode(
                          enabled: tab == 1,
                          child: const SearchScreen(),
                        )
                      : const SizedBox.shrink(),
                  visited.contains(2)
                      ? TickerMode(
                          enabled: tab == 2,
                          child: const _PlaceholderTab(
                            icon: Icons.calendar_month_rounded,
                            title: 'Jadwal',
                            description:
                                'Jadwal rilis mingguan belum tersedia di versi Flutter.',
                          ),
                        )
                      : const SizedBox.shrink(),
                  visited.contains(3)
                      ? TickerMode(
                          enabled: tab == 3,
                          child: const _PlaceholderTab(
                            icon: Icons.bookmark_rounded,
                            title: 'Koleksi',
                            description:
                                'Gunakan tab Profil untuk membuka bookmark dan riwayat.',
                          ),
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
    ('Beranda', Icons.home_rounded),
    ('Jelajahi', Icons.grid_view_rounded),
    ('Jadwal', Icons.calendar_month_rounded),
    ('Koleksi', Icons.bookmark_rounded),
    ('Profil', Icons.person_rounded),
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
                      onTap: () => onSelect(i),
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : K.motion,
                        curve: Curves.easeOutCubic,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          gradient: selected ? K.primaryBrush : null,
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

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final pad = KyoraDimensScope.of(context).paddingLayar;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 24, pad, 24),
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        Text(description, style: const TextStyle(color: K.muted)),
        const SizedBox(height: 120),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: Color(0x0DFFFFFF),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: K.accent),
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'Fitur ini belum tersedia di versi Flutter.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
