import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/game_models.dart';
import 'package:kyora/data/suara_native.dart';
import 'package:kyora/data/suara_pcm.dart';

Uint8List pcmKonstan(int sampel, int jumlahSampel) {
  final b = Uint8List(jumlahSampel * 2);
  for (var i = 0; i < jumlahSampel; i++) {
    b[i * 2] = sampel & 0xFF;
    b[i * 2 + 1] = (sampel >> 8) & 0xFF;
  }
  return b;
}

void main() {
  group('kontrak potongan PCM', () {
    test('ukuran potongan Kyroom 160ms dan catur 400ms pada 8kHz 16-bit', () {
      expect(SuaraPcm.lajuSampel, 8000);
      expect(SuaraPcm.bytePotongan(SuaraPcm.potongKyroomMs), 2560);
      expect(SuaraPcm.bytePotongan(SuaraPcm.potongCaturMs), 6400);
      // Base64 potongan penuh muat batas backend (16.000 / 12.000 char).
      expect(
        SuaraPcm.keBase64(Uint8List(2560)).length,
        lessThanOrEqualTo(16000),
      );
      expect(
        SuaraPcm.keBase64(Uint8List(6400)).length,
        lessThanOrEqualTo(12000),
      );
    });

    test('base64 tanpa baris baru dan bolak-balik utuh', () {
      final asli = pcmKonstan(12345, 1280);
      final kode = SuaraPcm.keBase64(asli);
      expect(kode.contains('\n'), isFalse);
      expect(SuaraPcm.dariBase64(kode), asli);
      expect(SuaraPcm.dariBase64(''), isNull);
      expect(SuaraPcm.dariBase64('!!!bukan-base64!!!'), isNull);
    });
  });

  group('level suara RMS (persis hitungLevelSuara Kotlin)', () {
    test('senyap dan di bawah ambang 280 -> 0', () {
      expect(SuaraPcm.levelSuara(Uint8List(2560)), 0);
      expect(SuaraPcm.levelSuara(pcmKonstan(280, 1280)), 0);
      expect(SuaraPcm.levelSuara(Uint8List(0)), 0);
      expect(SuaraPcm.levelSuara(Uint8List(1)), 0);
    });

    test('di atas ambang dijepit 0.18..1', () {
      // RMS 281 -> (281-280)/2600 sangat kecil -> lantai 0.18.
      expect(SuaraPcm.levelSuara(pcmKonstan(281, 1280)), 0.18);
      // RMS 1580 -> (1580-280)/2600 = 0.5.
      expect(SuaraPcm.levelSuara(pcmKonstan(1580, 1280)), closeTo(0.5, 1e-9));
      // Sampel negatif besar -> 1.
      expect(SuaraPcm.levelSuara(pcmKonstan(-30000, 1280)), 1);
    });
  });

  group('VAD hangover', () {
    test('3 potongan senyap setelah bicara tetap dikirim', () {
      final vad = VadHangover();
      expect(vad.kirim(0), isFalse);
      expect(vad.kirim(0.5), isTrue);
      expect([vad.kirim(0), vad.kirim(0), vad.kirim(0)], [true, true, true]);
      expect(vad.kirim(0), isFalse);
    });

    test('bicara lagi mengisi ulang hangover; reset mengosongkan', () {
      final vad = VadHangover();
      vad.kirim(0.5);
      vad.kirim(0);
      vad.kirim(0.4);
      expect([vad.kirim(0), vad.kirim(0), vad.kirim(0)], [true, true, true]);
      vad.kirim(0.5);
      vad.reset();
      expect(vad.kirim(0), isFalse);
    });
  });

  group('penyangga potongan', () {
    test('bacaan pendek ditumpuk jadi potongan utuh, ekor ditahan', () {
      final p = PenyanggaPotongan(2560);
      expect(p.tambah(Uint8List(1000)), isEmpty);
      expect(p.tertahan, 1000);
      final hasil = p.tambah(Uint8List(4000));
      expect(hasil.length, 1);
      expect(hasil.single.length, 2560);
      expect(p.tertahan, 2440);
      final hasil2 = p.tambah(Uint8List(5120));
      expect(hasil2.map((e) => e.length), [2560, 2560]);
      expect(p.tertahan, 2440);
    });

    test('isi byte urut tidak rusak saat dipecah', () {
      final p = PenyanggaPotongan(4);
      final masuk = Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9]);
      final hasil = [
        ...p.tambah(masuk.sublist(0, 3)),
        ...p.tambah(masuk.sublist(3)),
      ];
      expect(hasil.expand((e) => e).toList(), [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(p.tertahan, 1);
    });
  });

  group('antre kirim drop-oldest', () {
    test('jaringan tersendat: tertua dibuang, urutan terjaga', () async {
      final terkirim = <String>[];
      final gerbang = Completer<void>();
      var pertama = true;
      final antre = AntreKirimSuara((data) async {
        if (pertama) {
          pertama = false;
          await gerbang.future;
        }
        terkirim.add(data);
      });
      antre.tambah('a'); // sedang dikirim (tertahan gerbang)
      antre.tambah('b');
      antre.tambah('c');
      antre.tambah('d'); // antre penuh (2): b dibuang
      expect(antre.menunggu, 2);
      gerbang.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(terkirim, ['a', 'c', 'd']);
      antre.tutup();
    });

    test('kiriman gagal tidak menghentikan potongan berikutnya', () async {
      final terkirim = <String>[];
      final antre = AntreKirimSuara((data) async {
        if (data == 'gagal') throw StateError('jaringan');
        terkirim.add(data);
      });
      antre.tambah('gagal');
      antre.tambah('oke');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(terkirim, ['oke']);
      antre.tutup();
    });
  });

  group('model long-poll suara', () {
    test('KyroomSuara membaca daftar suara gabungan', () {
      final d = KyroomSuara.fromJson({
        'n': 7,
        'suara': [
          {'dari': 'u1', 'data': 'AAAA'},
          {'dari': 'u2', 'data': 'BBBB'},
        ],
        'nobar_rev': 3,
        'emote_n': 1,
        'chat_n': 2,
      });
      expect(d.n, 7);
      expect(d.suara.map((s) => (s.dari, s.data)), [
        ('u1', 'AAAA'),
        ('u2', 'BBBB'),
      ]);
    });

    test('HasilSuaraGame membaca potongan catur', () {
      final d = HasilSuaraGame.fromJson({
        'n': 4,
        'suara': [
          {'dari': 'u1', 'data': 'AAAA'},
        ],
      });
      expect(d.n, 4);
      expect(d.suara.single.dari, 'u1');
      expect(HasilSuaraGame.fromJson({'n': 0}).suara, isEmpty);
    });
  });

  group('endpoint suara', () {
    test('POST/GET Kyroom dan catur persis kontrak Kotlin', () async {
      final requests = <http.Request>[];
      final api = CloudApi(
        baseUrl: 'https://kyora-backend.test',
        appToken: 'test',
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(
            '{"data":{"n":1,"suara":[{"dari":"u1","data":"AAAA"}]}}',
            200,
          );
        }),
      );
      const id = '123e4567-e89b-12d3-a456-426614174000';
      await api.kyroomKirimSuara(id, 'AAAA');
      final kyroom = await api.kyroomSuara(
        id,
        sejak: 0,
        nobarRev: 2,
        emoteN: 3,
        chatN: 4,
      );
      await api.gameKirimSuara(id, 'BBBB');
      final game = await api.gameDengarSuara(id, 5);

      expect(requests[0].method, 'POST');
      expect(requests[0].url.path, '/kyroom/rooms/$id/suara');
      expect(jsonDecode(requests[0].body), {'data': 'AAAA'});
      expect(requests[1].method, 'GET');
      expect(requests[1].url.path, '/kyroom/rooms/$id/suara');
      expect(requests[1].url.queryParameters, {
        'sejak': '0',
        'nobar_rev': '2',
        'emote_n': '3',
        'chat_n': '4',
      });
      expect(kyroom.suara.single.data, 'AAAA');
      expect(requests[2].method, 'POST');
      expect(requests[2].url.path, '/game/rooms/$id/suara');
      expect(jsonDecode(requests[2].body), {'data': 'BBBB'});
      expect(requests[3].url.queryParameters, {'sejak': '5'});
      expect(game.suara.single.dari, 'u1');
      api.dispose();
    });
  });

  group('SesiSuara', () {
    test(
      'mic: izin ditolak -> tetap mati; diizinkan -> rekam + rute',
      () async {
        final palsu = _JembatanPalsu(izin: false);
        final sesi = SesiSuara(kirimSuara: (_) async {}, jembatan: palsu);
        expect(await sesi.aturMic(true), isFalse);
        expect(sesi.mic, isFalse);
        palsu.izin = true;
        expect(await sesi.aturMic(true), isTrue);
        expect(palsu.rekamPotongMs, SuaraPcm.potongKyroomMs);
        expect(palsu.ruteTerakhir, (true, true));
        await sesi.aturMic(false);
        expect(palsu.ruteTerakhir, (false, true));
        sesi.dispose();
      },
    );

    test('potongan rekaman: VAD menyaring senyap, hangover terkirim', () async {
      final palsu = _JembatanPalsu(izin: true);
      final terkirim = <String>[];
      final sesi = SesiSuara(
        kirimSuara: (data) async => terkirim.add(data),
        jembatan: palsu,
      );
      await sesi.aturMic(true);
      final senyap = Uint8List(2560);
      final bicara = pcmKonstan(4000, 1280);
      palsu.kirimRekaman(senyap); // senyap awal: tidak dikirim
      palsu.kirimRekaman(bicara); // bicara: dikirim
      palsu.kirimRekaman(senyap); // hangover 1
      palsu.kirimRekaman(senyap); // hangover 2
      palsu.kirimRekaman(senyap); // hangover 3
      palsu.kirimRekaman(senyap); // habis: tidak dikirim
      await Future<void>.delayed(Duration.zero);
      expect(terkirim.length, 4);
      expect(SuaraPcm.dariBase64(terkirim.first), bicara);
      expect(sesi.levelSaya, 0);
      sesi.dispose();
    });

    test('terima potongan: diputar + indikator; tuli/senyap membuang', () {
      final palsu = _JembatanPalsu(izin: true);
      final sesi = SesiSuara(
        kirimSuara: (_) async {},
        jembatan: palsu,
        penguat: 1.6,
      );
      final data = SuaraPcm.keBase64(pcmKonstan(4000, 1280));
      sesi.terimaPotongan(PotonganSuaraMasuk('u1', data));
      expect(palsu.putarTerakhir?.$1, 'u1');
      expect(palsu.putarTerakhir?.$3, 1.6);
      expect(sesi.levelBicara('u1'), greaterThan(0.05));

      sesi.aturSenyap('u1', true);
      expect(sesi.levelBicara('u1'), 0);
      palsu.putarTerakhir = null;
      sesi.terimaPotongan(PotonganSuaraMasuk('u1', data));
      expect(palsu.putarTerakhir, isNull);

      sesi.aturSenyap('u1', false);
      sesi.aturTuli(true);
      sesi.terimaPotongan(PotonganSuaraMasuk('u2', data));
      expect(palsu.putarTerakhir, isNull);
      sesi.dispose();
    });
  });
}

