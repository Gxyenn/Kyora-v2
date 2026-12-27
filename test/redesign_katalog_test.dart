import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/browse_screen.dart';
import 'package:kyora/ui/screens/detail_screen.dart';
import 'package:kyora/ui/screens/explore_screen.dart';
import 'package:kyora/ui/screens/home_screen.dart';
import 'package:kyora/ui/screens/schedule_screen.dart';
import 'package:kyora/ui/screens/search_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Redesign katalog ui-konsisten: ukuran hero/promo/chip/poster/baris
/// persis skill §4/§7 dan layar utama aman 320dp font 200%.
class _KatalogPalsu extends CatalogApi {
  _KatalogPalsu(super.preferences);

  static Anime _anime(String slug, String judul) => Anime.fromJson({
    'slug': slug,
    'title': judul,
    'episode': '12',
    'score': '8.75',
    'type': 'TV',
    'status': 'Ongoing',
    'tanggal': '27 Des',
    'totalEpisodes': '24',
    'genres': ['Action', 'Drama', 'Fantasi'],
    'studio': 'Studio Uji',
    'synopsis':
        'Sinopsis panjang untuk menguji baris katalog pada layar sempit '
        'dan font besar tanpa overflow.',
  });

  static final _daftar = [
    _anime('a', 'Judul Anime yang Cukup Panjang untuk Dua Baris Penuh'),
    _anime('b', 'Anime Kedua'),
    _anime('c', 'Anime Ketiga'),
  ];

  @override
  Future<List<Genre>> genres({String? mode}) async => const [
    Genre('Action', 'action'),
    Genre('Drama', 'drama'),
    Genre('Fantasi', 'fantasi'),
    Genre('Komedi', 'komedi'),
  ];

  @override
  Future<CatalogPage> list(
    String actionIn, {
    int page = 1,
    String? query,
    bool refresh = false,
    String? mode,
    String? orderby,
  }) async => CatalogPage(items: _daftar, page: page, nextPage: 0);

  @override
  Future<List<ScheduleDay>> schedule({String? mode, String? day}) async => [
    ScheduleDay(day: 'Senin', slug: 'senin', count: 3, items: _daftar),
    ScheduleDay(day: 'Selasa', slug: 'selasa', count: 3, items: _daftar),
    ScheduleDay(day: 'Rabu', slug: 'rabu', count: 3, items: _daftar),
  ];

