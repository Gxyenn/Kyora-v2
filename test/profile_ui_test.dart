import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/profile_screen.dart';
import 'package:kyora/ui/screens/profile_settings_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Render profil + edit profil di lebar sempit 320dp dengan font besar:
/// tidak boleh ada overflow, dan hierarki grup/tombol simpan jelas.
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
    tester.view.physicalSize = const Size(320, 720);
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
              textScaler: const TextScaler.linear(1.3),
            ),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(320),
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

  UserProfile pengguna({bool admin = false, bool premium = false}) =>
      UserProfile.fromJson({
        'id': 'uji-1',
        'username': 'Nakama Dengan Nama Sangat Panjang Sekali',
        'email': 'uji@example.test',
        'handle': 'nakama_uji_panjang',
        'public_id': 'KYR123456',
        'bio':
            'Bio yang cukup panjang untuk menguji pembungkusan teks '
            'di layar sempit dengan ukuran font besar.',
        'created_at': 1700000000000,
        if (admin) 'role': 'admin',
        if (premium)
          'premium_until':
              DateTime.now().millisecondsSinceEpoch + 86400000 * 30,
      });

  testWidgets('profil 320dp font besar: grup menu rapi tanpa overflow', (
    tester,
  ) async {
    app.user = pengguna(admin: true, premium: true);
    app.userXp = 123456;
    await mount(tester, const ProfileScreen());

    expect(find.text('BOOKMARK'), findsOneWidget);
    expect(find.text('RIWAYAT'), findsOneWidget);
    expect(find.text('SELESAI'), findsOneWidget);
    // Level hanya di kartu level, tidak dobel di statistik/badge.
    expect(find.text('LEVEL'), findsNothing);
    expect(find.text('EXP'), findsNothing);
    expect(find.text('Menu'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('Keluar'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Aktivitas'), findsOneWidget);
    expect(find.text('Pengelolaan'), findsOneWidget);
    expect(find.text('Aplikasi'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skeleton profil 320dp tanpa overflow', (tester) async {
    await mount(tester, const ProfilSkeleton());
    expect(find.byType(ProfilSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edit profil 320dp font besar: label, pratinjau, simpan', (
    tester,
  ) async {
    app.user = pengguna(premium: true);
    await mount(tester, const ProfileSettingsScreen());

    expect(find.text('Edit Profil'), findsOneWidget);
    expect(find.text('Foto profil'), findsOneWidget);
    // Pratinjau nama + handle dari isi form.
    expect(find.text('@nakama_uji_panjang'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('Simpan nama'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Nama tampilan'), findsWidgets);
    expect(find.text('Bio'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);

    // Belum berubah: tombol simpan redup (tanpa gradien).
    DecoratedBox kotakSimpan() => tester.widget<DecoratedBox>(
      find
          .ancestor(
            of: find.text('Simpan nama'),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((kotakSimpan().decoration as BoxDecoration).gradient, isNull);

    // Diubah: tombol aktif bergradien.
    await tester.enterText(find.byType(TextField).first, 'Nama Baru');
    await tester.pump();
    expect((kotakSimpan().decoration as BoxDecoration).gradient, isNotNull);
    expect(tester.takeException(), isNull);

    await tester.scrollUntilVisible(
      find.text('Privasi aktivitas'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.text('Lencana & bingkai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor tag admin 320dp tanpa overflow', (tester) async {
    app.user = pengguna(admin: true);
    await mount(tester, const ProfileSettingsScreen());
    // Geser dari tepi kiri: geseran dari tengah bisa tertelan kolom Bio
    // (TextField banyak baris punya scroll sendiri).
    for (var n = 0;
        n < 40 && find.text('Centang di samping nama').evaluate().isEmpty;
        n++) {
      await tester.dragFrom(const Offset(4, 500), const Offset(0, -300));
      await tester.pump();
    }
    await tester.pump();
    expect(find.text('Simpan Badge'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
