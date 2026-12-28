import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/chat_manager_screen.dart';
import 'package:kyora/ui/screens/premium_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudApi {
  _Cloud(this.info);
  PremiumInfo info;
  Object? galat;
  Completer<PremiumInfo>? gantung;
  int panggilan = 0;

  @override
  Future<PremiumInfo> premiumInfo() async {
    panggilan++;
    if (gantung != null) return gantung!.future;
    if (galat != null) throw galat!;
    return info;
  }

  @override
  Future<MidtransOrder> premiumMidtransStatus(String orderId) async =>
      info.midtransPending!;
}

PremiumInfo _info({
  bool riwayat = true,
  bool manual = false,
  bool midtrans = true,
  bool aktif = false,
  String qris = '',
  Map<String, dynamic>? order,
  List<Map<String, dynamic>>? paket,
}) => PremiumInfo.fromJson({
  'active': aktif,
  'until': aktif ? DateTime.now().millisecondsSinceEpoch + 86400000 * 30 : 0,
  'package_name': aktif ? '1 Bulan' : '',
  'payment_mode': manual ? 'manual' : 'midtrans',
  'midtrans_siap': midtrans,
  'qris': qris,
  'packages':
      paket ??
      [
        {
          'id': '1w',
          'name': '1 Minggu',
          'price': 5000,
          'normal_price': 10000,
          'discount_percent': 50,
          'duration_days': 7,
          'duration_label': '7 hari',
          'bonus_kyrstal': 500,
          'qris': qris,
        },
        {
          'id': '1y',
          'name': '1 Tahun',
          'price': 65000,
          'duration_days': 365,
          'duration_label': '365 hari',
          'bonus_kyrstal': 20000,
          'qris': qris,
        },
      ],
  'history': riwayat
      ? [
          {
            'id': 'h1',
            'package_name': '1 Bulan',
            'amount': 10000,
            'status': 'approved',
            'created_at': 1700000000000,
          },
        ]
      : <Map<String, dynamic>>[],
  'midtrans_pending': ?order,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  late _Cloud cloud;

  Future<void> mount(
    WidgetTester tester,
    PremiumInfo info, {
    double skala = 1.3,
    double lebar = 320,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    cloud = _Cloud(info);
    app = AppState(prefs, cloud: cloud);
    await app.setReducedMotion(true);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(lebar, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(app.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: TextScaler.linear(skala),
            ),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(lebar),
              child: inner!,
            ),
          ),
          home: const PremiumScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('etalase: diskon hanya bila server memberi diskon', (
    tester,
  ) async {
    await mount(tester, _info(), skala: 1.0, lebar: 390);
    expect(find.text('DISKON'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await mount(
      tester,
      _info(
        paket: [
          {'id': '1m', 'name': '1 Bulan', 'price': 10000, 'duration_days': 30},
        ],
      ),
      skala: 1.0,
      lebar: 390,
    );
    expect(find.text('DISKON'), findsNothing);
    expect(find.text('FLASH SALE'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tanpa tab Paket/Benefit & stepper, riwayat hanya muncul bila ada riwayat',
    (tester) async {
      await mount(tester, _info(riwayat: false));
      expect(find.byTooltip('Riwayat Pembelian'), findsNothing);
      expect(find.text('Bukti'), findsNothing);
      expect(find.text('Review'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await mount(tester, _info(riwayat: true));
      expect(find.byTooltip('Riwayat Pembelian'), findsOneWidget);
      await tester.tap(find.byTooltip('Riwayat Pembelian'));
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Pembelianmu'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320dp font besar: pilih paket, scroll ke benefit di bawah & ganti warna tema tanpa error',
    (tester) async {
      await mount(tester, _info(), skala: 2.0);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('1 Tahun'));
      await tester.pump();
      await tester.tap(find.text('1 Tahun'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Rp65.000'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Ganti tema warna di pengaturan -> UI Premium ikut bereaksi tanpa crash.
      final awal = ThemeController.instance.value;
      addTearDown(() => ThemeController.instance.value = awal);
      for (final aksen in katalogAksen) {
        ThemeController.instance.value = aksen;
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'aksen ${aksen.id}');
      }

      // Benefit berada di bagian bawah halaman.
      await tester.scrollUntilVisible(
        find.text('Benefit Kyora Premium'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text('Benefit Kyora Premium'), findsOneWidget);
      expect(find.textContaining('Bonus masuk otomatis'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('QRIS manual payload rusak/panjang tidak crash', (tester) async {
    await mount(
      tester,
      _info(manual: true, midtrans: false, qris: 'x' * 5000),
      skala: 2.0,
    );
    expect(tester.takeException(), isNull);
    final lanjut = find.textContaining('Lanjut Bayar');
    await tester.ensureVisible(lanjut);
    await tester.pump();
    await tester.tap(lanjut);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.textContaining('QRIS belum tersedia'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('QRIS belum tersedia'), findsOneWidget);
    expect(find.text('Download QRIS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual QRIS valid: Paket -> Bayar -> Bukti -> Kembali', (
    tester,
  ) async {
    await mount(
      tester,
      _info(
        manual: true,
        midtrans: false,
        qris: '00020101021226670018ID.CO.QRIS.WWW',
      ),
    );
    final lanjut = find.textContaining('Lanjut Bayar');
    await tester.ensureVisible(lanjut);
    await tester.pump();
    await tester.tap(lanjut);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Scan & Bayar'), findsOneWidget);
    expect(find.text('Download QRIS'), findsOneWidget);
    final sudah = find.textContaining('Sudah Bayar');
    await tester.ensureVisible(sudah);
    await tester.pump();
    await tester.tap(sudah);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Upload Bukti Pembayaran'), findsOneWidget);
    expect(find.text('Pilih Gambar Bukti'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Midtrans belum siap: bukan QRIS manual, pesan belum aktif', (
    tester,
  ) async {
    await mount(tester, _info(midtrans: false, qris: '000201010212'));
    expect(find.textContaining('Pembayaran QRIS manual'), findsNothing);
    expect(find.text('Unggah bukti pembayaran'), findsNothing);
    final lanjut = find.textContaining('Lanjut Bayar');
    await tester.ensureVisible(lanjut);
    await tester.pump();
    await tester.tap(lanjut);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('Pembayaran Premium belum aktif. Coba lagi nanti.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('order Midtrans pending: QR + simpan galeri tampil', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await mount(
      tester,
      _info(
        order: {
          'order_id': 'ord-1',
          'package_id': '1w',
          'package_name': '1 Minggu',
          'duration_days': 7,
          'amount': 5000,
          'status': 'pending',
          'qr_string': '00020101021226670018ID.CO.QRIS.WWW',
          'created_at': now,
          'expires_at': now + 15 * 60 * 1000,
        },
      ),
      skala: 2.0,
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Download QRIS'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading lalu error: coba lagi memuat etalase', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cloud2 = _Cloud(_info(riwayat: false))
      ..galat = Exception('jaringan putus');
    final app2 = AppState(prefs, cloud: cloud2);
    addTearDown(app2.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app2,
        child: MaterialApp(theme: K.theme, home: const PremiumScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Pilih Durasi'), findsNothing);
    expect(tester.takeException(), isNull);
    cloud2.galat = null;
    final coba = find.textContaining('Coba');
    expect(coba, findsWidgets);
    await tester.tap(coba.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Pilih Durasi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('premium aktif: kartu status tampil rapi', (tester) async {
    await mount(tester, _info(aktif: true), skala: 2.0);
    expect(find.textContaining('Premium Aktif'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  group('saringHasilCariOrang (Chat Manager)', () {
    const daftar = [
      ChatPerson(
        id: 'u1',
        name: 'Satu Tampilan',
        publicId: '1',
        handle: 'kyora',
      ),
      ChatPerson(
        id: 'u10',
        name: 'Sepuluh',
        publicId: '10',
        handle: 'kyoradev',
      ),
      ChatPerson(id: 'u21', name: 'Kyora Palsu', publicId: '21', handle: ''),
    ];

    test('ketik 1 hanya mengembalikan ID 1, bukan 10 atau 21', () {
      final hasil = saringHasilCariOrang(daftar, '1');
      expect(hasil.map((p) => p.publicId).toList(), ['1']);
      expect(
        saringHasilCariOrang(daftar, 'ID 1').map((p) => p.publicId).toList(),
        ['1'],
      );
      expect(saringHasilCariOrang(daftar, '99'), isEmpty);
    });

    test(
      'cari teks hanya mencocokkan @username (handle), bukan nama tampilan',
      () {
        // "Satu" adalah nama tampilan u1, bukan @username -> tidak ketemu.
        expect(saringHasilCariOrang(daftar, 'Satu'), isEmpty);
        // "Kyora Palsu" belum punya @username -> tidak pernah ikut muncul.
        expect(
          saringHasilCariOrang(daftar, 'kyora').map((p) => p.id).toList(),
          ['u1'],
        );
        expect(saringHasilCariOrang(daftar, '@kyo').map((p) => p.id).toList(), [
          'u1',
          'u10',
        ]);
      },
    );
  });
}
