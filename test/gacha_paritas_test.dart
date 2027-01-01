import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/suara_gacha.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/widgets/gacha_koleksi.dart';
import 'package:kyora/ui/widgets/gacha_panggung.dart';
import 'package:kyora/ui/widgets/gacha_ui.dart';
import 'package:kyora/ui/widgets/warna_nama.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bunyi kartu gacha (SuaraGacha Kotlin)', () {
    test('personal: Imortal tanpa bunyi, Mythic pakai legendaris', () {
      expect(bunyiKartuPersonal('imortal'), isNull);
      expect(bunyiKartuPersonal('mythic'), 'kartuLegendaris');
      expect(bunyiKartuPersonal('legendaris'), 'kartuLegendaris');
      expect(bunyiKartuPersonal('epik'), 'kartuEpik');
      expect(bunyiKartuPersonal('basic'), 'kartu');
      expect(bunyiKartuPersonal('super'), 'kartu');
    });

    test('clan: Mythic angin+legendaris, Imortal tanpa bunyi', () {
      expect(bunyiKartuClan('M'), ['mulaiAngin', 'kartuLegendaris']);
      expect(bunyiKartuClan('I'), isEmpty);
      expect(bunyiKartuClan('L'), ['kartuLegendaris']);
      expect(bunyiKartuClan('E'), ['kartuEpik']);
      expect(bunyiKartuClan('C'), ['kartu']);
      expect(bunyiKartuClan('R'), ['kartu']);
    });

    test('metode diteruskan ke MethodChannel kyora/gacha-suara', () async {
      final panggilan = <String>[];
      const channel = MethodChannel('kyora/gacha-suara-test');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            panggilan.add(call.method);
            return null;
          });
      final suara = SuaraGacha(channel);
      suara.mulaiIsi();
      suara.hentikanIsi();
      suara.ledakan();
      putarBunyiKartuClan(suara, 'M');
      suara.hentikanAngin();
      suara.lepas();
      suara.kartu(); // setelah lepas: tidak dikirim lagi
      await Future<void>.delayed(Duration.zero);
      expect(panggilan, [
        'mulaiIsi',
        'hentikanIsi',
        'ledakan',
        'mulaiAngin',
        'kartuLegendaris',
        'hentikanAngin',
        'lepas',
      ]);
    });
  });

  group('wakil warna nama = warna tengah palet', () {
    test('basic satu warna, epik dan legendaris tengah', () {
      expect(wakilWarnaNama('vb003'), const Color(0xFFFF4F6D));
      expect(wakilWarnaNama('ve001'), const Color(0xFFFEB47B));
      expect(wakilWarnaNama('vl001'), const Color(0xFFFFC300));
      expect(wakilWarnaNama('tidak-ada'), isNull);
      expect(wakilWarnaNama(null), isNull);
    });
  });

  group('segmen emote & sampel palet nama', () {
    test('emote dipisah dari huruf, keycap ikut emote', () {
      expect(segmenEmoteNama('Gxyenn'), [('Gxyenn', false)]);
      expect(segmenEmoteNama('Gxyenn🔥'), [('Gxyenn', false), ('🔥', true)]);
      expect(segmenEmoteNama('🔥Gxyenn✨'), [
        ('🔥', true),
        ('Gxyenn', false),
        ('✨', true),
      ]);
      expect(segmenEmoteNama('A1️⃣B'), [
        ('A', false),
        ('1️⃣', true),
        ('B', false),
      ]);
    });

    test('gradasi pas selebar nama: ujung = warna pertama & terakhir', () {
      const palet = [Color(0xFFFF0000), Color(0xFF00FF00), Color(0xFF0000FF)];
      expect(sampelPaletNama(palet, 0, 0), palet.first);
      expect(sampelPaletNama(palet, 1, 0), palet.last);
      expect(sampelPaletNama(palet, .5, 0), palet[1]);
    });
  });

  group('warna clan dari id (hashCode Java)', () {
    test('palet floorMod hash', () {
      // hashCode Java: clan1=94742683 (%5=3 emas), abc=96354 (%5=4),
      // xyz-123=-1590521858 (floorMod 5 = 2).
      expect(warnaClanDariId('clan1'), const Color(0xFFF5B301));
      expect(warnaClanDariId('abc'), const Color(0xFFF43F5E));
      expect(warnaClanDariId('xyz-123'), const Color(0xFF14B8A6));
      expect(warnaClanDariId(''), const Color(0xFF7052E8));
    });
  });

  group('warna kustom Imortal', () {
    test('hex + parse kode w=', () {
      expect(hexWarnaGacha(const Color(0xFF7DD3FC)), '7DD3FC');
      expect(warnaKustomImortal('gi001,w=FFFFFF-7DD3FC-A78BFA-FDE68A'), const [
        Color(0xFFFFFFFF),
        Color(0xFF7DD3FC),
        Color(0xFFA78BFA),
        Color(0xFFFDE68A),
      ]);
      expect(warnaKustomImortal('gi001'), isNull);
      expect(warnaKustomImortal('gi001,w=ZZZZZZ-000000-000000-000000'), isNull);
    });
  });

  group('panel jaminan gacha', () {
    testWidgets('menampilkan pity Legendaris dan Mythic', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PanelJaminan(
              baris: [
                (
                  label: 'Legendaris',
                  nilai: 12,
                  maks: 50,
                  warna: Color(0xFFF5B301),
                ),
                (
                  label: 'Mythic',
                  nilai: 556,
                  maks: 2000,
                  warna: Color(0xFFFF4D6D),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('12 / 50'), findsOneWidget);
      expect(find.text('556 / 2.000'), findsOneWidget);
    });
  });

  group('koleksi di Edit Profil', () {
    late AppState app;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      app = AppState(await SharedPreferences.getInstance());
    });

    Widget bungkus(Widget anak) => ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: anak)),
      ),
    );

    KyrstalInfo infoBorder(List<Map<String, Object?>> kolam, String pasang) =>
        KyrstalInfo.fromJson({
          'saldo': 0,
          'terpasang': pasang,
          'kolam': kolam,
          'warna': {'kolam': [], 'terpasang': ''},
        });

    testWidgets('border kosong: teks persis Kotlin', (tester) async {
      await tester.pumpWidget(
        bungkus(KoleksiBorderGacha(infoAwal: infoBorder([], ''))),
      );
      expect(
        find.text('Belum ada border. Summon untuk mengoleksi border.'),
        findsOneWidget,
      );
    });

    testWidgets('Imortal dipakai: editor warna 4 slot tampil', (tester) async {
      await tester.pumpWidget(
        bungkus(
          KoleksiBorderGacha(
            infoAwal: infoBorder([
              {'id': 'gi001', 'raritas': 'imortal', 'jumlah': 1},
              {'id': 'kb001', 'raritas': 'basic', 'jumlah': 2},
            ], 'gi001'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Warna Dewa Angin Abadi'), findsOneWidget);
      expect(find.text('Inti cahaya'), findsOneWidget);
      expect(find.text('Sayap tengah'), findsOneWidget);
      expect(find.text('Sayap luar'), findsOneWidget);
      expect(find.text('Kilau'), findsOneWidget);
      expect(find.text('✓ Tersimpan'), findsOneWidget);
      expect(find.text('Setel ulang'), findsOneWidget);
      expect(find.text('Dewa Angin Abadi'), findsOneWidget);
    });

    testWidgets('warna kosong: pratinjau tanpa warna + teks kosong', (
      tester,
    ) async {
      await tester.pumpWidget(
        bungkus(
          KoleksiWarnaGacha(
            infoAwal: InfoWarna.fromJson({'kolam': [], 'terpasang': ''}),
          ),
        ),
      );
      expect(find.text('Tanpa warna khusus'), findsOneWidget);
      expect(
        find.text('Belum ada warna. Summon untuk mengoleksi warna nama.'),
        findsOneWidget,
      );
    });

    testWidgets('warna terpasang: pratinjau nama gaya + label raritas', (
      tester,
    ) async {
      await tester.pumpWidget(
        bungkus(
          KoleksiWarnaGacha(
            infoAwal: InfoWarna.fromJson({
              'kolam': [
                {'id': 've001', 'raritas': 'epik', 'jumlah': 1},
              ],
              'terpasang': 've001',
            }),
          ),
        ),
      );
      expect(find.text('Senja Bali · Epik'), findsOneWidget);
      expect(
        find.textContaining('Ketuk warna untuk memakainya'),
        findsOneWidget,
      );
      expect(find.text('✓'), findsOneWidget);
    });
  });

  group('kartu koleksi clan (Kelola)', () {
    ClanGachaItem item({bool equipped = false}) => ClanGachaItem.fromJson({
      'id': 'e1',
      'kind': 'emblem',
      'name': 'Mata Naga',
      'rarity': 'E',
      'color_hex': '#A66BFF',
      'icon': 'perisai',
      'owned': true,
      'equipped': equipped,
    });

    testWidgets('pil Pasang untuk Leader/Vice, Dimiliki untuk member', (
      tester,
    ) async {
      var dipasang = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                Expanded(
                  child: KartuKoleksiClan(
                    item: item(),
                    canManage: true,
                    memasang: false,
                    onPasang: () => dipasang++,
                  ),
                ),
                Expanded(
                  child: KartuKoleksiClan(
                    item: item(),
                    canManage: false,
                    memasang: false,
                    onPasang: () => dipasang++,
                  ),
                ),
                Expanded(
                  child: KartuKoleksiClan(
                    item: item(equipped: true),
                    canManage: true,
                    memasang: false,
                    onPasang: () => dipasang++,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Epik · Emblem'), findsNWidgets(3));
      expect(find.text('Pasang'), findsOneWidget);
      expect(find.text('Dimiliki'), findsOneWidget);
      expect(find.text('Dipakai'), findsOneWidget);
      await tester.tap(find.text('Pasang'));
      expect(dipasang, 1);
    });
  });
}
