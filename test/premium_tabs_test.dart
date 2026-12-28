import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/state/app_state.dart';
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

  Future<void> ketukTab(WidgetTester tester, String label) async {
    // Tab bar di atas daftar: lompat ke atas dulu bila sudah ter-scroll jauh
    // (anak ListView di luar cache tidak dibangun).
    final scrollable = find.byType(Scrollable).first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    final f = find.text(label).first;
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('etalase: diskon hanya bila server memberi diskon', (
    tester,
  ) async {
    await mount(tester, _info(), skala: 1.0, lebar: 390);
    expect(find.text('DISKON'), findsOneWidget);
    // Layar harus dibuat ulang supaya memuat data yang baru.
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

  testWidgets('riwayat kosong: tab Riwayat tidak tampil (Kotlin)', (
    tester,
  ) async {
    await mount(tester, _info(riwayat: false));
    expect(find.text('Paket'), findsWidgets);
    expect(find.text('Benefit'), findsWidgets);
    expect(find.text('Riwayat'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320dp font besar: switch semua tab bolak-balik tanpa error, '
      'pilihan paket & benefit terbuka tidak hilang', (tester) async {
    await mount(tester, _info(), skala: 2.0);
    expect(tester.takeException(), isNull, reason: 'tab Paket awal');

    // Pilih paket 1 Tahun.
    await tester.ensureVisible(find.text('1 Tahun'));
    await tester.pump();
    await tester.tap(find.text('1 Tahun'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    for (var putaran = 0; putaran < 2; putaran++) {
      await ketukTab(tester, 'Benefit');
      expect(find.text('Benefit Kyora Premium'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'tab Benefit');
      await ketukTab(tester, 'Riwayat');
      expect(find.textContaining('Riwayat'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'tab Riwayat');
      await ketukTab(tester, 'Paket');
      expect(find.text('1 Tahun'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'kembali ke Paket');
    }
    // Paket terpilih tetap 1 Tahun: tombol bayar menyebut harganya.
    expect(find.textContaining('Rp65.000'), findsWidgets);
  });

  testWidgets('benefit: item pertama terbuka, tombol Pilih Paket Sekarang '
      'balik ke tab Paket', (tester) async {
    await mount(tester, _info(riwayat: false));
    await ketukTab(tester, 'Benefit');
    expect(find.textContaining('Bonus masuk otomatis'), findsOneWidget);
    final tombol = find.text('Pilih Paket Sekarang');
    await tester.scrollUntilVisible(
      tombol,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(tombol);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pilih Durasi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QRIS manual payload rusak/panjang tidak crash tab Paket', (
    tester,
  ) async {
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
    // Bukan kotak putih kosong: pesan tampil, lanjut upload nonaktif.
    await tester.scrollUntilVisible(
      find.textContaining('QRIS belum tersedia'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('QRIS belum tersedia'), findsOneWidget);
    expect(find.text('Download QRIS'), findsNothing);
    expect(tester.takeException(), isNull);
    await ketukTab(tester, 'Benefit');
    await ketukTab(tester, 'Paket');
    await tester.scrollUntilVisible(
      find.textContaining('QRIS belum tersedia'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('QRIS belum tersedia'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual QRIS valid: Paket -> Bayar -> Bukti, state awet '
      'lewat switch tab', (tester) async {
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
    await ketukTab(tester, 'Benefit');
    await ketukTab(tester, 'Paket');
    expect(find.text('Upload Bukti Pembayaran'), findsOneWidget);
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

  testWidgets('order Midtrans pending: QR + simpan galeri tampil, '
      'switch tab aman', (tester) async {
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
    await ketukTab(tester, 'Benefit');
    await ketukTab(tester, 'Riwayat');
    await ketukTab(tester, 'Paket');
    expect(find.textContaining('Download QRIS'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading lalu error: coba lagi memuat tab', (tester) async {
    await mount(tester, _info(riwayat: false));
    // Ganti ke keadaan error lewat remount dengan cloud galat.
    cloud.galat = Exception('jaringan putus');
    // RefreshIndicator sulit dipicu; pakai remount penuh.
    await tester.pumpWidget(const SizedBox());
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
    expect(find.text('Paket'), findsNothing);
    expect(tester.takeException(), isNull);
    cloud2.galat = null;
    final coba = find.textContaining('Coba');
    expect(coba, findsWidgets);
    await tester.tap(coba.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Paket'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('premium aktif: status tampil, tab tetap bisa switch', (
    tester,
  ) async {
    await mount(tester, _info(aktif: true), skala: 2.0);
    expect(find.textContaining('Premium Aktif'), findsWidgets);
    await ketukTab(tester, 'Benefit');
    await ketukTab(tester, 'Paket');
    expect(tester.takeException(), isNull);
  });
}
