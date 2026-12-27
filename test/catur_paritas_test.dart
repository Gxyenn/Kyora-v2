import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/catur.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/game_models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/catur_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _pemain(String id, String nama) => {
  'id': id,
  'nama': nama,
  'handle': nama.toLowerCase(),
  'avatar_url': '',
  'avatar_frame': '',
  'role': '',
  'tag': '',
  'is_developer': false,
  'dev_tag_style': '',
  'admin_tag_style': '',
};

/// Room persis bentuk backend: giliran/pemenang = user ID, langkah
/// 4 huruf terdedup.
RoomGame _room({
  String id = 'r1',
  String mode = 'room',
  String? peran = 'tuan',
  bool untukSaya = false,
  bool adaTamu = true,
  bool adaMain = true,
  String fen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
  String? giliran = 'u1',
  bool skak = false,
  List<String> langkah = const ['e2e3', 'e2e4', 'd2d4'],
  String terakhir = '',
  List<String> riwayat = const [],
  String? alasan,
  String? pemenang,
  int waktuTuanMs = 600000,
  int waktuTamuMs = 600000,
  List<Map<String, Object?>> pesan = const [],
}) => RoomGame.fromJson({
  'id': id,
  'mode': mode,
  'tuan': _pemain('u1', 'Ani'),
  'tamu': adaTamu ? _pemain('u2', 'Budi') : null,
  'diajak': null,
  'peran_saya': peran,
  'untuk_saya': untukSaya,
  'main': adaMain
      ? {
          'fen': fen,
          'giliran': giliran,
          'skak': skak,
          'langkah': langkah,
          'terakhir': terakhir,
          'selesai': alasan == null
              ? null
              : {'alasan': alasan, 'pemenang': pemenang},
          'riwayat': riwayat,
          'waktu_tuan_ms': waktuTuanMs,
          'waktu_tamu_ms': waktuTamuMs,
          'sisa_ms': waktuTuanMs,
        }
      : null,
  'penonton': const [],
  'pesan': pesan,
});

class _CloudCatur extends CloudApi {
  List<RoomGame> daftar = const [];
  RoomGame? lihatHasil;
  RoomGame? jalanHasil;
  RoomGame? chatHasil;
  final List<(String, String, String, String)> jalanTercatat = [];
  final List<(String, String, bool)> chatTercatat = [];
  final List<String> keluarTercatat = [];
  final List<String> gabungTercatat = [];
  final List<(String, bool)> buatTercatat = [];

  @override
  Future<List<RoomGame>> gameDaftar() async => daftar;

  @override
  Future<RoomGame> gameLihat(String id) async => lihatHasil ?? _room(id: id);

  @override
  Future<RoomGame> gameBuat({String ajak = '', bool cari = false}) async {
    buatTercatat.add((ajak, cari));
    return _room(mode: cari ? 'cari' : 'room', adaTamu: false, adaMain: false);
  }

  @override
  Future<void> gameGabung(String id) async => gabungTercatat.add(id);

  @override
  Future<void> gameKeluar(String id) async => keluarTercatat.add(id);

  @override
  Future<RoomGame> gameJalan(
    String id,
    String dari,
    String ke, [
    String promosi = '',
  ]) async {
    jalanTercatat.add((id, dari, ke, promosi));
    return jalanHasil ?? _room(id: id);
  }

  @override
  Future<RoomGame> gameChat(
    String id,
    String teks, {
    bool emote = false,
  }) async {
    chatTercatat.add((id, teks, emote));
    return chatHasil ?? _room(id: id, riwayat: const ['e4']);
  }

  @override
  Future<HasilSuaraGame> gameDengarSuara(String id, int sejak) async {
    // Long-poll: jangan berputar kencang di test.
    await Future<void>.delayed(const Duration(seconds: 30));
    return HasilSuaraGame.fromJson({'n': 0, 'suara': const []});
  }

  @override
  Future<List<SaranTag>> mentionSuggestions(
    String query, {
    String? clanId,
  }) async => const [];
}

