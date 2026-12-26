import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/download_service.dart';
import 'package:kyora/data/hls_unduh.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<int> mp4([int panjang = 64]) => [
  0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, // ....ftyp
  ...List.filled(panjang - 8, 0x61),
];

DownloadSource sumber(String url, {String quality = '720p'}) =>
    DownloadSource(quality: quality, host: 'Host', url: url);

Future<DownloadManager> manajer(
  Directory root,
  http.Client Function() klien, {
  PenyegarSumberUnduhan? penyegar,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final m = DownloadManager.untukTest(
    klien: klien,
    penyegar: penyegar,
    root: root,
  );
  await m.init(prefs);
  return m;
}

Future<void> tungguSelesai(DownloadManager m, String slug) async {
  for (var i = 0; i < 200; i++) {
    final t = m.byEpisode(slug);
    if (t != null && (t.status == 'done' || t.status == 'error')) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('unduhan $slug tidak selesai: ${m.byEpisode(slug)?.status}');
}

Future<DownloadTask> antre(
  DownloadManager m,
  String slug,
  List<DownloadSource> sources,
) async {
  final t = await m.enqueue(
    episodeSlug: slug,
    animeSlug: 'anime-$slug',
    animeTitle: 'Anime',
    episodeTitle: 'Episode 1',
    poster: '',
    sources: sources,
  );
  return t!;
}

void main() {
  group('HLS parse', () {
    test('induk: varian, audio terpisah, pilih varian = label', () {
      const teks = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Jepang",DEFAULT=YES,URI="audio/jp.m3u8"
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Inggris",URI="audio/en.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360,AUDIO="aud"
v360.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="aud"
v720.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,AUDIO="aud"
v1080.m3u8
''';
      final induk = bacaIndukHls(
        teks,
        Uri.parse('https://cdn.test/x/master.m3u8'),
      );
      expect(induk.varian, hasLength(3));
      expect(induk.audio, hasLength(2));
      final pilihan = pilihVarianHls(induk.varian, 720);
      expect(pilihan.label, '720p');
      expect(pilihan.url, 'https://cdn.test/x/v720.m3u8');
      expect(induk.audioUntuk(pilihan.grupAudio)?.nama, 'Jepang');
      // Target di bawah semua varian -> terendah; di atas -> tertinggi.
      expect(pilihVarianHls(induk.varian, 144).label, '360p');
      expect(pilihVarianHls(induk.varian, 2160).label, '1080p');
    });

    test('media: MAP + byte-range eksplisit dan lanjutan', () {
      const teks = '''
#EXTM3U
#EXT-X-VERSION:7
#EXT-X-MAP:URI="init.mp4",BYTERANGE="100@0"
#EXTINF:6.0,
#EXT-X-BYTERANGE:1000@100
media.mp4
#EXTINF:6.0,
#EXT-X-BYTERANGE:1000
media.mp4
#EXTINF:4.0,
seg3.m4s
#EXT-X-ENDLIST
''';
      final media = bacaMediaHls(teks, Uri.parse('https://cdn.test/x/v.m3u8'));
      expect(media.bagian, hasLength(4));
      expect(media.bagian[0].url, 'https://cdn.test/x/init.mp4');
      expect(media.bagian[0].rentang?.panjang, 100);
      expect(media.bagian[1].rentang?.offset, 100);
      // Tanpa @offset: lanjutan akhir segmen sebelumnya (100+1000).
      expect(media.bagian[2].rentang?.offset, 1100);
      expect(media.bagian[2].rentang?.akhir, 2099);
      expect(media.bagian[3].rentang, isNull);
      expect(media.durasiTotal, 16);
    });

    test('tanpa ENDLIST ditolak, KEY non-NONE ditolak, NONE lolos', () {
      const live = '#EXTM3U\n#EXTINF:6,\na.ts\n';
      expect(
        () => bacaMediaHls(live, Uri.parse('https://x.test/v.m3u8')),
        throwsA(isA<GalatHls>()),
      );
      const enkripsi =
          '#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="k.bin"\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n';
      expect(
        () => bacaMediaHls(enkripsi, Uri.parse('https://x.test/v.m3u8')),
        throwsA(isA<GalatHls>()),
      );
      const sampleAes =
          '#EXTM3U\n#EXT-X-SESSION-KEY:METHOD=SAMPLE-AES,URI="k"\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=1\nv.m3u8\n';
      expect(
        () => bacaIndukHls(sampleAes, Uri.parse('https://x.test/m.m3u8')),
        throwsA(isA<GalatHls>()),
      );
      const none =
          '#EXTM3U\n#EXT-X-KEY:METHOD=NONE\n#EXTINF:6,\na.ts\n#EXT-X-ENDLIST\n';
      expect(
        bacaMediaHls(none, Uri.parse('https://x.test/v.m3u8')).bagian,
        hasLength(1),
      );
    });
  });

  group('magic bytes + content-type', () {
    test('mp4/webm/ts sah, html/json/plain dan sampah ditolak', () {
      expect(galatMagicBytes(mp4(), 'video/mp4'), isNull);
      expect(
        galatMagicBytes([0x1A, 0x45, 0xDF, 0xA3, ...List.filled(12, 0)], null),
        isNull,
      );
      expect(
        galatMagicBytes([0x47, ...List.filled(15, 0)], 'video/MP2T'),
        isNull,
      );
      expect(galatMagicBytes(mp4(), 'text/html; charset=utf-8'), isNotNull);
      expect(galatMagicBytes(mp4(), 'application/json'), isNotNull);
      expect(galatMagicBytes(mp4(), 'text/plain'), isNotNull);
      expect(
        galatMagicBytes(utf8.encode('<html>galat server</html>'), 'video/mp4'),
        isNotNull,
      );
      expect(galatMagicBytes([1, 2, 3], null), isNotNull);
      // Audio terpisah: ADTS sah hanya sebagai audio.
      final adts = [0xFF, 0xF1, ...List.filled(14, 0)];
      expect(galatMagicBytes(adts, null, audio: true), isNull);
      expect(galatMagicBytes(adts, null), isNotNull);
    });

    test('total resume benar (tidak dobel posisi mulai)', () {
      expect(
        totalResumeUnduhan(
          statusCode: 206,
          mulai: 400,
          contentLength: 600,
          contentRange: 'bytes 400-999/1000',
        ),
        1000,
      );
      expect(
        totalResumeUnduhan(
          statusCode: 206,
          mulai: 400,
          contentLength: 600,
          contentRange: null,
        ),
        1000,
      );
      expect(
        totalResumeUnduhan(
          statusCode: 200,
          mulai: 0,
          contentLength: 1000,
          contentRange: null,
        ),
        1000,
      );
      expect(awalContentRange('bytes 400-999/1000'), 400);
    });
  });

  group('manajer unduhan', () {
    late Directory root;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('kyora_unduhan_test');
    });
    tearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });

    test('antrean paralel terbatas persis 3', () async {
      var jalan = 0;
      var maksJalan = 0;
      final klien = MockClient((req) async {
        jalan++;
        maksJalan = jalan > maksJalan ? jalan : maksJalan;
        await Future<void>.delayed(const Duration(milliseconds: 60));
        jalan--;
        return http.Response.bytes(mp4(), 200);
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (t) async => [
          sumber('https://cdn.test/${t.episodeSlug}.mp4'),
        ],
      );
      for (var i = 0; i < 5; i++) {
        await antre(m, 'ep-$i', [sumber('https://lama.test/ep-$i.mp4')]);
      }
      for (var i = 0; i < 5; i++) {
        await tungguSelesai(m, 'ep-$i');
        expect(m.byEpisode('ep-$i')!.status, 'done');
      }
      expect(maksJalan, DownloadManager.maxParalel);
      expect(DownloadManager.maxParalel, 3);
    });

    test('URL disegarkan saat mulai, bukan beku saat enqueue', () async {
      final diminta = <String>[];
      final klien = MockClient((req) async {
        diminta.add(req.url.toString());
        return http.Response.bytes(mp4(), 200);
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://segar.test/video.mp4')],
      );
      await antre(m, 'ep-1', [sumber('https://beku.test/video.mp4')]);
      await tungguSelesai(m, 'ep-1');
      expect(diminta, ['https://segar.test/video.mp4']);
      expect(m.byEpisode('ep-1')!.status, 'done');
    });

    test('resume 206: total dari Content-Range, isi tersambung', () async {
      final isi = mp4(100);
      final dir = Directory('${root.path}/guest/ep-1')
        ..createSync(recursive: true);
      File('${dir.path}/video.part').writeAsBytesSync(isi.sublist(0, 40));
      String? range;
      final klien = MockClient((req) async {
        range = req.headers['Range'];
        return http.Response.bytes(
          isi.sublist(40),
          206,
          headers: {'content-range': 'bytes 40-99/100'},
        );
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://cdn.test/video.mp4')],
      );
      final t = await antre(m, 'ep-1', [sumber('https://cdn.test/video.mp4')]);
      await tungguSelesai(m, 'ep-1');
      expect(range, 'bytes=40-');
      expect(t.status, 'done');
      expect(t.total, 100);
      expect(File(t.filePath).lengthSync(), 100);
    });

    test('HTTP 416 saat resume: part dibuang, ulang dari awal', () async {
      final dir = Directory('${root.path}/guest/ep-1')
        ..createSync(recursive: true);
      File('${dir.path}/video.part').writeAsBytesSync(List.filled(500, 9));
      final permintaan = <String?>[];
      final klien = MockClient((req) async {
        permintaan.add(req.headers['Range']);
        if (req.headers.containsKey('Range')) {
          return http.Response('range tidak valid', 416);
        }
        return http.Response.bytes(mp4(80), 200);
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://cdn.test/video.mp4')],
      );
      final t = await antre(m, 'ep-1', [sumber('https://cdn.test/video.mp4')]);
      await tungguSelesai(m, 'ep-1');
      expect(permintaan, ['bytes=500-', null]);
      expect(t.status, 'done');
      expect(File(t.filePath).lengthSync(), 80);
    });

    test('halaman HTML 200 ditolak, part sampah dibuang', () async {
      final klien = MockClient(
        (_) async => http.Response(
          '<html>galat</html>',
          200,
          headers: {'content-type': 'text/html'},
        ),
      );
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://cdn.test/video.mp4')],
      );
      final t = await antre(m, 'ep-1', [sumber('https://cdn.test/video.mp4')]);
      await tungguSelesai(m, 'ep-1');
      expect(t.status, 'error');
      expect(t.error, contains('halaman web'));
      expect(File('${t.directory}/video.part').existsSync(), isFalse);
    });

    test('per-akun: daftar terisolasi saat ganti akun', () async {
      final klien = MockClient((_) async => http.Response.bytes(mp4(), 200));
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://cdn.test/video.mp4')],
      );
      await m.setAccount('akun-a');
      await antre(m, 'ep-a', [sumber('https://cdn.test/a.mp4')]);
      await tungguSelesai(m, 'ep-a');
      await m.setAccount('akun-b');
      expect(m.tasks, isEmpty);
      await antre(m, 'ep-b', [sumber('https://cdn.test/b.mp4')]);
      await tungguSelesai(m, 'ep-b');
      expect(m.byEpisode('ep-b')!.directory, contains('akun-b'));
      await m.setAccount('akun-a');
      expect(m.tasks.map((t) => t.episodeSlug), ['ep-a']);
      expect(m.byEpisode('ep-a')!.status, 'done');
    });

    test('HLS audio terpisah + MAP + resume segmen parsial', () async {
      final segVideo = [
        mp4(40),
        [0x47, ...List.filled(39, 2)],
        [0x47, ...List.filled(39, 3)],
      ];
      final diminta = <String>[];
      final klien = MockClient((req) async {
        final path = req.url.path;
        diminta.add(path);
        switch (path) {
          case '/master.m3u8':
            return http.Response(
              '#EXTM3U\n'
              '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Audio",DEFAULT=YES,URI="audio.m3u8"\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=900000,RESOLUTION=854x480,AUDIO="aud"\n'
              'video480.m3u8\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="aud"\n'
              'video.m3u8\n',
              200,
            );
          case '/video.m3u8':
            return http.Response(
              '#EXTM3U\n#EXT-X-MAP:URI="init.mp4"\n'
              '#EXTINF:6,\nseg1.m4s\n#EXTINF:6,\nseg2.m4s\n#EXT-X-ENDLIST\n',
              200,
            );
          case '/audio.m3u8':
            return http.Response(
              '#EXTM3U\n#EXTINF:12,\naudio1.aac\n#EXT-X-ENDLIST\n',
              200,
            );
          case '/init.mp4':
            return http.Response.bytes(segVideo[0], 200);
          case '/seg1.m4s':
            return http.Response.bytes(segVideo[1], 200);
          case '/seg2.m4s':
            return http.Response.bytes(segVideo[2], 200);
          case '/audio1.aac':
            return http.Response.bytes([
              0xFF,
              0xF1,
              ...List.filled(30, 7),
            ], 200);
          default:
            return http.Response('tidak ada', 404);
        }
      });
      // Catatan resume: init+seg1 sudah utuh (80 byte), lalu ada
      // segmen parsial 10 byte sampah yang harus dipotong.
      final dir = Directory('${root.path}/guest/ep-hls')
        ..createSync(recursive: true);
      File('${dir.path}/video.part').writeAsBytesSync([
        ...segVideo[0],
        ...segVideo[1],
        ...List.filled(10, 0xEE),
      ]);
      File('${dir.path}/video.seg').writeAsStringSync('720p/3/4 2 80');

      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [
          sumber('https://cdn.test/master.m3u8', quality: '720p'),
        ],
      );
      final t = await antre(m, 'ep-hls', [
        sumber('https://cdn.test/master.m3u8', quality: '720p'),
      ]);
      await tungguSelesai(m, 'ep-hls');
      expect(t.status, 'done', reason: t.error);
      expect(t.quality, '720p'); // label = varian terpilih
      expect(t.filePath, endsWith('index.m3u8'));
      // Segmen yang sudah utuh tidak diunduh ulang.
      expect(diminta, isNot(contains('/init.mp4')));
      expect(diminta, isNot(contains('/seg1.m4s')));
      expect(diminta, contains('/seg2.m4s'));
      expect(diminta, contains('/audio1.aac'));
      final video = File('${dir.path}/video.mp4').readAsBytesSync();
      expect(video, [...segVideo[0], ...segVideo[1], ...segVideo[2]]);
      expect(File('${dir.path}/audio.m4a').existsSync(), isTrue);
      expect(
        File('${dir.path}/index.m3u8').readAsStringSync(),
        contains('TYPE=AUDIO'),
      );
      expect(t.ukuranDisk, video.length + 32);
    });

    test('HLS byte-range: Range dikirim, 200 dipotong sendiri', () async {
      final berkas = [...mp4(50), ...List.filled(50, 5)];
      final rangeDiminta = <String?>[];
      final klien = MockClient((req) async {
        if (req.url.path == '/v.m3u8') {
          return http.Response(
            '#EXTM3U\n#EXTINF:6,\n#EXT-X-BYTERANGE:50@0\nmedia.mp4\n'
            '#EXTINF:6,\n#EXT-X-BYTERANGE:50\nmedia.mp4\n#EXT-X-ENDLIST\n',
            200,
          );
        }
        rangeDiminta.add(req.headers['Range']);
        // Server mengabaikan Range: balas 200 berkas utuh.
        return http.Response.bytes(berkas, 200);
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (_) async => [sumber('https://cdn.test/v.m3u8')],
      );
      final t = await antre(m, 'ep-br', [sumber('https://cdn.test/v.m3u8')]);
      await tungguSelesai(m, 'ep-br');
      expect(t.status, 'done', reason: t.error);
      expect(rangeDiminta, ['bytes=0-49', 'bytes=50-99']);
      expect(File(t.filePath).readAsBytesSync(), berkas);
    });

    test('retry-all mengantre ulang yang gagal', () async {
      var gagal = true;
      final klien = MockClient((_) async {
        if (gagal) return http.Response('sibuk', 503);
        return http.Response.bytes(mp4(), 200);
      });
      final m = await manajer(
        root,
        () => klien,
        penyegar: (t) async => [
          sumber('https://cdn.test/${t.episodeSlug}.mp4'),
        ],
      );
      await antre(m, 'ep-1', [sumber('https://cdn.test/1.mp4')]);
      await antre(m, 'ep-2', [sumber('https://cdn.test/2.mp4')]);
      await tungguSelesai(m, 'ep-1');
      await tungguSelesai(m, 'ep-2');
      expect(m.tasks.every((t) => t.status == 'error'), isTrue);
      gagal = false;
      await m.retryAll();
      await tungguSelesai(m, 'ep-1');
      await tungguSelesai(m, 'ep-2');
      expect(m.tasks.every((t) => t.status == 'done'), isTrue);
    });
  });
}
