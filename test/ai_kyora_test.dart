import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/ai_kyora.dart';
import 'package:kyora/data/cloud_api.dart';

const _testCloud = 'https://kyora-backend.test/functions/v1/kyora';

CloudApi _api(
  Future<http.Response> Function(http.Request) jawab, {
  List<http.Request>? catat,
}) => CloudApi(
  baseUrl: _testCloud,
  appToken: 'application-test',
  client: MockClient((r) async {
    catat?.add(r);
    return jawab(r);
  }),
);

void main() {
  group('parsing status dan kuota AI', () {
    test('kuota user biasa: batas, terpakai, sisa', () {
      final status = StatusAi.fromJson({
        'aktif': true,
        'siap': true,
        'model': 'kyora-mini',
        'developer': false,
        'kuota': {'batas': 20, 'terpakai': 7, 'sisa': 13},
      });
      expect(status.aktif, isTrue);
      expect(status.siap, isTrue);
      expect(status.model, 'kyora-mini');
      expect(status.nama, 'Kyora AI');
      expect(status.developer, isFalse);
      expect(status.kuota.tanpaBatas, isFalse);
      expect(status.kuota.habis, isFalse);
      expect(status.kuota.label, 'Sisa 13 dari 20');
      expect(status.bisaChat, isTrue);
      expect(status.alasanBelumBisa, isEmpty);
    });

    test('developer: batas dan sisa null berarti tanpa batas', () {
      final status = StatusAi.fromJson({
        'aktif': true,
        'siap': true,
        'model': 'kyora-mini',
        'developer': true,
        'kuota': {'batas': null, 'terpakai': 99, 'sisa': null},
      });
      expect(status.kuota.tanpaBatas, isTrue);
      expect(status.kuota.habis, isFalse);
      expect(status.kuota.label, 'Tanpa batas');
      expect(status.bisaChat, isTrue);
    });

    test('sisa kosong dihitung dari batas dikurangi terpakai', () {
      final kuota = KuotaAi.fromJson({'batas': 10, 'terpakai': 4});
      expect(kuota.label, 'Sisa 6 dari 10');
    });

    test('kuota habis, AI mati, dan belum siap memberi alasan ramah', () {
      final habis = StatusAi.fromJson({
        'aktif': true,
        'siap': true,
        'kuota': {'batas': 5, 'terpakai': 5, 'sisa': 0},
      });
      expect(habis.bisaChat, isFalse);
      expect(habis.alasanBelumBisa, contains('VIP'));

      final mati = StatusAi.fromJson({
        'aktif': false,
        'siap': true,
        'kuota': {'batas': 5, 'terpakai': 0, 'sisa': 5},
      });
      expect(mati.bisaChat, isFalse);
      expect(mati.alasanBelumBisa, contains('dimatikan'));

      final belumSiap = StatusAi.fromJson({
        'aktif': true,
        'siap': false,
        'kuota': {'batas': 5, 'terpakai': 0, 'sisa': 5},
      });
      expect(belumSiap.bisaChat, isFalse);
      expect(belumSiap.alasanBelumBisa, contains('belum disiapkan'));
    });

    test('balasan kosong dari server tidak dianggap error parsing', () {
      final kosong = StatusAi.fromJson({});
      expect(kosong.aktif, isFalse);
      expect(kosong.developer, isFalse);
      expect(kosong.kuota.tanpaBatas, isTrue);
    });
  });

  group('riwayat untuk dikirim', () {
    test('hanya 12 pesan terakhir dan pesan kosong dibuang', () {
      final pesan = [
        const PesanAi.user('  '),
        for (var i = 0; i < 15; i++)
          i.isEven ? PesanAi.user('u$i') : PesanAi.assistant('a$i'),
      ];
      final kirim = riwayatUntukKirim(pesan);
      expect(kirim.length, 12);
      expect(kirim.first.content, 'a3');
      expect(kirim.last.content, 'u14');
    });

    test('riwayat pendek dikirim utuh dengan role yang benar', () {
      final kirim = riwayatUntukKirim(const [
        PesanAi.user('halo'),
        PesanAi.assistant('hai'),
      ]);
      expect(kirim.map((p) => p.toJson()).toList(), [
        {'role': 'user', 'content': 'halo'},
        {'role': 'assistant', 'content': 'hai'},
      ]);
    });
  });

  group('parsing kelola dan aksi', () {
    test('kelola developer lengkap', () {
      final kelola = KelolaAi.fromJson({
        'aktif': true,
        'kuota_user': 20,
        'kuota_vip': 100,
        'persona': 'Jawab singkat.',
        'nama': 'Kyora-chan',
        'keamanan': 'santai',
        'penolakan': 'tegas',
        'kata_blokir': ['frasa rahasia'],
        'model': 'kyora-mini',
        'siap': true,
        'pemakaian_hari_ini': 42,
        'pemakaian_7hari': 300,
      });
      expect(kelola.kuotaUser, 20);
      expect(kelola.kuotaVip, 100);
      expect(kelola.persona, 'Jawab singkat.');
      expect(kelola.nama, 'Kyora-chan');
      expect(kelola.keamanan, 'santai');
      expect(kelola.penolakan, 'tegas');
      expect(kelola.kataBlokir, ['frasa rahasia']);
      expect(kelola.pemakaianHariIni, 42);
      expect(kelola.pemakaian7Hari, 300);
    });

    test('aksi antre belum tuntas, selesai dan gagal tuntas', () {
      final antre = AksiAi.fromJson({
        'id': 7,
        'aksi': 'backup-pintar',
        'status': 'antre',
      });
      expect(antre.id, '7');
      expect(antre.tuntas, isFalse);

      final selesai = AksiAi.fromJson({
        'id': '7',
        'aksi': 'backup-pintar',
        'status': 'selesai',
        'hasil': 'Backup selesai.',
      });
      expect(selesai.tuntas, isTrue);
      expect(selesai.gagal, isFalse);
      expect(selesai.hasil, 'Backup selesai.');

      final gagal = AksiAi.fromJson({'status': 'gagal', 'hasil': 'Penuh.'});
      expect(gagal.tuntas, isTrue);
      expect(gagal.gagal, isTrue);
    });
  });

  group('kontrak endpoint /ai', () {
    test('status dan chat memakai path serta body yang disepakati', () async {
      final catat = <http.Request>[];
      final api = _api(
        (r) async => http.Response(
          r.url.path.endsWith('/ai/status')
              ? jsonEncode({
                  'data': {
                    'aktif': true,
                    'siap': true,
                    'model': 'kyora-mini',
                    'developer': false,
                    'kuota': {'batas': 20, 'terpakai': 1, 'sisa': 19},
                  },
                })
              : jsonEncode({
                  'data': {
                    'balasan': 'Halo juga!',
                    'kuota': {'batas': 20, 'terpakai': 2, 'sisa': 18},
                  },
                }),
          200,
        ),
        catat: catat,
      );
      final status = await api.aiStatus();
      expect(status.kuota.sisa, 19);
      final balasan = await api.aiChat(const [PesanAi.user('halo')]);
      expect(balasan.balasan, 'Halo juga!');
      expect(balasan.kuota.sisa, 18);
      expect(catat.first.method, 'GET');
      expect(catat.first.url.path, endsWith('/ai/status'));
      expect(catat.last.method, 'POST');
      expect(catat.last.url.path, endsWith('/ai/chat'));
      expect(jsonDecode(catat.last.body), {
        'pesan': [
          {'role': 'user', 'content': 'halo'},
        ],
      });
      api.dispose();
    });

    test('error 503 dan 429 meneruskan pesan ramah server', () async {
      for (final (kode, pesan) in [
        (503, 'AI sedang dimatikan oleh developer.'),
        (429, 'Kuota chat AI hari ini sudah habis.'),
      ]) {
        final api = _api(
          (r) async => http.Response(jsonEncode({'error': pesan}), kode),
        );
        await expectLater(
          api.aiChat(const [PesanAi.user('halo')]),
          throwsA(
            isA<AppFailure>()
                .having((e) => e.message, 'message', pesan)
                .having((e) => e.status, 'status', kode),
          ),
        );
        api.dispose();
      }
    });

    test('kelola dan aksi developer memakai path yang disepakati', () async {
      final catat = <http.Request>[];
      final api = _api(
        (r) async => http.Response(
          jsonEncode({
            'data': r.url.path.contains('/ai/aksi')
                ? {'id': 'a1', 'aksi': 'status', 'status': 'antre'}
                : {
                    'aktif': true,
                    'kuota_user': 20,
                    'kuota_vip': 100,
                    'persona': '',
                    'model': 'kyora-mini',
                    'siap': true,
                    'pemakaian_hari_ini': 3,
                    'pemakaian_7hari': 9,
                  },
          }),
          200,
        ),
        catat: catat,
      );
      await api.aiKelola();
      await api.aiSimpanKelola(kuotaVip: 150);
      final aksi = await api.aiAksi('status');
      expect(aksi.status, 'antre');
      await api.aiAksiStatus(aksi.id);
      expect(catat[0].url.path, endsWith('/ai/kelola'));
      expect(catat[0].method, 'GET');
      expect(catat[1].method, 'POST');
      expect(jsonDecode(catat[1].body), {'kuota_vip': 150});
      expect(catat[2].url.path, endsWith('/ai/aksi'));
      expect(jsonDecode(catat[2].body), {'aksi': 'status'});
      expect(catat[3].method, 'GET');
      expect(catat[3].url.path, endsWith('/ai/aksi/a1'));
      api.dispose();
    });
  });

  group('hasil katalog balasan AI', () {
    test('hasil search terparse dan slug mode ditandai', () {
      final balasan = BalasanAi.fromJson({
        'balasan': 'Ketemu nih!',
        'kuota': {'batas': null, 'terpakai': 0, 'sisa': null},
        'hasil': [
          {
            'jenis': 'donghua',
            'slug': 'soul-land',
            'judul': 'Soul Land',
            'poster': 'https://img.test/sl.jpg',
            'episode': 'Episode 10',
            'status': 'Ongoing',
            'rating': '8.5',
          },
          {'jenis': 'anime', 'slug': '', 'judul': 'Tanpa slug'},
        ],
      });
      expect(balasan.hasil.length, 1);
      expect(balasan.hasil.first.slugPenuh, 'dh--soul-land');
      expect(balasan.hasil.first.labelJenis, 'Donghua');
      expect(balasan.hasil.first.ringkas, contains('Episode 10'));
    });

    test('langkah proses terparse dan tebakan sesuai maksud', () {
      final balasan = BalasanAi.fromJson({
        'balasan': 'Ketemu!',
        'kuota': {'batas': 20, 'terpakai': 1, 'sisa': 19},
        'langkah': [
          {'jenis': 'cari', 'label': 'Mencari anime…'},
          {'jenis': 'detail', 'label': 'Membuka detail…'},
        ],
      });
      expect(balasan.langkah.map((l) => l.jenis), ['cari', 'detail']);
      expect(
        langkahTebakanAi('jadwal anime hari ini').first.jenis,
        'jadwal',
      );
      expect(
        langkahTebakanAi('cari anime action').first.jenis,
        'cari',
      );
      expect(
        langkahTebakanAi('status server', developer: true).first.jenis,
        'kelola',
      );
      expect(langkahTebakanAi('halo').first.jenis, 'berpikir');
    });

    test('riwayat tersimpan terparse dan bisa dihapus', () async {
      final catat = <http.Request>[];
      final api = _api(
        (r) async => http.Response(
          jsonEncode({
            'data': r.method == 'DELETE'
                ? {'terhapus': true}
                : {
                    'pesan': [
                      {'role': 'user', 'content': 'halo', 'hasil': []},
                      {
                        'role': 'assistant',
                        'content': 'hai!',
                        'hasil': [
                          {
                            'jenis': 'anime',
                            'slug': 'frieren',
                            'judul': 'Frieren',
                          },
                        ],
                      },
                    ],
                  },
          }),
          200,
        ),
        catat: catat,
      );
      final riwayat = await api.aiRiwayat();
      expect(riwayat.length, 2);
      expect(riwayat.last.hasil.first.judul, 'Frieren');
      await api.aiHapusRiwayat();
      expect(catat.first.url.path, endsWith('/ai/riwayat'));
      expect(catat.last.method, 'DELETE');
      api.dispose();
    });

    test('balasan lama tanpa hasil tetap terparse', () {
      final balasan = BalasanAi.fromJson({
        'balasan': 'Halo!',
        'kuota': {'batas': 20, 'terpakai': 1, 'sisa': 19},
      });
      expect(balasan.hasil, isEmpty);
    });
  });
}