Future<AppState> _app(_CloudCatur cloud) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return AppState(prefs, cloud: cloud);
}

Widget _bungkus(AppState app, Widget anak) =>
    ChangeNotifierProvider<AppState>.value(
      value: app,
      child: MaterialApp(
        theme: K.theme,
        home: KyoraDimensScope(
          dimens: KyoraDimens.hitung(800),
          child: KyoraBackdrop(child: anak),
        ),
      ),
    );

Future<void> _pasangLanskap(
  WidgetTester tester,
  AppState app,
  Widget anak,
) async {
  tester.view.physicalSize = const Size(800, 360);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_bungkus(app, anak));
  await tester.pump();
}

/// Ketuk petak papan (sisi putih di bawah).
Future<void> _ketukPetak(WidgetTester tester, String petak) async {
  final rect = tester.getRect(find.byKey(const ValueKey('papan-catur')));
  final s = (rect.width - 16) / 8;
  final file = petak.codeUnitAt(0) - 97;
  final rank = petak.codeUnitAt(1) - 48;
  await tester.tapAt(
    rect.topLeft + Offset(8 + (file + 0.5) * s, 8 + (8 - rank + 0.5) * s),
  );
  await tester.pump();
}

Future<void> _tutup(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 31));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tema + emote persis Kotlin', () {
    test('5 tema papan, 6 latar, bawaan Kayu + Arena', () {
      expect(temaPapanCatur.map((t) => t.nama), [
        'Neon',
        'Emas',
        'Zamrud',
        'Laut',
        'Kayu',
      ]);
      expect(temaPapanCatur[papanKayuCatur].terang, const Color(0xFFF2D9B1));
      expect(temaPapanCatur[papanKayuCatur].gelap, const Color(0xFFA8693D));
      expect(temaPapanCatur[0].aksen, const Color(0xFFC084FC));
      expect(temaPapanCatur[0].bingkai, const Color(0xFF2A1458));
      expect(temaLatarCatur.map((t) => t.nama), [
        'Kyora',
        'Galaksi',
        'Hutan',
        'Bara',
        'Hitam',
        'Arena',
      ]);
      expect(temaLatarCatur[latarArenaCatur].warna, const [
        Color(0xFF3A2619),
        Color(0xFF17100C),
        Color(0xFF0B0807),
      ]);
      expect(jepitIndeksTema(null, papanKayuCatur, 5), 4);
      expect(jepitIndeksTema(99, 0, 5), 4);
      expect(jepitIndeksTema(-3, 0, 5), 0);
    });

    test('12 emote lempar + cari dari teks pesan', () {
      expect(emoteLemparCatur.length, 12);
      expect(cariEmoteCatur('lempar:sandal').reaksi, 'PLAK!');
      expect(cariEmoteCatur('lempar:petir').putar, isFalse);
      expect(cariEmoteCatur('🍅').kode, 'tomat');
      expect(cariEmoteCatur('lempar:aneh').reaksi, 'WUSHH!');
    });
  });

  group('logika papan (giliran/pemenang = user ID)', () {
    test('format jam + alasan Indonesia', () {
      expect(formatJamCatur(600000), '10:00');
      expect(formatJamCatur(599999), '10:00');
      expect(formatJamCatur(59000), '00:59');
      expect(formatJamCatur(0), '00:00');
      expect(formatJamCatur(-5), '00:00');
      expect(alasanCatur('Menyerah'), 'Menyerah');
      expect(alasanCatur('Skakmat'), 'Skakmat');
      expect(alasanCatur('Koneksi terputus'), 'Koneksi terputus');
      expect(alasanCatur('Pat'), 'Pat');
    });

    test('baca FEN + raja skak dari giliran FEN', () {
      final bidak = bacaFenCatur(
        'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
      );
      expect(bidak['e4'], 'P');
      expect(bidak['e1'], 'K');
      expect(bidak.containsKey('e2'), isFalse);
      final mainPutih = _room(
        skak: true,
        fen: '4k3/8/8/8/8/8/4q3/4K3 w - - 0 1',
      ).main!;
      expect(rajaSkakCatur(mainPutih, bacaFenCatur(mainPutih.fen)), 'e1');
      final mainHitam = _room(
        skak: true,
        fen: '4k3/4Q3/8/8/8/8/8/4K3 b - - 0 1',
      ).main!;
      expect(rajaSkakCatur(mainHitam, bacaFenCatur(mainHitam.fen)), 'e8');
      expect(rajaSkakCatur(_room().main!, bidak), '');
    });

    test('gerak bidak: biasa, makan, rokade, promosi', () {
      final awal = bacaFenCatur(
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
      );
      final sesudah = {...awal}
        ..remove('e2')
        ..['e4'] = 'P';
      expect(gerakBidakCatur(awal, sesudah).asal, {'e4': 'e2'});

      final makanAwal = {'e4': 'P', 'd5': 'p', 'e1': 'K'};
      final makanBaru = {'d5': 'P', 'e1': 'K'};
      final gerakMakan = gerakBidakCatur(makanAwal, makanBaru);
      expect(gerakMakan.asal, {'d5': 'e4'});
      expect(gerakMakan.hilang, {'d5': 'p'});

      final rokadeAwal = {'e1': 'K', 'h1': 'R'};
      final rokadeBaru = {'g1': 'K', 'f1': 'R'};
      expect(gerakBidakCatur(rokadeAwal, rokadeBaru).asal, {
        'g1': 'e1',
        'f1': 'h1',
      });

      final promoAwal = {'e7': 'P', 'e1': 'K'};
      final promoBaru = {'e8': 'Q', 'e1': 'K'};
      expect(gerakBidakCatur(promoAwal, promoBaru).asal, {'e8': 'e7'});
    });

    test('ketuk: pilih, langkah kirim q, promosi dari pion+baris', () {
      final bidak = bacaFenCatur(
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
      );
      const langkah = ['e2e3', 'e2e4'];
      final pilih = keputusanKetukCatur(
        pilih: '',
        petak: 'e2',
        langkah: langkah,
        bidak: bidak,
      );
      expect(pilih, isA<PilihPetakCatur>());
      expect((pilih as PilihPetakCatur).petak, 'e2');

      final kirim = keputusanKetukCatur(
        pilih: 'e2',
        petak: 'e4',
        langkah: langkah,
        bidak: bidak,
      );
      expect(kirim, isA<KirimLangkahCatur>());
      expect((kirim as KirimLangkahCatur).promosi, 'q');

      // Langkah server 4 huruf: promosi TIDAK dari panjang langkah.
      final promo = keputusanKetukCatur(
        pilih: 'e7',
        petak: 'e8',
        langkah: const ['e7e8'],
        bidak: const {'e7': 'P'},
      );
      expect(promo, isA<MintaPromosiCatur>());

      final promoHitam = keputusanKetukCatur(
        pilih: 'd2',
        petak: 'd1',
        langkah: const ['d2d1'],
        bidak: const {'d2': 'p'},
      );
      expect(promoHitam, isA<MintaPromosiCatur>());

      final benteng = keputusanKetukCatur(
        pilih: 'a7',
        petak: 'a8',
        langkah: const ['a7a8'],
        bidak: const {'a7': 'R'},
      );
      expect(benteng, isA<KirimLangkahCatur>());

      final batal = keputusanKetukCatur(
        pilih: 'e2',
        petak: 'a5',
        langkah: langkah,
        bidak: bidak,
      );
      expect((batal as PilihPetakCatur).petak, '');
    });

    test('status + hasil membandingkan user ID', () {
      expect(statusCatur(_room()), 'Giliranmu');
      expect(statusCatur(_room(skak: true)), 'Skak! Giliranmu');
      expect(statusCatur(_room(giliran: 'u2')), 'Giliran lawan');
      expect(
        statusCatur(_room(alasan: 'Skakmat', pemenang: 'u1', giliran: null)),
        'Kamu menang (Skakmat)',
      );
      expect(
        statusCatur(_room(alasan: 'Menyerah', pemenang: 'u2', giliran: null)),
        'Kamu kalah (Menyerah)',
      );
      expect(statusCatur(_room(alasan: 'Pat', giliran: null)), 'Seri (Pat)');
      expect(statusCatur(_room(peran: null)), 'Giliran Ani');
      expect(
        statusCatur(
          _room(
            peran: null,
            alasan: 'Waktu habis',
            pemenang: 'u2',
            giliran: null,
          ),
        ),
        'Budi menang (Waktu habis)',
      );
      // Tamu (hitam) melihat dari sisinya.
      expect(statusCatur(_room(peran: 'tamu', giliran: 'u2')), 'Giliranmu');

      expect(
        judulHasilCatur(
          _room(alasan: 'Skakmat', pemenang: 'u1', giliran: null),
        ),
        ('Kamu menang!', true),
      );
      expect(
        judulHasilCatur(
          _room(alasan: 'Menyerah', pemenang: 'u2', giliran: null),
        ),
        ('Kamu kalah', false),
      );
      expect(
        judulHasilCatur(_room(alasan: 'Koneksi terputus', giliran: null)),
        ('Pertandingan dibatalkan', false),
      );
      expect(judulHasilCatur(_room(alasan: 'Seri', giliran: null)), (
        'Seri',
        false,
      ));
    });

    test('bunyi papan: diam di awal, makan/skak/selesai berprioritas', () {
      final awal = _room(riwayat: const ['e4'], terakhir: 'e2e4').main!;
      expect(
        bunyiUntukPerubahanCatur(sebelumnya: ('e2e4', '', 1), main: awal),
        isNull,
      );
      expect(
        bunyiUntukPerubahanCatur(
          sebelumnya: ('e2e4', '', 1),
          main: _room(riwayat: const ['e4', 'e5'], terakhir: 'e7e5').main!,
        ),
        BunyiCatur.jalan,
      );
      expect(
        bunyiUntukPerubahanCatur(
          sebelumnya: ('e2e4', '', 1),
          main: _room(riwayat: const ['e4', 'dxe5'], terakhir: 'd6e5').main!,
        ),
        BunyiCatur.makan,
      );
      expect(
        bunyiUntukPerubahanCatur(
          sebelumnya: ('e2e4', '', 1),
          main: _room(
            riwayat: const ['e4', 'Qh4+'],
            terakhir: 'd8h4',
            skak: true,
          ).main!,
        ),
        BunyiCatur.skak,
      );
      expect(
        bunyiUntukPerubahanCatur(
          sebelumnya: ('e2e4', '', 1),
          main: _room(
            riwayat: const ['e4', 'Qh4#'],
            terakhir: 'd8h4',
            skak: true,
            alasan: 'Skakmat',
            pemenang: 'u2',
            giliran: null,
          ).main!,
        ),
        BunyiCatur.selesai,
      );
    });

    test('emote terbaru: hanya baru, dari pemain, nomor naik', () {
      final room = _room(
        pesan: [
          {
            'n': 3,
            'dari': 'u2',
            'nama': 'Budi',
            'teks': 'lempar:bom',
            'emote': true,
            'baru': true,
          },
          {
            'n': 4,
            'dari': 'penonton',
            'nama': 'X',
            'teks': 'lempar:bom',
            'emote': true,
            'baru': true,
          },
          {
            'n': 5,
            'dari': 'u1',
            'nama': 'Ani',
            'teks': 'halo',
            'emote': false,
            'baru': true,
          },
        ],
      );
      expect(emoteTerbaruCatur(room, 0)?.n, 3);
      expect(emoteTerbaruCatur(room, 3), isNull);
    });

    test('petak layar sisi hitam terbalik', () {
      expect(petakDiCatur(0, 0, false), 'a8');
      expect(petakDiCatur(0, 0, true), 'h1');
      expect(sudutPetakCatur('e2', false), (4.0, 6.0));
      expect(sudutPetakCatur('e2', true), (3.0, 1.0));
    });
  });

  group('selektor lobi', () {
    test('auto-masuk, undangan, berlangsung, teks keluar', () {
      final sendiri = _room(id: 'a');
      final tonton = _room(id: 'b', peran: null);
      final undangan = _room(
        id: 'c',
        peran: null,
        untukSaya: true,
        adaTamu: false,
        adaMain: false,
      );
      final menunggu = _room(
        id: 'd',
        mode: 'cari',
        adaTamu: false,
        adaMain: false,
      );

      expect(pertandinganCatur([tonton, sendiri], '', {})?.id, 'a');
      expect(pertandinganCatur([tonton], 'b', {})?.id, 'b');
      expect(pertandinganCatur([sendiri], '', {'a'}), isNull);
      expect(pertandinganCatur([menunggu], '', {}), isNull);
      expect(roomSayaCatur([tonton, menunggu])?.id, 'd');
      expect(permintaanCatur([undangan, sendiri]).single.id, 'c');
      expect(berlangsungCatur([tonton, sendiri]).single.id, 'b');

      expect(teksKeluarLobiCatur(menunggu).$1, 'Batalkan matching?');
      expect(
        teksKeluarLobiCatur(_room(adaMain: false)).$1,
        'Batalkan room custom?',
      );
      expect(teksKeluarLobiCatur(null).$1, 'Keluar dari Catur?');
      expect(judulMenungguCatur(menunggu), 'Mencari lawan...');
      expect(
        judulMenungguCatur(_room(mode: 'room', adaMain: false)),
        'Room custom terbuka',
      );
    });
  });

  group('widget lobi', () {
    testWidgets('polling, kartu undangan, terima, auto-masuk papan + VS', (
      tester,
    ) async {
      final cloud = _CloudCatur()
        ..daftar = [
          _room(
            id: 'undangan',
            peran: null,
            untukSaya: true,
            adaTamu: false,
            adaMain: false,
          ),
        ];
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, const GameCaturScreen());
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Undangan duel catur · 10 menit'), findsOneWidget);
      expect(find.text('Cari Lawan Catur'), findsOneWidget);
      await tester.tap(find.text('Terima'));
      await tester.pump();
      expect(cloud.gabungTercatat, ['undangan']);

      // Lawan bergabung: polling berikutnya langsung membuka papan.
      cloud.daftar = [_room(id: 'undangan')];
      cloud.lihatHasil = _room(id: 'undangan');
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byKey(const ValueKey('papan-catur')), findsOneWidget);
      expect(find.text('VS'), findsOneWidget);
      expect(find.text('Giliranmu'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('VS'), findsNothing);
      await _tutup(tester);
    });

    testWidgets('matching, layar menunggu, batalkan, konfirmasi keluar', (
      tester,
    ) async {
      final cloud = _CloudCatur();
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, const GameCaturScreen());
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Mulai Cari Lawan'), findsOneWidget);

      await tester.ensureVisible(find.text('Mulai Cari Lawan'));
      await tester.pump();
      await tester.tap(find.text('Mulai Cari Lawan'));
      await tester.pump();
      expect(cloud.buatTercatat, [('', true)]);

      cloud.daftar = [
        _room(id: 'antre', mode: 'cari', adaTamu: false, adaMain: false),
      ];
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('Mencari lawan...'), findsOneWidget);
      await tester.tap(find.text('Batalkan'));
      await tester.pump();
      expect(cloud.keluarTercatat, contains('antre'));

      cloud.daftar = const [];
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await nav.maybePop();
      await tester.pump();
      expect(find.text('Keluar dari Catur?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pump();
      expect(find.text('Keluar dari Catur?'), findsNothing);
      await _tutup(tester);
    });
  });

  group('widget papan', () {
    testWidgets('tap bidak jalan e2-e4 promosi q, status + jam', (
      tester,
    ) async {
      final cloud = _CloudCatur()
        ..lihatHasil = _room(riwayat: const ['d4'], terakhir: 'd2d4')
        ..jalanHasil = _room(
          giliran: 'u2',
          langkah: const [],
          riwayat: const ['d4', 'd5', 'e4'],
          terakhir: 'e2e4',
        );
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(
        tester,
        app,
        PapanCaturScreen(
          awal: _room(riwayat: const ['d4'], terakhir: 'd2d4'),
        ),
      );
      expect(find.text('Giliranmu'), findsOneWidget);
      expect(find.text('10:00'), findsNWidgets(2));

      await _ketukPetak(tester, 'e2');
      await _ketukPetak(tester, 'e4');
      await tester.pump();
      expect(cloud.jalanTercatat, [('r1', 'e2', 'e4', 'q')]);
      expect(find.text('Giliran lawan'), findsOneWidget);
      await _tutup(tester);
    });

    testWidgets('promosi picker inline mengirim kode pilihan', (tester) async {
      final fen = '8/4P3/8/8/8/8/8/4K2k w - - 0 1';
      final cloud = _CloudCatur()
        ..lihatHasil = _room(
          fen: fen,
          langkah: const ['e7e8'],
          riwayat: const ['e4', 'e5'],
        )
        ..jalanHasil = _room(
          fen: '4N3/8/8/8/8/8/8/4K2k b - - 0 1',
          giliran: 'u2',
          langkah: const [],
          riwayat: const ['e4', 'e5', 'e8=N'],
          terakhir: 'e7e8',
        );
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(
        tester,
        app,
        PapanCaturScreen(
          awal: _room(
            fen: fen,
            langkah: const ['e7e8'],
            riwayat: const ['e4', 'e5'],
          ),
        ),
      );
      await _ketukPetak(tester, 'e7');
      await _ketukPetak(tester, 'e8');
      expect(find.text('♞\uFE0E'), findsOneWidget);
      await tester.tap(find.text('♞\uFE0E'));
      await tester.pump();
      expect(cloud.jalanTercatat, [('r1', 'e7', 'e8', 'n')]);
      await _tutup(tester);
    });

    testWidgets('back = konfirmasi resign, bukan seri', (tester) async {
      final cloud = _CloudCatur()
        ..lihatHasil = _room(riwayat: const ['e4'], terakhir: 'e2e4');
      final app = await _app(cloud);
      addTearDown(app.dispose);
      var keluar = 0;
      await _pasangLanskap(
        tester,
        app,
        PapanCaturScreen(
          awal: _room(riwayat: const ['e4'], terakhir: 'e2e4'),
          onSelesaiKeluar: () => keluar++,
        ),
      );
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await nav.maybePop();
      await tester.pump();
      expect(find.text('Keluar permainan?'), findsOneWidget);
      expect(find.text('Kamu menyerah dan lawanmu menang.'), findsOneWidget);
      await tester.tap(find.text('Tetap main'));
      await tester.pump();
      expect(cloud.keluarTercatat, isEmpty);

      await tester.tap(find.byKey(const ValueKey('catur-menyerah')));
      await tester.pump();
      await tester.tap(find.text('Menyerah'));
      await tester.pump();
      expect(cloud.keluarTercatat, ['r1']);
      expect(keluar, 1);
      await _tutup(tester);
    });

    testWidgets('emote lempar masuk + kirim, chat kirim', (tester) async {
      final awal = _room(riwayat: const ['e4'], terakhir: 'e2e4');
      final cloud = _CloudCatur()
        ..lihatHasil = _room(
          riwayat: const ['e4'],
          terakhir: 'e2e4',
          pesan: [
            {
              'n': 6,
              'dari': 'u2',
              'nama': 'Budi',
              'teks': 'lempar:tomat',
              'emote': true,
              'baru': true,
            },
          ],
        )
        ..chatHasil = awal;
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: awal));

      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('CRAT!'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1200));

      await tester.tap(find.text('Emote'));
      await tester.pump();
      expect(find.text('Lempar Emote'), findsOneWidget);
      await tester.tap(find.text('Sandal'));
      await tester.pump();
      expect(cloud.chatTercatat, contains(('r1', 'lempar:sandal', true)));

      await tester.tap(find.text('Obrolan'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'halo');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(cloud.chatTercatat, contains(('r1', 'halo', false)));
      await _tutup(tester);
    });

    testWidgets('layar hasil menang + lihat papan', (tester) async {
      final selesai = _room(
        alasan: 'Skakmat',
        pemenang: 'u1',
        giliran: null,
        langkah: const [],
        riwayat: const ['e4', 'e5', 'Qh5#'],
        terakhir: 'd1h5',
      );
      final cloud = _CloudCatur()..lihatHasil = selesai;
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: selesai));
      expect(find.text('Kamu menang!'), findsOneWidget);
      expect(find.text('Skakmat'), findsOneWidget);
      expect(find.text('Kembali ke Lobi'), findsOneWidget);
      await tester.tap(find.text('Lihat papan'));
      await tester.pump();
      expect(find.text('Kamu menang!'), findsNothing);
      expect(find.text('Kamu menang (Skakmat)'), findsOneWidget);
      await _tutup(tester);
    });

    testWidgets('tema papan + latar tersimpan', (tester) async {
      final awal = _room(riwayat: const ['e4'], terakhir: 'e2e4');
      final cloud = _CloudCatur()..lihatHasil = awal;
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: awal));
      await tester.tap(find.byKey(const ValueKey('catur-tema')));
      await tester.pump();
      expect(find.text('Tema papan'), findsOneWidget);
      expect(find.text('Neon'), findsOneWidget);
      expect(find.text('Arena'), findsOneWidget);
      await tester.tap(find.text('Neon'));
      await tester.pump();
      await tester.tap(find.text('Galaksi'));
      await tester.pump();
      expect(app.preferences.getInt(kunciTemaPapanCatur), 0);
      expect(app.preferences.getInt(kunciTemaLatarCatur), 1);
      await _tutup(tester);
    });

    testWidgets('penonton: status nama giliran, tanpa mic/emote', (
      tester,
    ) async {
      final awal = _room(peran: null, riwayat: const ['e4'], terakhir: 'e2e4');
      final cloud = _CloudCatur()..lihatHasil = awal;
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: awal));
      expect(find.text('Giliran Ani'), findsOneWidget);
      expect(find.text('Mic'), findsNothing);
      expect(find.text('Emote'), findsNothing);
      expect(find.text('Obrolan'), findsOneWidget);
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      await nav.maybePop();
      await tester.pump();
      expect(find.text('Berhenti menonton?'), findsOneWidget);
      await _tutup(tester);
    });

    testWidgets('jam giliran saya berkurang, lawan diam', (tester) async {
      final awal = _room(
        riwayat: const ['e4'],
        terakhir: 'e2e4',
        waktuTuanMs: 60500,
      );
      final cloud = _CloudCatur()..lihatHasil = awal;
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: awal));
      expect(find.text('01:01'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:59'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      await _tutup(tester);
    });

    testWidgets('bunyi papan lewat channel, senyap membisukan', (tester) async {
      final bunyi = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('kyora/catur-suara'),
        (call) async {
          bunyi.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('kyora/catur-suara'),
          null,
        ),
      );
      final awal = _room(riwayat: const ['e4'], terakhir: 'e2e4');
      final cloud = _CloudCatur()
        ..lihatHasil = _room(
          giliran: 'u1',
          riwayat: const ['e4', 'e5'],
          terakhir: 'e7e5',
        );
      final app = await _app(cloud);
      addTearDown(app.dispose);
      await _pasangLanskap(tester, app, PapanCaturScreen(awal: awal));
      expect(bunyi, isEmpty);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(bunyi, ['jalan']);

      await tester.tap(find.byKey(const ValueKey('catur-suara')));
      await tester.pump();
      cloud.lihatHasil = _room(
        giliran: 'u2',
        riwayat: const ['e4', 'e5', 'dxe5'],
        terakhir: 'd4e5',
      );
      await tester.pump(const Duration(milliseconds: 1500));
      expect(bunyi, ['jalan']);
      await _tutup(tester);
    });
  });
}
