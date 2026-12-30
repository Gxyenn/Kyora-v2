import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/backup_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCloud extends CloudApi {
  _FakeCloud(this.status) : super(baseUrl: 'https://x.test', appToken: 't');

  StatusBackup status;
  int statusCalls = 0;
  String? restoredId;

  @override
  Future<StatusBackup> backupStatus() async {
    statusCalls++;
    return status;
  }

  @override
  Future<List<ItemBackup>> backupDriveDaftar() async => const [
    ItemBackup(
      id: 'drive-1',
      nama: 'kyora-2026-12-31.zip',
      ukuran: 1468006,
      waktu: '2026-12-31T00:40:00Z',
    ),
  ];

  @override
  Future<void> backupDriveRestore(String id) async => restoredId = id;
}

class _FakeApp extends AppState {
  _FakeApp(super.preferences, {required super.cloud});
}

Future<_FakeCloud> _mount(
  WidgetTester tester, {
  required Map<String, dynamic> user,
  required StatusBackup status,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final cloud = _FakeCloud(status);
  final app = _FakeApp(prefs, cloud: cloud)..user = UserProfile.fromJson(user);
  addTearDown(app.dispose);
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: const MaterialApp(home: BackupScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return cloud;
}

void main() {
  testWidgets('developer: status Drive, daftar backup, restore terkonfirmasi', (
    tester,
  ) async {
    final cloud = await _mount(
      tester,
      user: {'id': 'dev', 'email': 'dev@kyora.test', 'is_developer': true},
      status: const StatusBackup(
        terhubung: true,
        email: 'dev@kyora.test',
        konfigurasiSiap: true,
      ),
    );

    expect(find.text('Google Drive'), findsOneWidget);
    expect(find.text('Terhubung'), findsOneWidget);
    expect(find.text('dev@kyora.test'), findsOneWidget);
    expect(find.text('Login Google'), findsNothing);
    expect(find.text('Putuskan Drive'), findsNothing);
    expect(find.text('Buat & Upload Backup ke Drive'), findsOneWidget);
    expect(find.text('Backup di Drive'), findsOneWidget);
    expect(find.text('1 backup'), findsOneWidget);
    expect(find.text('kyora-2026-12-31.zip'), findsOneWidget);
    expect(find.textContaining('1,4 MB'), findsOneWidget);

    await tester.tap(find.text('Restore'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Restore backup ini?'), findsOneWidget);
    expect(find.textContaining('tidak bisa dibatalkan'), findsOneWidget);
    expect(cloud.restoredId, isNull);

    await tester.tap(find.text('Ya, restore'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(cloud.restoredId, 'drive-1');
    expect(find.textContaining('Restore selesai'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('pengguna biasa tidak bisa membuka panel Backup', (
    tester,
  ) async {
    final cloud = await _mount(
      tester,
      user: {'id': 'member', 'email': 'member@kyora.test'},
      status: const StatusBackup(
        terhubung: true,
        email: 'dev@kyora.test',
        konfigurasiSiap: true,
      ),
    );

    expect(find.text('Khusus Developer & Admin'), findsOneWidget);
    expect(find.text('Buat & Upload Backup ke Drive'), findsNothing);
    expect(cloud.statusCalls, 0);
  });

  testWidgets('belum terhubung: diarahkan hubungkan dari panel server', (
    tester,
  ) async {
    await _mount(
      tester,
      user: {'id': 'dev', 'email': 'dev@kyora.test', 'is_developer': true},
      status: const StatusBackup(
        terhubung: false,
        email: '',
        konfigurasiSiap: true,
      ),
    );

    expect(find.text('Belum terhubung'), findsWidgets);
    expect(find.text('Login Google'), findsNothing);
    expect(
      find.textContaining('Hubungkan Google Drive dari panel server'),
      findsWidgets,
    );
  });

  testWidgets('konfigurasi belum lengkap: tanpa tombol Login Google', (
    tester,
  ) async {
    await _mount(
      tester,
      user: {'id': 'admin', 'email': 'admin@kyora.test', 'role': 'admin'},
      status: const StatusBackup(
        terhubung: false,
        email: '',
        konfigurasiSiap: false,
      ),
    );

    expect(find.text('Konfigurasi belum lengkap'), findsOneWidget);
    expect(find.text('Konfigurasi belum lengkap di server'), findsOneWidget);
    expect(find.textContaining('panel server'), findsWidgets);
    expect(find.text('Login Google'), findsNothing);
  });
}
