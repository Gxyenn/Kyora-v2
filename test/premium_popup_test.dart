import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/premium_popup.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/popup_premium.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _hari = 86400000;
final _sekarang = DateTime.now().millisecondsSinceEpoch;

PremiumInfo _info({
  bool aktif = true,
  int? until,
  int? startedAt,
  List<Map<String, dynamic>> history = const [],
  List<Map<String, dynamic>> events = const [],
}) => PremiumInfo.fromJson({
  'active': aktif,
  'until': until ?? (aktif ? _sekarang + 30 * _hari : 0),
  'started_at': startedAt ?? _sekarang - 3600000,
  'package_name': aktif ? '1 Bulan' : '',
  'payment_mode': 'midtrans',
  'midtrans_siap': true,
  'packages': [
    {
      'id': '1m',
      'name': '1 Bulan',
      'price': 10000,
      'duration_days': 30,
      'duration_label': '30 hari',
      'bonus_kyrstal': 1000,
    },
  ],
  'history': history,
  'events': events,
});

Map<String, dynamic> _event(
  String id,
  String source, {
  bool premiumBefore = false,
  int? createdAt,
  String packageName = '',
  int durationDays = 0,
  String fromName = '',
}) => {
  'id': id,
  'source': source,
  'premium_before': premiumBefore,
  'until': _sekarang + 30 * _hari,
  'package_name': packageName,
  'duration_days': durationDays,
  'from_name': fromName,
  'created_at': createdAt ?? _sekarang - 3600000,
};

Map<String, dynamic> _approved(String id, {int? decidedAt}) => {
  'id': id,
  'package_name': '1 Bulan',
  'amount': 10000,
  'status': 'approved',
  'created_at': _sekarang - _hari,
  'decided_at': decidedAt ?? _sekarang - 3600000,
};

StatusPremiumTerakhir _baseline({required bool aktif}) => StatusPremiumTerakhir(
  until: aktif ? _sekarang + 10 * _hari : 0,
  pada: _sekarang - 2 * 3600000,
);

class _Cloud extends CloudApi {
  _Cloud(this.info);
  PremiumInfo info;

  @override
  Future<PremiumInfo> premiumInfo() async => info;

