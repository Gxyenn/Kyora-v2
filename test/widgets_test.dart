import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/home_screen.dart';
import 'package:kyora/ui/screens/login_screen.dart';
import 'package:kyora/ui/screens/onboarding_screen.dart';
import 'package:kyora/ui/screens/profile_screen.dart';
import 'package:kyora/ui/screens/search_screen.dart';
import 'package:kyora/ui/screens/splash_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_ticker.dart';
import 'package:kyora/ui/widgets/kyora_logo.dart';
import 'package:kyora/ui/widgets/kyora_nav_bar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kyora/ui/kyora_icons.dart';

class FixtureCatalog extends CatalogApi {
  FixtureCatalog(super.preferences);
  @override
  Future<List<Genre>> genres({String? mode}) async => [
    const Genre('Action', 'action'),
  ];
  @override
  Future<CatalogPage> list(
    String actionIn, {
    int page = 1,
    String? query,
    bool refresh = false,
    String? mode,
    String? orderby,
  }) async => CatalogPage.fromJson({
    'data': [
      {'slug': 'fixture', 'title': 'Anime untuk pengujian', 'episode': '1'},
    ],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  final capture = GlobalKey();
  setUpAll(() async {
    final loader = FontLoader('PlusJakartaSans');
    for (final weight in [
      'regular',
      'medium',
      'semibold',
      'bold',
      'extrabold',
    ]) {
      loader.addFont(rootBundle.load('assets/fonts/plus_jakarta_$weight.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    final kyoraIcons = FontLoader('KyoraIcons')
      ..addFont(rootBundle.load('assets/fonts/kyora_icons.ttf'));
    await kyoraIcons.load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    app = AppState(prefs, catalog: FixtureCatalog(prefs));
    await app.setReducedMotion(true);
  });
  tearDown(() => app.dispose());

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
    bool disableAnimations = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(size.width),
              child: disableAnimations ? KyoraBackdrop(child: inner!) : inner!,
            ),
          ),
          home: RepaintBoundary(key: capture, child: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> screenshot(String name) async {
    if (Platform.environment['UPDATE_SCREENSHOTS'] != '1') return;
    final boundary =
        capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final target = File('docs/screenshots/$name.png');
    await target.parent.create(recursive: true);
    await target.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  }

  testWidgets('splash shows monogram and completes fade-out gate cleanly', (
    tester,
  ) async {
    var finished = false;
    var selesai = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: K.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: SplashScreen(
          healthCheck: () async => true,
          onFinished: () => finished = true,
          onSelesai: () => selesai = true,
        ),
      ),
    );
    expect(find.byType(KyoraMark), findsOneWidget);
    expect(find.text('Kyora'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3500));
    expect(finished, true);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(selesai, true);
    expect(tester.takeException(), null);
  });

  testWidgets(
    'onboarding policy acceptance transitions through 3-step intro pager',
    (tester) async {
      var accepted = false;
      await mount(tester, OnboardingScreen(onAccepted: () => accepted = true));
      expect(find.text('Konten aman & privasi'), findsOneWidget);
      await tester.tap(find.text('Setuju'));
      await tester.pumpAndSettle();
      expect(app.termsAccepted, true);
      expect(find.text('Tonton tanpa gangguan'), findsOneWidget);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      expect(find.text('Koleksimu aman'), findsOneWidget);
      await tester.tap(find.text('Mulai'));
      await tester.pumpAndSettle();
      expect(accepted, true);
      expect(tester.takeException(), null);
    },
  );

  testWidgets('login displays Kyora monogram card and Google button', (
    tester,
  ) async {
    await mount(tester, const LoginScreen());
    expect(find.byType(KyoraMascotCard), findsOneWidget);
    expect(find.text('Masuk ke Kyora'), findsOneWidget);
    expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
    await tester.runAsync(() => screenshot('login-mobile'));
    expect(tester.takeException(), null);
  });

  for (final size in [
    const Size(320, 720),
    const Size(768, 1024),
    const Size(1280, 900),
  ]) {
    testWidgets('login remains scrollable without layout overflow at $size', (
      tester,
    ) async {
      await mount(tester, const LoginScreen(), size: size);
      await tester.ensureVisible(find.byType(GoogleSignInButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), null);
    });
  }

  testWidgets(
    'search field loads single-row result cards and records recent search',
    (tester) async {
      await mount(tester, const Scaffold(body: SearchScreen()));
      await tester.enterText(find.byType(TextField), 'test');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Anime untuk pengujian'), findsOneWidget);
      expect(find.text('Hasil untuk “test”'), findsOneWidget);
      expect(tester.takeException(), null);
      await tester.runAsync(() => screenshot('search-mobile-test-fixture'));
    },
  );

  testWidgets('home independently displays feed sections without overflow', (
    tester,
  ) async {
    app.user = UserProfile.fromJson({'id': 'test-user', 'name': 'Nakama Uji'});
    await mount(
      tester,
      Scaffold(
        body: HomeScreen(onSearch: () {}, onProfile: () {}),
      ),
    );
    expect(find.text('Nakama Uji'), findsOneWidget);
    expect(find.text('Cari anime, genre, atau judul…'), findsOneWidget);
    expect(find.text('Update Terbaru'), findsOneWidget);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('home sections render at 320dp without overflow', (tester) async {
    app.user = UserProfile.fromJson({'id': 'test-user', 'name': 'Nakama Uji'});
    await mount(
      tester,
      Scaffold(
        body: HomeScreen(onSearch: () {}, onProfile: () {}),
      ),
      size: const Size(320, 720),
    );
    expect(find.text('Genre'), findsOneWidget);
    expect(find.text('All Genres'), findsOneWidget);
    expect(find.text('Update Terbaru'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Selesai Tayang'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Selesai Tayang'), findsOneWidget);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('home pilot C: skala seksi/chip, hero di atas chat, premium '
      'tenang', (tester) async {
    app.user = UserProfile.fromJson({'id': 'test-user', 'name': 'Nakama Uji'});
    await mount(
      tester,
      Scaffold(
        body: HomeScreen(onSearch: () {}, onProfile: () {}),
      ),
    );
    // Judul seksi satu skala: 16 ExtraBold.
    final gayaGenre = tester.widget<Text>(find.text('Genre')).style!;
    expect(gayaGenre.fontSize, 16);
    expect(gayaGenre.fontWeight, FontWeight.w800);
    // Chip genre satu tinggi tetap 34.
    final chip = find.ancestor(
      of: find.text('All Genres'),
      matching: find.byType(SizedBox),
    );
    expect(tester.getSize(chip.first).height, 34);
    // Hierarki: hero anime di atas kartu chat terakhir yang ringkas (60).
    expect(
      tester.getTopLeft(find.text('Anime untuk pengujian').first).dy,
      lessThan(tester.getTopLeft(find.byType(ChatTicker)).dy),
    );
    expect(tester.getSize(find.byType(ChatTicker)).height, 60);
    // Banner Premium satu pesan satu aksi, tanpa deretan chip benefit.
    expect(find.text('Kyora Premium'), findsOneWidget);
    expect(find.text('Beli'), findsOneWidget);
    expect(find.text('3x XP'), findsNothing);
    expect(tester.takeException(), null);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('profile hides admin verification from members', (tester) async {
    app.user = UserProfile.fromJson({
      'id': 'test-user',
      'name': 'Nakama',
      'email': 'test@example.test',
    });
    await mount(
      tester,
      Scaffold(
        backgroundColor: K.background,
        body: const ProfileScreen(),
        bottomNavigationBar: KyoraNavBar(
          selectedIndex: 4,
          onSelect: (_) {},
          dimens: KyoraDimens.hitung(390),
        ),
      ),
    );
    expect(find.byIcon(KyoraIcons.verified), findsNothing);
    expect(find.text('0'), findsNWidgets(3));
    expect(find.text('Atur @username'), findsOneWidget);
    expect(find.text('Aktivitas'), findsOneWidget);
    expect(find.text('Menu'), findsNothing);
    for (final label in [
      'Afinitas',
      'Clan',
      'Kyrstal',
      'Kyroom',
      'Premium',
      'Unduhan offline',
      'Leaderboard',
      'Panel Admin',
      'Panel Transaksi',
    ]) {
      expect(find.text(label), findsNothing);
    }
    expect(tester.takeException(), null);
    await tester.runAsync(() => screenshot('profile-mobile-test-account'));
  });

  testWidgets('floating navbar has no border and marks only the active tab', (
    tester,
  ) async {
    const size = Size(320, 720);
    const bottomInset = 24.0;
    tester.view.padding = const FakeViewPadding(bottom: bottomInset);
    addTearDown(tester.view.resetPadding);
    final dimens = KyoraDimens.hitung(size.width);
    var selected = 0;
    await mount(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Scaffold(
          bottomNavigationBar: KyoraNavBar(
            selectedIndex: selected,
            onSelect: (i) => setState(() => selected = i),
            dimens: dimens,
          ),
        ),
      ),
      size: size,
      disableAnimations: false,
    );

    // Material terluar adalah dock; tiap tab punya Material sendiri.
    final dockFinder = find
        .descendant(
          of: find.byType(KyoraNavBar),
          matching: find.byType(Material),
        )
        .first;
    final dock = tester.widget<Material>(dockFinder);
    final rect = tester.getRect(dockFinder);
    expect(dock.shape, isNull);
    expect(dock.color, K.sheetSurface);
    expect(dock.borderRadius, BorderRadius.circular(26));
    expect(rect.left, dimens.navBarPaddingH);
    expect(size.width - rect.right, dimens.navBarPaddingH);
    expect(size.height - rect.bottom, bottomInset + dimens.navBarPaddingV);

    const tabs = [
      ('Home', KyoraIcons.home),
      ('Explore', KyoraIcons.apps),
      ('Schedule', KyoraIcons.calendarMonth),
      ('Library', KyoraIcons.bookmark),
      ('Profile', KyoraIcons.person),
    ];
    for (var i = 0; i < tabs.length; i++) {
      await tester.tap(find.bySemanticsLabel(tabs[i].$1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();
      expect(selected, i);
      for (var j = 0; j < tabs.length; j++) {
        final (label, icon) = tabs[j];
        expect(find.text(label), findsNothing);
        expect(find.byIcon(icon), findsOneWidget);
      }
    }
    expect(tester.takeException(), null);
  });
}
