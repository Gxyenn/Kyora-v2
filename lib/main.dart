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
      systemNavigationBarColor: K.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  final preferences = await SharedPreferences.getInstance();
  final state = AppState(preferences);
  runApp(ChangeNotifierProvider.value(value: state, child: const KyoraApp()));
  unawaited(state.initialize());
}

class KyoraApp extends StatelessWidget {
  const KyoraApp({super.key});
  @override
  Widget build(BuildContext context) {
    final reduced = context.select<AppState, bool>((s) => s.reducedMotion);
    return MaterialApp(
      title: 'Kyora v2',
      debugShowCheckedModeBanner: false,
      theme: K.theme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced || MediaQuery.disableAnimationsOf(context),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: child!,
          ),
        ),
      ),
      home: const _Gate(),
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
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: IndexedStack(
        index: tab,
        children: [
          TickerMode(
            enabled: tab == 0,
            child: HomeScreen(
              onSearch: () => select(1),
              onProfile: () => select(2),
            ),
          ),
          visited.contains(1)
              ? TickerMode(enabled: tab == 1, child: const SearchScreen())
              : const SizedBox.shrink(),
          visited.contains(2) ? const ProfileScreen() : const SizedBox.shrink(),
        ],
      ),
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: K.border, width: .5)),
      ),
      child: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: select,
        height: 72,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.manage_search_rounded),
            label: 'Jelajah',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    ),
  );
}