  @override
  Future<UserProfile> me() async => UserProfile.fromJson({
    'id': 'user-a',
    'name': 'Nakama',
    'email': 'a@example.test',
    'premium_until': info.until,
    'premium_aktif': info.active,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('empat aturan owner', () {
    test('bolehTampilPopupPremium: beli/gift-belum/gift-sudah/claim', () {
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.beli,
          premiumSebelum: false,
        ),
        isTrue,
      );
      // Beli tetap tampil walau sudah Premium (perpanjang).
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.beli,
          premiumSebelum: true,
        ),
        isTrue,
      );
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.gift,
          premiumSebelum: false,
        ),
        isTrue,
      );
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.gift,
          premiumSebelum: true,
        ),
        isFalse,
      );
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.claim,
          premiumSebelum: false,
        ),
        isFalse,
      );
      expect(
        bolehTampilPopupPremium(
          SumberPerolehanPremium.claim,
          premiumSebelum: true,
        ),
        isFalse,
      );
    });

    test('beli disetujui (Midtrans/manual) -> popup + bonus paket', () {
      final hasil = putuskanPopupPremium(
        info: _info(history: [_approved('trx-1')]),
        baseline: _baseline(aktif: false),
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup?.sumber, SumberPerolehanPremium.beli);
      expect(hasil.popup?.kunci, 'beli:trx-1');
      expect(hasil.popup?.labelChip, 'Paket 1 Bulan');
      expect(hasil.popup?.bonusKyrstal, 1000);
      expect(hasil.tandai, contains('beli:trx-1'));
    });

    test('beli saat sudah Premium (perpanjang) -> tetap popup', () {
      final hasil = putuskanPopupPremium(
        info: _info(history: [_approved('trx-2')]),
        baseline: _baseline(aktif: true),
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup?.sumber, SumberPerolehanPremium.beli);
    });

    test('gift dari teman, penerima belum Premium -> popup', () {
      final hasil = putuskanPopupPremium(
        info: _info(),
        baseline: _baseline(aktif: false),
        sudah: const {},
        sekarang: _sekarang,
        giftEventId: 'gift:abc',
        dariNama: 'Budi',
      );
      expect(hasil.popup?.sumber, SumberPerolehanPremium.gift);
      expect(hasil.popup?.kunci, 'gift:abc');
      expect(hasil.popup?.labelChip, 'Gift dari Budi');
      expect(hasil.popup?.bonusKyrstal, 0);
    });

    test('gift saat penerima sudah Premium -> tidak popup', () {
      final hasil = putuskanPopupPremium(
        info: _info(until: _sekarang + 40 * _hari),
        baseline: _baseline(aktif: true),
        sudah: const {},
        sekarang: _sekarang,
        giftEventId: 'gift:abc',
        dariNama: 'Budi',
      );
      expect(hasil.popup, isNull);
      // Peristiwanya tetap dicatat supaya tidak dinilai ulang.
      expect(hasil.tandai, contains('gift:abc'));
    });

    test('gift setelah Premium kedaluwarsa -> popup (belum Premium)', () {
      final hasil = putuskanPopupPremium(
        info: _info(),
        // Catatan dibuat saat masih Premium, tapi until-nya sudah lewat
        // sebelum gift masuk.
        baseline: StatusPremiumTerakhir(
          until: _sekarang - _hari,
          pada: _sekarang - 2 * _hari,
        ),
        sudah: const {},
        sekarang: _sekarang,
        giftEventId: 'gift:abc',
      );
      expect(hasil.popup?.sumber, SumberPerolehanPremium.gift);
    });

    test('gift offline terdeteksi dari transisi status -> popup', () {
      final hasil = putuskanPopupPremium(
        info: _info(),
        baseline: _baseline(aktif: false),
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup?.sumber, SumberPerolehanPremium.gift);
      expect(hasil.popup?.kunci, startsWith('gift-transisi:'));
    });

    test('claim giveaway -> tidak popup walau transisi aktif', () {
      final hasil = putuskanPopupPremium(
        info: _info(),
        baseline: _baseline(aktif: false),
        sudah: const {},
        sekarang: _sekarang,
        klaimBaru: true,
      );
      expect(hasil.popup, isNull);
      expect(hasil.tandai, isNotEmpty);
    });

    test('baseline basi/periode lama tidak disalahartikan gift', () {
      final hasil = putuskanPopupPremium(
        info: _info(
          startedAt: _sekarang - 60 * _hari,
          until: _sekarang + 30 * _hari,
        ),
        baseline: StatusPremiumTerakhir(until: 0, pada: _sekarang - 90 * _hari),
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup, isNull);
    });

    test('pemeriksaan pertama tanpa baseline: transisi tidak dirayakan', () {
      final hasil = putuskanPopupPremium(
        info: _info(),
        baseline: null,
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup, isNull);
    });
  });

  group('peristiwa server (premium_events)', () {
    // Baseline sengaja "sudah Premium": keputusan harus datang dari
    // catatan server, bukan status perangkat ini (lintas perangkat).
    HasilPutusanPopupPremium putus(List<Map<String, dynamic>> events) =>
        putuskanPopupPremium(
          info: _info(events: events),
          baseline: _baseline(aktif: true),
          sudah: const {},
          sekarang: _sekarang,
        );

    test('claim di perangkat lain -> tidak popup di sini', () {
      final hasil = putus([_event('claim:g1:user-a', 'claim')]);
      expect(hasil.popup, isNull);
      expect(hasil.tandai, contains('claim:g1:user-a'));
    });

    test('gift saat belum Premium -> popup walau baseline perangkat aktif', () {
      final hasil = putus([_event('gift:g2', 'gift', fromName: 'Budi')]);
      expect(hasil.popup?.sumber, SumberPerolehanPremium.gift);
      expect(hasil.popup?.labelChip, 'Gift dari Budi');
    });

    test('gift saat sudah Premium -> tidak popup', () {
      final hasil = putus([_event('gift:g3', 'gift', premiumBefore: true)]);
      expect(hasil.popup, isNull);
    });

    test('beli -> popup + bonus, walau sudah Premium sebelumnya', () {
      final hasil = putus([
        _event(
          'beli:trx-9',
          'beli',
          premiumBefore: true,
          packageName: '1 Bulan',
          durationDays: 30,
        ),
      ]);
      expect(hasil.popup?.sumber, SumberPerolehanPremium.beli);
      expect(hasil.popup?.bonusKyrstal, 1000);
    });

    test('peristiwa lama (>3 hari) tidak dirayakan, tetap ditandai', () {
      final hasil = putus([
        _event('gift:g4', 'gift', createdAt: _sekarang - 4 * _hari),
      ]);
      expect(hasil.popup, isNull);
      expect(hasil.tandai, contains('gift:g4'));
    });
  });

  group('tidak berulang', () {
    test('transaksi yang sudah ditandai tidak popup lagi', () {
      final hasil = putuskanPopupPremium(
        info: _info(history: [_approved('trx-1')]),
        baseline: _baseline(aktif: true),
        sudah: const {'beli:trx-1'},
        sekarang: _sekarang,
      );
      expect(hasil.popup, isNull);
    });

    test('gift yang sudah ditandai tidak popup lagi', () {
      // Penilaian pertama menandai kunci peristiwa push sekaligus
      // kunci transisinya, jadi penilaian ulang tidak memunculkan lagi.
      final hasil = putuskanPopupPremium(
        info: _info(),
        baseline: _baseline(aktif: false),
        sudah: {'gift:abc', 'gift-transisi:${_sekarang + 30 * _hari}'},
        sekarang: _sekarang,
        giftEventId: 'gift:abc',
      );
      expect(hasil.popup, isNull);
    });

    test('pembelian lama (>3 hari) tidak dirayakan', () {
      final hasil = putuskanPopupPremium(
        info: _info(
          history: [_approved('trx-lama', decidedAt: _sekarang - 4 * _hari)],
        ),
        baseline: _baseline(aktif: true),
        sudah: const {},
        sekarang: _sekarang,
      );
      expect(hasil.popup, isNull);
    });
  });

  group('AppState.periksaPopupPremium', () {
    late SharedPreferences prefs;
    late _Cloud cloud;
    late AppState app;

    Future<void> siapkan(PremiumInfo info, {bool baselineAktif = false}) async {
      SharedPreferences.setMockInitialValues({
        'premium_popup_status_user-a':
            '{"until":${baselineAktif ? _sekarang + 10 * _hari : 0},'
            '"pada":${_sekarang - 2 * 3600000}}',
      });
      prefs = await SharedPreferences.getInstance();
      cloud = _Cloud(info);
      app = AppState(prefs, cloud: cloud);
      app.user = UserProfile.fromJson({
        'id': 'user-a',
        'name': 'Nakama',
        'email': 'a@example.test',
        'premium_until': baselineAktif ? _sekarang + 10 * _hari : 0,
      });
      addTearDown(app.dispose);
    }

    test('beli: popup sekali, tutup tidak muncul lagi', () async {
      await siapkan(_info(history: [_approved('trx-1')]));
      await app.periksaPopupPremium();
      expect(app.premiumPopup?.kunci, 'beli:trx-1');
      // Dedup tercatat persisten sebelum popup ditutup.
      expect(
        prefs.getStringList('premium_popup_sudah_user-a'),
        contains('beli:trx-1'),
      );
      app.tutupPopupPremium();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(app.premiumPopup, isNull);
      await app.periksaPopupPremium();
      expect(app.premiumPopup, isNull);
    });

    test('gift-belum-Premium dari push: popup', () async {
      await siapkan(_info());
      await app.periksaPopupPremium(
        giftEventId: 'gift:abc',
        dariNama: 'Budi',
        premiumSebelum: false,
      );
      expect(app.premiumPopup?.sumber, SumberPerolehanPremium.gift);
    });

    test('gift-sudah-Premium dari push: tidak popup', () async {
      await siapkan(_info(until: _sekarang + 40 * _hari), baselineAktif: true);
      await app.periksaPopupPremium(
        giftEventId: 'gift:abc',
        dariNama: 'Budi',
        premiumSebelum: true,
      );
      expect(app.premiumPopup, isNull);
    });

    test('claim: penanda klaim menekan popup transisi', () async {
      await siapkan(_info());
      await app.tandaiKlaimPremiumMulai();
      await app.tandaiKlaimPremiumSelesai(berhasil: true);
      expect(app.premiumPopup, isNull);
      // Baseline sudah aktif: pemeriksaan berikutnya juga diam.
      await app.periksaPopupPremium();
      expect(app.premiumPopup, isNull);
    });
  });

  group('widget popup', () {
    Future<void> tampilkan(WidgetTester tester, PopupPremiumData data) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: inner!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => tampilPopupPremium(context, data),
                  child: const Text('buka'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
    }

    testWidgets('beli: segel terbuka, chip paket, bonus, tombol tutup', (
      tester,
    ) async {
      await tampilkan(
        tester,
        PopupPremiumData(
          kunci: 'beli:trx-1',
          sumber: SumberPerolehanPremium.beli,
          berlakuSampai: _sekarang + 30 * _hari,
          labelChip: 'Paket 1 Bulan',
          bonusKyrstal: 1000,
        ),
      );
      expect(find.text('SEGEL TERBUKA'), findsOneWidget);
      expect(find.text('Premium Aktif!'), findsOneWidget);
      expect(
        find.text('Pembayaranmu sudah disetujui. Fitur Premium kini terbuka.'),
        findsOneWidget,
      );
      expect(find.text('Paket 1 Bulan'), findsOneWidget);
      expect(find.text('+1.000 Kyrstal bonus'), findsOneWidget);
      expect(find.text('3× XP per menit'), findsOneWidget);
      await tester.ensureVisible(find.text('Mulai Nikmati'));
      await tester.pump();
      await tester.tap(find.text('Mulai Nikmati'));
      await tester.pumpAndSettle();
      expect(find.text('Premium Aktif!'), findsNothing);
    });

    testWidgets('gift: teks pemberi, tanpa bonus', (tester) async {
      await tampilkan(
        tester,
        PopupPremiumData(
          kunci: 'gift:abc',
          sumber: SumberPerolehanPremium.gift,
          berlakuSampai: _sekarang + 7 * _hari,
          labelChip: 'Gift dari Budi',
        ),
      );
      expect(
        find.text('Temanmu memberimu Premium. Fitur Premium kini terbuka.'),
        findsOneWidget,
      );
      expect(find.text('Gift dari Budi'), findsOneWidget);
      expect(find.textContaining('Kyrstal bonus'), findsNothing);
      await tester.ensureVisible(find.text('Mulai Nikmati'));
      await tester.pump();
      await tester.tap(find.text('Mulai Nikmati'));
      await tester.pumpAndSettle();
      expect(find.text('Premium Aktif!'), findsNothing);
    });
  });
}
