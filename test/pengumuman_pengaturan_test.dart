import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/settings_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pintu masuk Pengumuman di Pengaturan: selalu ada untuk Developer/admin
/// (termasuk saat banner Beranda hilang karena belum ada pesan), dan tidak
/// pernah tampil untuk pengguna biasa.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    app = AppState(prefs);
    await app.setReducedMotion(true);
  });
  tearDown(() => app.dispose());

  Future<void> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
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
              dimens: KyoraDimens.hitung(390),
              child: inner!,
            ),
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  UserProfile pengguna(Map<String, Object?> extra) => UserProfile.fromJson({
    'id': 'uji-1',
    'username': 'Nakama',
    'email': 'uji@example.test',
    ...extra,
  });

  Future<void> gulirKe(WidgetTester tester, String teks) =>
      tester.scrollUntilVisible(
        find.text(teks),
        300,
        scrollable: find.byType(Scrollable).first,
      );

  testWidgets('admin melihat menu Pengumuman di Pengaturan', (tester) async {
    app.user = pengguna({'role': 'admin'});
    await mount(tester);

    await gulirKe(tester, 'Pengumuman');
    expect(find.text('PENGELOLAAN'), findsOneWidget);
    expect(find.text('Pengumuman'), findsOneWidget);
    expect(
      find.text('Tulis kabar resmi untuk semua pengguna'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Developer melihat menu Pengumuman di Pengaturan', (
    tester,
  ) async {
    app.user = pengguna({'is_developer': true});
    await mount(tester);

    await gulirKe(tester, 'Pengumuman');
    expect(find.text('Pengumuman'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Developer Utama (email pemilik) melihat menu Pengumuman', (
    tester,
  ) async {
    app.user = pengguna({'email': 'gxyenndev@gmail.com'});
    await mount(tester);

    await gulirKe(tester, 'Pengumuman');
    expect(find.text('Pengumuman'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pengguna biasa tidak melihat menu Pengumuman', (tester) async {
    app.user = pengguna({});
    await mount(tester);

    await gulirKe(tester, 'Kirim masukan');
    expect(find.text('PENGELOLAAN'), findsNothing);
    expect(find.text('Pengumuman'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