class _JembatanPalsu implements JembatanSuara {
  _JembatanPalsu({required this.izin});

  bool izin;
  int? rekamPotongMs;
  (bool, bool)? ruteTerakhir;
  (String, Uint8List, double)? putarTerakhir;
  final _kontrol = StreamController<KejadianSuara>.broadcast();

  @override
  Stream<KejadianSuara> get kejadian => _kontrol.stream;

  void kirimRekaman(Uint8List byte) => _kontrol.add(PotonganRekaman(byte));

  @override
  Future<bool> mintaIzinMic() async => izin;

  @override
  Future<bool> mulaiRekam({required int potongMs}) async {
    rekamPotongMs = potongMs;
    return true;
  }

  @override
  Future<void> berhentiRekam() async {}

  @override
  Future<void> putar(String dari, Uint8List pcm, {double penguat = 1}) async {
    putarTerakhir = (dari, pcm, penguat);
  }

  @override
  Future<void> berhentiPutar([String? dari]) async {}

  @override
  Future<void> aturRuteAudio({
    required bool micHidup,
    required bool keras,
  }) async {
    ruteTerakhir = (micHidup, keras);
  }

  @override
  Future<void> mulaiLayanan({
    required String judul,
    required String teks,
  }) async {}

  @override
  Future<void> berhentiLayanan() async {}
}
