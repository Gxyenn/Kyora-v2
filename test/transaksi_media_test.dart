import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:kyora/core/qris.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/panel_trx_screen.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uuid = '123e4567-e89b-12d3-a456-426614174000';
const _uuid2 = '123e4567-e89b-12d3-a456-426614174001';

CloudApi _api(List<http.Request> requests) => CloudApi(
  baseUrl: 'https://kyora-backend.test/functions/v1/kyora',
  appToken: 'test',
  client: MockClient((r) async {
    requests.add(r);
    return http.Response('{"data":{}}', 200);
  }),
);

class _FakeCloud extends CloudApi {
  _FakeCloud() : super(baseUrl: 'https://x.test', appToken: 't');
  int requestsCalls = 0;
  int subsCalls = 0;
  String? decidedId;
  bool? decidedApprove;

  PremiumHistory _r(String id, String source, String proof) =>
      PremiumHistory.fromJson({
        'id': id,
        'name': 'Pembeli $id',
        'package_name': '1 Bulan',
        'amount': 12000,
        'duration_days': 30,
        'status': 'pending',
        'source': source,
        'proof_url': proof,
      });

  @override
  Future<List<PremiumHistory>> premiumRequests({
    String status = 'pending',
    String query = '',
  }) async {
    requestsCalls++;
    return [
      _r('manual1', 'manual', 'https://x.test/media/$_uuid.jpg'),
      _r('mid1', 'midtrans', 'https://x.test/media/$_uuid2.jpg'),
      _r('tanpabukti', 'manual', ''),
    ];
  }

  @override
  Future<List<PremiumSubscriber>> premiumSubscribers({
    String query = '',
  }) async {
    subsCalls++;
    return const [];
  }

  @override
  Future<Json> kelolaPremium() async => {'packages': [], 'reward': {}};

  @override
  Future<bool> premiumMode({bool? baru}) async => true;

  @override
  Future<void> premiumPutuskan(
    String id, {
    required bool setuju,
    String alasan = '',
  }) async {
    decidedId = id;
    decidedApprove = setuju;
  }
}

