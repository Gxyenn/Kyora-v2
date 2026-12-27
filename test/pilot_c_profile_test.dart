import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/profile_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pilot arah C Profile: token skala baru + geometri list menu satu pola
/// (baris min 56, padding 16×12, ikon polos 20, divider inset sejajar
/// judul, label grup 11,5 SemiBold muted, antar grup 16).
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
    app = AppState(prefs);
    await app.setReducedMotion(true);
  });
  tearDown(() => app.dispose());

  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    // Cukup tinggi agar semua grup menu ter-render tanpa scroll.
    tester.view.physicalSize = const Size(360, 1600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(360),
              child: inner!,
            ),
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  void masukSebagaiStaf() {
    app.user = UserProfile.fromJson({
      'id': 'uji-c',
      'username': 'Nakama Uji',
      'email': 'uji@example.test',
      'handle': 'nakama_uji',
      'public_id': 'KYR123456',
      'bio': 'Bio singkat.',
      'created_at': 1700000000000,
      'role': 'admin',
      'premium_until': DateTime.now().millisecondsSinceEpoch + 86400000 * 30,
    });
    app.userXp = 123456;
  }

  test('token pilot C: nilai baru, token lama tidak berubah', () {
    expect(K.radiusBarisC, 18);
    expect(K.radiusKartuC, 22);
    expect(K.radiusPosterC, 16);
    expect(K.paddingLayarC, 16);
    expect(K.tinggiBarisMenu, 56);
    expect(K.bodyC.fontSize, 14);
    expect(K.bodyC.fontWeight, FontWeight.w600);
    expect(K.judulBarisC.fontSize, 14);
    expect(K.judulBarisC.fontWeight, FontWeight.w600);
    expect(K.sectionC.fontSize, 16);
    expect(K.sectionC.fontWeight, FontWeight.w800);
    expect(K.captionC.fontSize, 12);
    expect(K.captionC.color, K.muted);
    expect(K.labelGrupC.fontSize, 11.5);
    expect(K.labelGrupC.fontWeight, FontWeight.w600);
    expect(K.labelGrupC.color, K.muted);
    // Layar di luar pilot tetap memakai nilai lama.
    expect(K.radiusBaris, 16);
    expect(K.radiusKartu, 20);
  });

  testWidgets('list menu Profile: geometri pola C', (tester) async {
    masukSebagaiStaf();
    await mount(tester, const ProfileScreen());
    expect(tester.takeException(), isNull);

    // Baris: tinggi min 56 (subtitle 1 baris -> tidak jauh di atasnya).
    final barisUnduhan = find.ancestor(
      of: find.text('Unduhan'),
      matching: find.byType(InkWell),
    );
    final tinggiBaris = tester.getSize(barisUnduhan.first).height;
    expect(tinggiBaris, greaterThanOrEqualTo(K.tinggiBarisMenu));
    expect(tinggiBaris, lessThanOrEqualTo(64));

    // Padding baris 16: ikon mulai 16 dari tepi baris/kartu,
    // judul 20 (ikon) + 12 (gap) sesudah ikon.
    final rectBaris = tester.getRect(barisUnduhan.first);
    final ikonUnduhan = find.byIcon(KyoraIcons.download);
    expect(tester.getTopLeft(ikonUnduhan).dx - rectBaris.left, 16);
    expect(
      tester.getTopLeft(find.text('Unduhan')).dx -
          tester.getTopLeft(ikonUnduhan).dx,
      K.ikonMenu + K.space12,
    );

    // Ikon polos 20 netral, tanpa kotak aksen.
    final ikon = tester.widget<Icon>(ikonUnduhan);
    expect(ikon.size, 20);
    expect(ikon.color, K.muted);

    // Judul 14 SemiBold 1 baris, subtitle caption 12 muted maks 2 baris.
    final judul = tester.widget<Text>(find.text('Unduhan'));
    expect(judul.maxLines, 1);
    expect(judul.overflow, TextOverflow.ellipsis);
    expect(judul.style?.fontSize, 14);
    expect(judul.style?.fontWeight, FontWeight.w600);
    final sub = tester.widget<Text>(
      find.text('Simpan episode untuk ditonton offline'),
    );
    expect(sub.maxLines, 2);
    expect(sub.style?.fontSize, 12);
    expect(sub.style?.color, K.muted);

    // Kartu menu radius 18 (Material grup = ancestor kedua dari judul).
    final kartuGrup = tester.widget<Material>(
      find
          .ancestor(of: find.text('Unduhan'), matching: find.byType(Material))
          .at(1),
    );
    expect(kartuGrup.borderRadius, BorderRadius.circular(K.radiusBarisC));

    // Divider menu 1px, inset sejajar judul (16+20+12=48), ujung 16.
    final dividerMenu = tester
        .widgetList<Divider>(find.byType(Divider))
        .where((d) => (d.indent ?? 0) > 0)
        .toList();
    expect(dividerMenu, isNotEmpty);
    for (final d in dividerMenu) {
      expect(d.thickness, 1);
      expect(d.height, 1);
      expect(d.indent, K.paddingLayarC + K.ikonMenu + K.space12);
      expect(d.endIndent, K.paddingLayarC);
    }

    // Label grup 11,5 SemiBold muted, sejajar padding kartu (16+16).
    for (final nama in ['Aktivitas', 'Pengelolaan', 'Aplikasi']) {
      final label = tester.widget<Text>(find.text(nama));
      expect(label.style?.fontSize, 11.5, reason: nama);
      expect(label.style?.fontWeight, FontWeight.w600, reason: nama);
      expect(label.style?.color, K.muted, reason: nama);
      expect(tester.getTopLeft(find.text(nama)).dx, 32, reason: nama);
    }

    // Antar grup 16: dari bawah baris terakhir grup ke label berikutnya.
    double bawahBaris(String judulBaris) => tester
        .getRect(
          find
              .ancestor(
                of: find.text(judulBaris),
                matching: find.byType(InkWell),
              )
              .first,
        )
        .bottom;
    expect(
      tester.getTopLeft(find.text('Pengelolaan')).dy -
          bawahBaris('Sinkron akun'),
      K.space16,
    );
    expect(
      tester.getTopLeft(find.text('Aplikasi')).dy -
          bawahBaris('Masukan pengguna'),
      K.space16,
    );

    // Destruktif tetap merah; info header/statistik/level tidak hilang.
    final ikonKeluar = tester.widget<Icon>(find.byIcon(KyoraIcons.logout));
    expect(ikonKeluar.size, 20);
    expect(ikonKeluar.color, K.rose);
    expect(find.text('BOOKMARK'), findsOneWidget);
    expect(find.text('RIWAYAT'), findsOneWidget);
    expect(find.text('SELESAI'), findsOneWidget);
    expect(find.textContaining('Lv.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skeleton Profile mengikuti geometri C', (tester) async {
    await mount(tester, const ProfilSkeleton());
    expect(tester.takeException(), isNull);
    final dividerMenu = tester
        .widgetList<Divider>(find.byType(Divider))
        .where((d) => (d.indent ?? 0) > 0)
        .toList();
    expect(dividerMenu, isNotEmpty);
    for (final d in dividerMenu) {
      expect(d.indent, K.paddingLayarC + K.ikonMenu + K.space12);
      expect(d.thickness, 1);
    }
  });
}
