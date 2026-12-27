import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/background_adjust_screen.dart';
import 'package:kyora/ui/screens/image_crop_screen.dart';
import 'package:kyora/ui/screens/profile_settings_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cloud palsu: mencatat panggilan profil/koleksi tanpa jaringan.
class CloudPalsu extends CloudApi {
  Json base = {};
  final List<Json> profileSaves = [];
  final List<String> frameCalls = [];
  final List<String> tagCalls = [];
  final List<String> pasangCalls = [];
  final List<String> pasangWarnaCalls = [];
  String? bioTersimpan;
  KyrstalInfo info = KyrstalInfo.fromJson(const {});

  @override
  Future<UserProfile> saveProfile(Json payload) async {
    profileSaves.add(payload);
    return UserProfile.fromJson({...base, ...payload});
  }

  @override
  Future<String> saveBio(String bio) async => bioTersimpan = bio;

  @override
  Future<(String, int)> saveHandle(String sub, String handle) async =>
      (handle, DateTime.now().millisecondsSinceEpoch + 7 * 86400000);

  @override
  Future<void> setAvatarFrame(String style) async => frameCalls.add(style);

  @override
  Future<void> setTagStyle(String style, {bool premium = false}) async =>
      tagCalls.add('$style:${premium ? 'premium' : 'regular'}');

  @override
  Future<KyrstalInfo> kyrstalInfo() async => info;

  @override
  Future<void> kyrstalPasang(String id, {List<String>? warnaHex}) async =>
      pasangCalls.add(warnaHex == null ? id : '$id,w=${warnaHex.join('-')}');

  @override
  Future<void> kyrstalPasangWarna(String id) async => pasangWarnaCalls.add(id);
}