void main() {
  group('ekstrakMediaId', () {
    test('URL media, ekstensi, query, dan UUID polos', () {
      expect(ekstrakMediaId('https://s.test/media/$_uuid.jpg'), _uuid);
      expect(ekstrakMediaId('/media/$_uuid'), _uuid);
      expect(ekstrakMediaId('https://s.test/media/$_uuid.png?v=1'), _uuid);
      expect(ekstrakMediaId(_uuid.toUpperCase()), _uuid);
    });
    test('bukan media server -> null', () {
      expect(ekstrakMediaId('https://lh3.googleusercontent.com/a/x'), isNull);
      expect(ekstrakMediaId('https://s.test/foto/$_uuid.jpg'), isNull);
      expect(ekstrakMediaId(''), isNull);
      expect(ekstrakMediaId(null), isNull);
    });
  });

  group('cleanup media draf', () {
    test('hapusMediaBatch POST /media/hapus hanya ID server, dedup', () async {
      final requests = <http.Request>[];
      final api = _api(requests);
      await api.hapusMediaBatch([
        'https://s.test/media/$_uuid.jpg',
        'https://s.test/media/$_uuid.jpg',
        'https://google.test/foto.jpg',
        _uuid2,
      ]);
      expect(requests, hasLength(1));
      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, endsWith('/media/hapus'));
      expect(jsonDecode(requests.single.body), {
        'ids': [_uuid, _uuid2],
      });
      api.dispose();
    });

    test(
      'hapusMedia DELETE /media/<id>; non-server tidak ada request',
      () async {
        final requests = <http.Request>[];
        final api = _api(requests);
        await api.hapusMedia('https://s.test/media/$_uuid.webp');
        await api.hapusMedia('https://google.test/foto.jpg');
        api.hapusDiLatar('https://google.test/foto.jpg');
        api.hapusSemuaDiLatar(const ['bukan-media']);
        await Future<void>.delayed(Duration.zero);
        expect(requests, hasLength(1));
        expect(requests.single.method, 'DELETE');
        expect(requests.single.url.path, endsWith('/media/$_uuid'));
        api.dispose();
      },
    );
  });

  group('baca QR dari foto galeri', () {
    const payload =
        '00020101021226670018ID.CO.DANA.WWW01189360091530212345670209'
        '1234567890303UMI51440014ID.CO.QRIS.WWW0215ID20200101000010303UMI'
        '5204541153033605405120005802ID5910KYORA TEST6007JAKARTA610510110'
        '62070703A016304ABCD';

    // QR dengan quiet zone putih seperti QRIS asli/foto galeri.
    Future<Uint8List> qrPng(double ukuran) async {
      final data = await QrPainter(
        data: payload,
        version: QrVersions.auto,
        gapless: true,
      ).toImageData(ukuran);
      final qr = img.decodePng(data!.buffer.asUint8List())!;
      final kanvas = img.Image(
        width: qr.width + 120,
        height: qr.height + 120,
      );
      img.fill(kanvas, color: img.ColorRgb8(255, 255, 255));
      img.compositeImage(kanvas, qr, dstX: 60, dstY: 60);
      return Uint8List.fromList(img.encodePng(kanvas));
    }

    testWidgets('QR polos terbaca persis', (tester) async {
      final hasil = await tester.runAsync(() async {
        final png = await qrPng(720);
        return bacaQrDariBytes(png);
      });
      expect(hasil, payload);
    });

    testWidgets('screenshot besar dengan QR di tengah terbaca', (tester) async {
      final hasil = await tester.runAsync(() async {
        final qr = img.decodePng(await qrPng(720))!;
        final layar = img.Image(width: 1080, height: 2400);
        img.fill(layar, color: img.ColorRgb8(20, 20, 30));
        img.compositeImage(layar, qr, dstX: 120, dstY: 700);
        final png = Uint8List.fromList(img.encodePng(layar));
        return bacaQrDariBytes(png);
      });
      expect(hasil, payload);
    });

    test('gambar tanpa QR / bytes rusak -> null', () {
      final kosong = img.Image(width: 400, height: 400);
      img.fill(kosong, color: img.ColorRgb8(255, 255, 255));
      expect(
        bacaQrDariBytes(Uint8List.fromList(img.encodePng(kosong))),
        isNull,
      );
      expect(bacaQrDariBytes(Uint8List.fromList([1, 2, 3])), isNull);
    });
  });

  testWidgets(
    'panel: mode manual -> subtab Review terpisah, setujui, auto-refresh '
    '15 detik + resume',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cloud = _FakeCloud();
      final app = AppState(prefs, cloud: cloud)
        ..user = UserProfile.fromJson({
          'id': 'owner',
          'email': 'gxyenndev@gmail.com',
        });
      addTearDown(app.dispose);

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: const MaterialApp(home: PanelTrxScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Subtab Review paling depan dan langsung terbuka saat mode manual;
      // hanya bukti manual yang tampil (Midtrans & tanpa bukti disaring).
      expect(find.text('Review'), findsOneWidget);
      expect(find.text('Pembeli manual1'), findsOneWidget);
      expect(find.text('Pembeli mid1'), findsNothing);
      expect(find.text('Pembeli tanpabukti'), findsNothing);
      expect(find.text('Setujui'), findsOneWidget);
      expect(find.text('Tolak'), findsOneWidget);

      await tester.tap(find.text('Setujui'));
      await tester.pump();
      await tester.pump();
      expect(cloud.decidedId, 'manual1');
      expect(cloud.decidedApprove, isTrue);

      // Auto-refresh 15 detik memuat ulang transaksi + pelanggan.
      final reqSebelum = cloud.requestsCalls;
      final subSebelum = cloud.subsCalls;
      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(cloud.requestsCalls, greaterThan(reqSebelum));
      expect(cloud.subsCalls, greaterThan(subSebelum));

      // Resume dari latar belakang juga memuat ulang.
      final req2 = cloud.requestsCalls;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(cloud.requestsCalls, greaterThan(req2));

      // Kelola: kartu mode pembayaran + upload foto QRIS.
      await tester.tap(find.text('Kelola'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Mode Pembayaran'), findsOneWidget);
      expect(find.text('DANA Business'), findsOneWidget);
      expect(find.text('Upload Foto QRIS DANA Business'), findsOneWidget);
      expect(
        find.text(
          'Pembayaran manual: setujui bukti di tab Monitoring, bagian Review.',
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
    },
  );
}
