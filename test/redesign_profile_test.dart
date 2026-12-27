import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/background_adjust_screen.dart';
import 'package:kyora/ui/screens/feedback_screen.dart';
import 'package:kyora/ui/screens/login_screen.dart';
import 'package:kyora/ui/screens/onboarding_screen.dart';
import 'package:kyora/ui/screens/profile_screen.dart';
import 'package:kyora/ui/screens/profile_settings_screen.dart';
import 'package:kyora/ui/screens/settings_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Redesign PROFILE+SETTINGS: geometri daftar §8 persis (keluhan owner
/// ukuran list Profile tidak pas) + 320dp font 200% tanpa overflow.
///
/// Sebelum: baris min 62, padding 12x10, lencana ikon 40 radius 12,
/// judul 15, kartu grup radius 22, label grup 16 ExtraBold, antargrup
/// 20, maks lebar 680, tanpa divider.
/// Sesudah (§8): baris min 56, padding 16x12, ikon 20 tanpa lencana,
/// judul 14 SemiBold, kartu surface1 radius 18, label grup 11.5
/// SemiBold muted, antargrup 16, maks lebar 600, divider sejajar judul.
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
    app.user = UserProfile.fromJson({
      'id': 'uji-1',
      'username': 'Nakama Dengan Nama Sangat Panjang Sekali',
      'email': 'uji@example.test',
      'handle': 'nakama_uji_panjang',
      'public_id': 'KYR123456',
      'bio': 'Bio cukup panjang untuk layar sempit font besar.',
      'created_at': 1700000000000,
      'role': 'admin',
      'premium_until': DateTime.now().millisecondsSinceEpoch + 86400000 * 30,
    });
    app.userXp = 123456;
  });
  tearDown(() => app.dispose());

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    double lebar = 390,
    double skalaFont = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(lebar, 844);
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
              dimens: KyoraDimens.hitung(lebar),
              child: inner!,
            ),
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
  }

  void cekGeometriBaris(
    WidgetTester tester,
    Finder baris, {
    double maksTinggi = 68,
  }) {
    final ukuran = tester.getSize(baris);
    // Min 56 (§8); subjudul dua baris membuat baris lebih tinggi.
    expect(ukuran.height, greaterThanOrEqualTo(56));
    expect(ukuran.height, lessThanOrEqualTo(maksTinggi));
    // Ikon awal 20.
    final ikon = find.descendant(of: baris, matching: find.byType(Icon));
    expect(ikon, findsWidgets);
    expect(tester.widget<Icon>(ikon.first).size, 20);
    // Padding kiri judul: 16 + ikon 20 + jarak 12 = 48 dari tepi kartu.
    final judul = find.descendant(of: baris, matching: find.byType(Text));
    final dxJudul =
        tester.getTopLeft(judul.first).dx - tester.getTopLeft(baris).dx;
    expect(dxJudul, closeTo(48, 0.6));
  }

  testWidgets('list Profile §8: baris 56, ikon 20, label grup, divider', (
    tester,
  ) async {
    await mount(tester, const ProfileScreen());
    await tester.scrollUntilVisible(
      find.text('Tentang aplikasi'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    expect(find.byType(KyoraListGroup), findsWidgets);
    expect(find.byType(KyoraListRow), findsWidgets);

    // Label grup 11.5 SemiBold muted.
    final label = tester.widget<Text>(find.text('Aktivitas'));
    expect(label.style?.fontSize, 11.5);
    expect(label.style?.fontWeight, FontWeight.w600);
    expect(label.style?.color, K.textMuted);

    // Judul baris 14 SemiBold satu baris.
    final judul = tester.widget<Text>(find.text('Unduhan'));
    expect(judul.style?.fontSize, 14);
    expect(judul.style?.fontWeight, FontWeight.w600);
    expect(judul.maxLines, 1);

    cekGeometriBaris(tester, find.widgetWithText(KyoraListRow, 'Sinkron akun'));
    cekGeometriBaris(tester, find.widgetWithText(KyoraListRow, 'Unduhan'));

    // Kartu grup radius 18 (surface1 lewat KyoraSurface).
    final permukaan = find.descendant(
      of: find.byType(KyoraListGroup).first,
      matching: find.byType(KyoraSurface),
    );
    final surface = tester.widget<KyoraSurface>(permukaan.first);
    expect(surface.level, KyoraSurfaceLevel.surface1);
    expect(surface.borderRadius, BorderRadius.circular(18));

    // Divider sejajar judul: mulai 48 dari tepi kiri grup.
    final divider = find.byType(Divider).first;
    final grup = find.byType(KyoraListGroup).first;
    expect(
      tester.getTopLeft(divider).dx - tester.getTopLeft(grup).dx,
      closeTo(48, 0.6),
    );
    expect(tester.widget<Divider>(divider).thickness, 1);

    // Keluar destruktif grup sendiri paling bawah.
    await tester.scrollUntilVisible(
      find.text('Keluar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final keluar = tester.widget<KyoraListRow>(
      find.widgetWithText(KyoraListRow, 'Keluar'),
    );
    expect(keluar.jenis, KyoraJenisBaris.merusak);
    expect(keluar.ikon, KyoraIcons.logout);
    expect(tester.takeException(), isNull);
  });

  testWidgets('list Profile maks lebar 600 di tengah pada layar lebar', (
    tester,
  ) async {
    await mount(tester, const ProfileScreen(), lebar: 900);
    await tester.scrollUntilVisible(
      find.text('Unduhan'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final grup = find.byType(KyoraListGroup).first;
    expect(tester.getSize(grup).width, closeTo(600, 0.6));
    // Di tengah: sisa ruang kiri = kanan.
    final kiri = tester.getTopLeft(grup).dx;
    final kanan = 900 - tester.getTopRight(grup).dx;
    expect(kiri, closeTo(kanan, 1));
  });

  testWidgets('Settings §8: sakelar transparansi, pilihan, keluar bawah', (
    tester,
  ) async {
    await mount(tester, const SettingsScreen());
    expect(find.text('Tampilan'), findsOneWidget);
    expect(find.text('Transparansi'), findsOneWidget);
    expect(find.text('Aksen warna'), findsOneWidget);
    cekGeometriBaris(
      tester,
      find.widgetWithText(KyoraListRow, 'Transparansi'),
      maksTinggi: 84,
    );
    // Sakelar adalah satu-satunya trailing baris transparansi.
    expect(
      find.descendant(
        of: find.widgetWithText(KyoraListRow, 'Transparansi'),
        matching: find.byType(Switch),
      ),
      findsOneWidget,
    );
    // Baris pilihan menampilkan nilai + chevron.
    final kualitas = tester.widget<KyoraListRow>(
      find.widgetWithText(KyoraListRow, 'Kualitas default'),
    );
    expect(kualitas.jenis, KyoraJenisBaris.pilihan);
    expect(kualitas.nilai, app.quality);

    await tester.scrollUntilVisible(
      find.text('Keluar'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    final keluar = tester.widget<KyoraListRow>(
      find.widgetWithText(KyoraListRow, 'Keluar'),
    );
    expect(keluar.jenis, KyoraJenisBaris.merusak);

    // Destruktif dikonfirmasi popup keputusan; Batal tidak keluar.
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari akun?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Keluar dari akun?'), findsNothing);
    expect(app.user, isNotNull);
    expect(tester.takeException(), isNull);
  });

  for (final (nama, layar) in <(String, Widget Function())>[
    ('Profile', () => const ProfileScreen()),
    ('Settings', () => const SettingsScreen()),
    ('Edit profil', () => const ProfileSettingsScreen()),
    ('Feedback', () => const FeedbackScreen()),
    ('Login', () => const LoginScreen()),
    ('Onboarding', () => OnboardingScreen(onAccepted: () {})),
    (
      'Atur banner',
      () => const BackgroundAdjustScreen(
        imageUrl: '',
        initialScale: 1,
        initialShiftX: 0,
        initialShiftY: 0,
        initialBlur: false,
      ),
    ),
  ]) {
    testWidgets('$nama 320dp font 200% tanpa overflow', (tester) async {
      await mount(tester, layar(), lebar: 320, skalaFont: 2);
      expect(tester.takeException(), isNull);
      // Gulir sampai bawah bila bisa digulir: tidak ada overflow di
      // bagian mana pun daftar/form.
      final gulir = find.byType(Scrollable);
      if (gulir.evaluate().isNotEmpty) {
        await tester.drag(gulir.first, const Offset(0, -1200));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.drag(gulir.first, const Offset(0, -2400));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