  @override
  Future<AnimeDetail> detail(String slug, {String? mode}) async =>
      AnimeDetail.fromJson({
        'slug': slug,
        'title': 'Judul Anime yang Cukup Panjang untuk Dua Baris Penuh',
        'score': '8.75',
        'type': 'TV',
        'status': 'Ongoing',
        'studio': 'Studio Uji',
        'synopsis':
            'Sinopsis panjang yang mengisi beberapa baris teks pada kartu '
            'sinopsis supaya tinggi kontennya realistis untuk pengujian '
            'layar sempit dan font dua ratus persen.',
        'genres': ['Action', 'Drama', 'Fantasi', 'Komedi'],
        'episodes': [
          for (var i = 1; i <= 14; i++)
            {
              'slug': 'ep-$i',
              'title': 'Episode $i — Judul Episode yang Panjang',
              'episode_number': '$i',
            },
        ],
        'related_anime': [
          {'slug': 'b', 'title': 'Anime Kedua', 'episode': '3'},
        ],
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;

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
    final kyoraIcons = FontLoader('KyoraIcons')
      ..addFont(rootBundle.load('assets/fonts/kyora_icons.ttf'));
    await kyoraIcons.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    app = AppState(prefs, catalog: _KatalogPalsu(prefs));
    app.user = UserProfile.fromJson({'id': 'uji', 'name': 'Nakama Uji'});
    await app.setReducedMotion(true);
  });
  tearDown(() => app.dispose());

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
    double skalaFont = 1,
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
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(skalaFont),
            ),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(size.width),
              child: KyoraBackdrop(child: inner!),
            ),
          ),
          home: child,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> gulirSampaiBawah(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 6; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
  }

  testWidgets('ukuran hero 212 r22, promo 88, chip 36, judul seksi 16', (
    tester,
  ) async {
    await mount(
      tester,
      Scaffold(
        body: HomeScreen(onSearch: () {}, onProfile: () {}),
      ),
    );
    // Hero: PageView setinggi 212 (rentang 140–220), radius 22.
    expect(tester.getSize(find.byType(PageView).first).height, 212);
    final heroClip = tester.widgetList<ClipRRect>(find.byType(ClipRRect));
    expect(
      heroClip.any((c) => c.borderRadius == BorderRadius.circular(22)),
      isTrue,
    );
    // Promo Premium 88 (rentang 88–112).
    final promo = find.text('Kyora Premium');
    expect(promo, findsOneWidget);
    final wadahPromo = find.ancestor(
      of: promo,
      matching: find.byType(Container),
    );
    expect(tester.getSize(wadahPromo.first).height, 88);
    // Chip genre 36.
    final chip = find.widgetWithText(KyoraChip, 'Semua genre');
    expect(tester.getSize(chip).height, 36);
    // Judul seksi 16 ExtraBold.
    final judul = tester.widget<Text>(find.text('Genre'));
    expect(judul.style!.fontSize, 16);
    expect(judul.style!.fontWeight, FontWeight.w800);
    // Mode switch terjangkau dari Home.
    expect(find.bySemanticsLabel('Ganti mode'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('poster tile r16, baris 180 r22 surface1, chip terpilih', (
    tester,
  ) async {
    final anime = _KatalogPalsu._daftar.first;
    await mount(
      tester,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                SizedBox(width: 130, child: AnimeTile(anime, onTap: () {})),
              ],
            ),
            const SizedBox(height: 16),
            AnimeListRow(anime: anime, onTap: () {}),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                KyoraChip(label: 'Action', terpilih: true, onTap: () {}),
                KyoraChip(label: 'Drama', terpilih: false, onTap: () {}),
              ],
            ),
            const SectionTitle('Update Terbaru', action: 'Lihat semua'),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.byType(AnimeTile)).height, 263);
    final clipPoster = tester
        .widgetList<ClipRRect>(
          find.descendant(
            of: find.byType(AnimeTile),
            matching: find.byType(ClipRRect),
          ),
        )
        .first;
    expect(clipPoster.borderRadius, BorderRadius.circular(K.radiusPoster));
    expect(tester.getSize(find.byType(AnimeListRow)).height, 180);
    final kartu = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(AnimeListRow),
            matching: find.byType(Material),
          ),
        )
        .first;
    expect(kartu.color, K.surface1);
    // Chip terpilih: accentTint + centang; diam: surface2.
    expect(find.byIcon(KyoraIcons.checkCircle), findsOneWidget);
    final chipTerpilih = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.widgetWithText(KyoraChip, 'Action'),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect((chipTerpilih.decoration! as BoxDecoration).color, K.accentTint);
    expect(tester.takeException(), isNull);
  });

  for (final (nama, layar) in <(String, Widget)>[
    (
      'Home',
      Scaffold(
        body: HomeScreen(onSearch: () {}, onProfile: () {}),
      ),
    ),
    ('Explore', const Scaffold(body: ExploreScreen())),
    ('Schedule', const Scaffold(body: ScheduleScreen())),
    ('Search', const Scaffold(body: SearchScreen())),
    ('Browse genre', const GenreBrowseScreen(initialSlug: 'action')),
    ('Detail', const DetailScreen(slug: 'a')),
  ]) {
    testWidgets('$nama aman 320dp font 200%', (tester) async {
      await mount(tester, layar, size: const Size(320, 720), skalaFont: 2);
      expect(tester.takeException(), isNull);
      await gulirSampaiBawah(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('menu Explore daftar grup §8 + mode switch layar mode', (
    tester,
  ) async {
    await mount(tester, const Scaffold(body: ExploreScreen()));
    expect(find.byType(KyoraListGroup), findsOneWidget);
    for (final menu in ['Afinitas', 'Clan', 'Gacha', 'Game', 'Kyroom']) {
      expect(
        find.descendant(
          of: find.byType(KyoraListGroup),
          matching: find.text(menu),
        ),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);

    await mount(tester, const Scaffold(body: ScheduleScreen()));
    expect(find.text('Jadwal rilis'), findsOneWidget);
    expect(find.bySemanticsLabel('Ganti mode'), findsOneWidget);

    await mount(tester, const Scaffold(body: SearchScreen()));
    expect(find.byType(KyoraKolom), findsOneWidget);
    expect(find.widgetWithText(KyoraChip, 'Anime'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('detail: dock §9.1 + info daftar §8', (tester) async {
    await mount(tester, const DetailScreen(slug: 'a'));
    expect(find.byType(KyoraDokAksi), findsOneWidget);
    expect(find.bySemanticsLabel('Simpan'), findsOneWidget);
    expect(find.bySemanticsLabel('Unduh'), findsOneWidget);
    expect(find.bySemanticsLabel('Ganti mode'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Informasi'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Ringkasan'), findsOneWidget);
    expect(find.byType(KyoraListGroup), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