Json penggunaJson({
  bool admin = false,
  bool premium = false,
  String handle = 'nakama',
  String avatarFrame = '',
  Map<String, Object?> ekstra = const {},
}) => {
  'id': 'uji-1',
  'username': 'Nakama',
  'name': 'Nakama Google',
  'email': 'uji@example.test',
  'handle': handle,
  'public_id': '12345',
  'bio': 'Bio lama',
  'avatar_url': '',
  'google_avatar': 'https://img.test/google.png',
  'avatar_frame': avatarFrame,
  if (admin) 'role': 'admin',
  if (premium)
    'premium_until': DateTime.now().millisecondsSinceEpoch + 86400000 * 30,
  ...ekstra,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late CloudPalsu cloud;
  late AppState app;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cloud = CloudPalsu();
    app = AppState(prefs, cloud: cloud);
  });
  tearDown(() => app.dispose());

  void pasangPengguna(Json json) {
    cloud.base = json;
    app.user = UserProfile.fromJson(json);
  }

  Future<void> mount(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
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
              dimens: KyoraDimens.hitung(400),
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

  Future<void> ketuk(WidgetTester tester, Finder f) async {
    if (f.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  group('teks jeda & bentuk username', () {
    test('teksSisaProfil membulatkan ke atas', () {
      expect(teksSisaProfil(30 * 60000), '30 menit');
      expect(teksSisaProfil(61 * 60000), '1 jam 1 menit');
      expect(teksSisaProfil(1000), '1 menit');
      expect(teksSisaProfil(23 * 3600000 + 59 * 60000), '23 jam 59 menit');
    });

    test('teksSisaHariProfil hari/jam/menit', () {
      expect(teksSisaHariProfil(2 * 86400000 + 3 * 3600000), '2 hari 3 jam');
      expect(teksSisaHariProfil(5 * 3600000), '5 jam');
      expect(teksSisaHariProfil(30 * 60000), '30 menit');
      expect(teksSisaHariProfil(1000), '1 menit');
    });

    test('galatBentukHandle persis Kotlin', () {
      expect(AppState.galatBentukHandle('ab'), 'Minimal 3 karakter.');
      expect(AppState.galatBentukHandle('a' * 21), 'Maksimal 20 karakter.');
      expect(
        AppState.galatBentukHandle('bad_handle'),
        'Hanya huruf biasa (a–z) dan angka. Tanpa simbol, spasi, atau '
        'huruf bergaya.',
      );
      expect(AppState.galatBentukHandle('@Nakama1'), isNull);
    });
  });

  group('jeda 24 jam & gerbang Premium (AppState)', () {
    test('sisaJedaGanti per akun, pemilik bebas', () async {
      pasangPengguna(penggunaJson());
      final sekarang = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('jeda_ganti_foto_uji-1', sekarang - 3600000);
      expect(app.sisaJedaGanti('foto', sekarang: sekarang), 23 * 3600000);
      expect(app.sisaJedaGanti('background', sekarang: sekarang), 0);
    });

    test('ganti foto kedua dalam 24 jam ditolak pesan persis', () async {
      pasangPengguna(penggunaJson());
      await app.updateAvatar('https://img.test/a.png');
      await expectLater(
        app.updateAvatar('https://img.test/b.png'),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'pesan',
            startsWith(
              'Foto profil hanya bisa diganti 1× per 24 jam. Coba lagi '
              'dalam ',
            ),
          ),
        ),
      );
    });

    test('background non-Premium ditolak, menghapus tetap boleh', () async {
      pasangPengguna(penggunaJson());
      await expectLater(
        app.updateBackground(
          url: 'https://img.test/bg.png',
          blur: false,
          type: 'image',
          scale: 1,
          shiftX: 0,
          shiftY: 0,
        ),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message,
            'pesan',
            'Background profil khusus Premium. Buka Premium untuk '
                'memasangnya.',
          ),
        ),
      );
      await app.updateBackground(
        url: '',
        blur: false,
        type: 'image',
        scale: 1,
        shiftX: 0,
        shiftY: 0,
      );
      // Menghapus tanpa hak tidak memulai jeda.
      expect(app.sisaJedaGanti('background'), 0);
    });

    test('blur/posisi saja tidak kena jeda background', () async {
      pasangPengguna(
        penggunaJson(
          premium: true,
          ekstra: {'background_url': 'https://img.test/bg.png'},
        ),
      );
      await prefs.setInt(
        'jeda_ganti_background_uji-1',
        DateTime.now().millisecondsSinceEpoch,
      );
      await app.updateBackground(
        url: 'https://img.test/bg.png',
        blur: true,
        type: 'image',
        scale: 2,
        shiftX: 0.1,
        shiftY: 0,
      );
      expect(app.user?.backgroundBlur, true);
    });

    test('rename mencatat jeda nama', () async {
      pasangPengguna(penggunaJson());
      await app.rename('Nama Baru');
      expect(app.sisaJedaGanti('nama'), greaterThan(0));
      await expectLater(app.rename('Nama Lain'), throwsA(isA<AppFailure>()));
    });

    test('pasang border mempertahankan token warna nama', () async {
      pasangPengguna(penggunaJson(avatarFrame: 'kb001,nc=vb001'));
      final kode = await app.pasangBorder('kb002');
      expect(kode, 'kb002,nc=vb001');
      expect(app.user?.avatarFrame, 'kb002,nc=vb001');
      final lepas = await app.pasangBorder('');
      expect(lepas, 'nc=vb001');
    });

    test('pasang warna nama mempertahankan border', () async {
      pasangPengguna(penggunaJson(avatarFrame: 'kb001,nowing'));
      final kode = await app.pasangWarnaNama('vb003');
      expect(kode, 'kb001,nowing,nc=vb003');
      final lepas = await app.pasangWarnaNama('');
      expect(lepas, 'kb001,nowing');
    });

    test('setHandle menyimpan handle_change_available_at', () async {
      pasangPengguna(penggunaJson());
      await app.setHandle('Baru123');
      expect(app.user?.handle, 'baru123');
      expect(
        intOf(app.user?.data['handle_change_available_at']),
        greaterThan(DateTime.now().millisecondsSinceEpoch),
      );
    });
  });

  test('uploadMedia melaporkan progres 0..1', () async {
    final api = CloudApi(
      baseUrl: 'https://kyora-backend.test/functions/v1/kyora',
      appToken: 'test',
      client: MockClient((r) async {
        expect(r.headers['x-jenis'], 'avatar');
        return http.Response(
          jsonEncode({'url': 'https://img.test/media/abc.gif'}),
          200,
        );
      }),
    );
    final progres = <double>[];
    final url = await api.uploadMedia(
      Uint8List(200 * 1024),
      'image/gif',
      'avatar',
      onProgress: progres.add,
    );
    expect(url, 'https://img.test/media/abc.gif');
    expect(progres.last, 1);
    expect(progres, orderedEquals([...progres]..sort()));
    api.dispose();
  });

  group('layar Edit Profil', () {
    testWidgets('pengguna biasa: tab, gembok banner, baris, ID', (
      tester,
    ) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());

      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Border'), findsOneWidget);
      expect(find.text('Warna'), findsOneWidget);
      expect(find.text('Badge'), findsNothing);
      expect(find.text('Background profil khusus Premium'), findsOneWidget);
      expect(find.text('Nama Tampilan'), findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Bio'), findsOneWidget);
      expect(find.text('ID 12345'), findsOneWidget);
      expect(find.text('Simpan'), findsNothing);

      // Ketuk tombol banner -> popup gate Premium persis Kotlin.
      await ketuk(tester, find.bySemanticsLabel('Banner khusus Premium'));
      expect(find.text('Khusus Premium'), findsOneWidget);
      expect(
        find.textContaining('Background profil hanya untuk pengguna Premium'),
        findsOneWidget,
      );
      expect(find.text('Buka Premium'), findsOneWidget);
      await ketuk(tester, find.text('Tutup'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('premium: sheet banner tanpa hapus saat kosong', (
      tester,
    ) async {
      pasangPengguna(penggunaJson(premium: true));
      await mount(tester, const ProfileSettingsScreen());
      expect(find.text('Belum ada banner'), findsOneWidget);
      await ketuk(tester, find.bySemanticsLabel('Banner'));
      expect(find.text('Banner profil'), findsOneWidget);
      expect(find.text('Gambar, GIF, atau MP4 di bawah 10 MB'), findsOneWidget);
      expect(find.text('Unggah banner'), findsOneWidget);
      expect(find.text('Hapus banner'), findsNothing);
      expect(find.text('Efek blur'), findsNothing);
    });

    testWidgets('sheet foto: tiga aksi + pesan pilih ikon', (tester) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.bySemanticsLabel('Ganti foto'));
      expect(find.text('Foto profil'), findsOneWidget);
      expect(find.text('Unggah foto'), findsOneWidget);
      expect(find.text('Pilih ikon profil'), findsOneWidget);
      expect(find.text('Hapus foto'), findsOneWidget);
      await ketuk(tester, find.text('Pilih ikon profil'));
      await tester.scrollUntilVisible(
        find.text(
          'Pilih ikon di bagian "Pilihan ikon" di bawah, lalu tekan Simpan.',
        ),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text(
          'Pilih ikon di bagian "Pilihan ikon" di bawah, lalu tekan Simpan.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('dialog nama: hitungan, simpan seketika', (tester) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Nama Tampilan'));
      expect(find.text('6/24'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Nama Baru');
      await tester.pump();
      expect(find.text('9/24'), findsOneWidget);
      await ketuk(tester, find.text('Simpan'));
      expect(cloud.profileSaves.last['username'], 'Nama Baru');
      await tester.scrollUntilVisible(
        find.text('Nama tersimpan.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Nama tersimpan.'), findsOneWidget);
    });

    testWidgets('dialog nama terkunci jeda server', (tester) async {
      pasangPengguna(
        penggunaJson(
          ekstra: {
            'name_change_available_at':
                DateTime.now().millisecondsSinceEpoch + 5 * 3600000 + 1800000,
          },
        ),
      );
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Nama Tampilan'));
      expect(find.text('Bisa diubah lagi dalam 5 jam'), findsOneWidget);
      final kolom = tester.widget<TextField>(find.byType(TextField));
      expect(kolom.enabled, isFalse);
    });

    testWidgets('dialog username: saring masukan + simpan', (tester) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Username'));
      expect(find.text('Ganti Username'), findsOneWidget);
      expect(find.text('3–20 huruf atau angka'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ab_c!');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'abc',
      );
      await ketuk(tester, find.text('Simpan'));
      expect(app.user?.handle, 'abc');
      await tester.scrollUntilVisible(
        find.text('Username tersimpan.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Username tersimpan.'), findsOneWidget);
    });

    testWidgets('username pertama: judul Atur Username', (tester) async {
      pasangPengguna(penggunaJson(handle: ''));
      await mount(tester, const ProfileSettingsScreen());
      expect(find.text('Belum diatur'), findsOneWidget);
      await ketuk(tester, find.text('Username'));
      expect(find.text('Atur Username'), findsOneWidget);
    });

    testWidgets('dialog bio: simpan seketika', (tester) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Bio'));
      expect(find.text('8/160'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Bio baru');
      await tester.pump();
      await ketuk(tester, find.text('Simpan'));
      expect(cloud.bioTersimpan, 'Bio baru');
      await tester.scrollUntilVisible(
        find.text('Bio tersimpan.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bio tersimpan.'), findsOneWidget);
    });

    testWidgets('ikon profil: pilih -> Simpan muncul -> tersimpan + popup '
        'jeda', (tester) async {
      pasangPengguna(penggunaJson());
      app.remoteConfig = RemoteConfig.fromJson({
        'avatar_icons': {
          'items': [
            {'url': 'https://img.test/ikon1.png'},
            {'url': 'https://img.test/ikon2.png'},
          ],
        },
      });
      await mount(tester, const ProfileSettingsScreen());
      expect(find.text('Ikon Profil'), findsOneWidget);
      await ketuk(tester, find.bySemanticsLabel('Ikon profil').first);
      // Pesan status ada di bawah daftar; gulir ke bawah untuk melihatnya.
      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pump();
      expect(
        find.text('Ikon dipilih. Tekan Simpan untuk menerapkannya.'),
        findsOneWidget,
      );
      expect(find.text('Ada perubahan yang belum disimpan.'), findsOneWidget);
      await ketuk(tester, find.text('Simpan'));
      expect(
        cloud.profileSaves.last['avatar_url'],
        'https://img.test/ikon1.png',
      );
      // Popup pemberitahuan jeda 24 jam setelah foto diganti.
      expect(find.text('Perubahan disimpan'), findsWidgets);
      expect(
        find.textContaining('Foto profil bisa diganti lagi dalam'),
        findsOneWidget,
      );
      await ketuk(tester, find.text('Mengerti'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('jeda foto aktif: teks sisa + popup saat ketuk edit', (
      tester,
    ) async {
      pasangPengguna(penggunaJson());
      await prefs.setInt(
        'jeda_ganti_foto_uji-1',
        DateTime.now().millisecondsSinceEpoch - 3600000,
      );
      await mount(tester, const ProfileSettingsScreen());
      expect(
        find.textContaining('Foto bisa diganti lagi dalam 23 jam'),
        findsOneWidget,
      );
      await ketuk(tester, find.bySemanticsLabel('Ganti foto'));
      expect(find.text('Foto belum bisa diganti'), findsOneWidget);
      await ketuk(tester, find.text('Mengerti'));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('badge admin: editor warna/bentuk/centang, simpan seketika', (
      tester,
    ) async {
      pasangPengguna(penggunaJson(admin: true));
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Badge'));
      expect(find.text('Gaya Badge'), findsOneWidget);
      expect(find.text('Warna pita'), findsOneWidget);
      expect(find.text('Bentuk pita'), findsOneWidget);
      expect(find.text('Centang di samping nama'), findsOneWidget);
      expect(find.text('Simpan Badge'), findsOneWidget);
      // Ganti bentuk pita -> Simpan Badge aktif -> berlaku seketika.
      await ketuk(tester, find.text('Pita'));
      await ketuk(tester, find.text('Simpan Badge'));
      expect(cloud.tagCalls, isNotEmpty);
      expect(cloud.tagCalls.last, contains('pita'));
      await tester.scrollUntilVisible(
        find.text('Langsung diterapkan.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Langsung diterapkan.'), findsOneWidget);
    });

    testWidgets('border koleksi: pasang seketika, kosong tampil pesan', (
      tester,
    ) async {
      pasangPengguna(penggunaJson());
      cloud.info = KyrstalInfo.fromJson({
        'kolam': [
          {'id': 'kb001', 'raritas': 'basic', 'jumlah': 1},
          {'id': 'kb002', 'raritas': 'langka', 'jumlah': 0},
        ],
        'terpasang': '',
        'warna': {'kolam': [], 'terpasang': ''},
      });
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Border'));
      expect(find.text('Border & Bingkai'), findsOneWidget);
      final namaBorder = find.textContaining(RegExp(r'.+')).first;
      expect(namaBorder, findsOneWidget);
      // Ketuk ubin border yang dimiliki (satu-satunya ubin).
      await ketuk(tester, find.text('Basic'));
      expect(cloud.pasangCalls, ['kb001']);
      expect(app.user?.avatarFrame, 'kb001');
    });

    testWidgets('border koleksi kosong', (tester) async {
      pasangPengguna(penggunaJson());
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Border'));
      expect(
        find.text('Belum ada border. Summon untuk mengoleksi border.'),
        findsOneWidget,
      );
    });

    testWidgets('warna nama: pratinjau + pasang seketika', (tester) async {
      pasangPengguna(penggunaJson());
      cloud.info = KyrstalInfo.fromJson({
        'kolam': [],
        'terpasang': '',
        'warna': {
          'kolam': [
            {'id': 'vb003', 'raritas': 'basic', 'jumlah': 1},
          ],
          'terpasang': '',
        },
      });
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Warna'));
      expect(find.text('Warna Nama'), findsOneWidget);
      expect(find.text('Tanpa warna khusus'), findsOneWidget);
      expect(find.text('Ceri'), findsWidgets);
      await ketuk(tester, find.text('Ceri').last);
      expect(cloud.pasangWarnaCalls, ['vb003']);
      expect(app.user?.avatarFrame, 'nc=vb003');
      await tester.scrollUntilVisible(
        find.text('✓'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('✓'), findsOneWidget);
    });

    testWidgets('bingkai peran admin: dev terkunci + sakelar sayap', (
      tester,
    ) async {
      pasangPengguna(penggunaJson(admin: true, avatarFrame: 'aurora'));
      await mount(tester, const ProfileSettingsScreen());
      await ketuk(tester, find.text('Border'));
      await ketuk(tester, find.text('Admin'));
      expect(
        find.text('Sayap: tampil (ketuk untuk sembunyikan)'),
        findsOneWidget,
      );
      await ketuk(tester, find.text('Sayap: tampil (ketuk untuk sembunyikan)'));
      expect(cloud.frameCalls.last, 'aurora,nowing');
      expect(
        find.text('Sayap: disembunyikan (ketuk untuk tampilkan)'),
        findsOneWidget,
      );
      // Bingkai khusus Developer hanya bisa dilihat admin.
      await tester.scrollUntilVisible(find.text('Singgasana'), 200);
      await ketuk(tester, find.text('Singgasana'));
      expect(find.text('Bingkai ini khusus Developer.'), findsOneWidget);
    });

    testWidgets('keluar dengan perubahan: dialog Simpan perubahan?', (
      tester,
    ) async {
      pasangPengguna(penggunaJson());
      app.remoteConfig = RemoteConfig.fromJson({
        'avatar_icons': {
          'items': [
            {'url': 'https://img.test/ikon1.png'},
          ],
        },
      });
      await mount(
        tester,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ProfileSettingsScreen(),
                ),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      );
      await ketuk(tester, find.text('Buka'));
      await ketuk(tester, find.bySemanticsLabel('Ikon profil').first);
      await ketuk(tester, find.bySemanticsLabel('Kembali'));
      expect(find.text('Simpan perubahan?'), findsOneWidget);
      expect(
        find.text(
          'Pilih Simpan untuk menyimpan perubahanmu, atau Batal untuk '
          'membuangnya.',
        ),
        findsOneWidget,
      );
      await ketuk(tester, find.text('Batal'));
      expect(find.text('Buka'), findsOneWidget);
    });
  });

  group('layar potong & atur background', () {
    final pngKecil = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
    );

    testWidgets('potong foto: lingkaran, Gunakan Foto mengembalikan bytes', (
      tester,
    ) async {
      Uint8List? hasil;
      await mount(
        tester,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async {
                hasil = await Navigator.of(context).push<Uint8List>(
                  MaterialPageRoute(
                    builder: (_) => ImageCropScreen(
                      bytes: pngKecil,
                      judul: 'Atur Foto',
                      labelGunakan: 'Gunakan Foto',
                      lingkaran: true,
                    ),
                  ),
                );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      );
      await ketuk(tester, find.text('Buka'));
      expect(find.text('Atur Foto'), findsOneWidget);
      expect(
        find.text('Cubit untuk memperbesar, geser untuk memposisikan'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.tap(find.text('Gunakan Foto'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(hasil, isNotNull);
      expect(hasil!.length, greaterThan(0));
    });

    testWidgets('potong background: pilihan rasio 16:9/4:3/1:1', (
      tester,
    ) async {
      await mount(
        tester,
        ImageCropScreen(
          bytes: pngKecil,
          judul: 'Atur Background',
          labelGunakan: 'Gunakan Background',
        ),
      );
      expect(find.text('UKURAN'), findsOneWidget);
      expect(find.text('16:9'), findsOneWidget);
      expect(find.text('4:3'), findsOneWidget);
      expect(find.text('1:1'), findsOneWidget);
      await ketuk(tester, find.text('1:1'));
      expect(find.text('Gunakan Background'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('atur background GIF: zoom + Gunakan', (tester) async {
      BackgroundAdjustResult? hasil;
      await mount(
        tester,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async {
                hasil = await Navigator.of(context)
                    .push<BackgroundAdjustResult>(
                      MaterialPageRoute(
                        builder: (_) => BackgroundAdjustScreen(
                          bytes: pngKecil,
                          type: 'gif',
                          initialScale: 1,
                          initialShiftX: 0,
                          initialShiftY: 0,
                        ),
                      ),
                    );
              },
              child: const Text('Buka'),
            ),
          ),
        ),
      );
      await ketuk(tester, find.text('Buka'));
      expect(find.text('Atur Tampilan'), findsOneWidget);
      expect(find.text('GIF beranimasi'), findsOneWidget);
      expect(find.text('Zoom 100%'), findsOneWidget);
      await ketuk(tester, find.text('Gunakan'));
      expect(hasil?.scale, 1);
    });
  });
}
