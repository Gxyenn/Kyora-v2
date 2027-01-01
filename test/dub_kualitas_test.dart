import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/hls_unduh.dart';
import 'package:kyora/data/models.dart';

Map<String, dynamic> payloadEpisode() => {
  'title': 'ONE PIECE Episode 1180',
  'episode': {'number': 1180, 'slug': 'watch-one-piece-episode-1180-1a877'},
  'available_audio': ['sub', 'dub'],
  'selected_server': 1,
  'subtitles': [
    {'label': 'Indonesian', 'lang': 'id', 'url': 'https://cdn.test/id.vtt'},
  ],
  'servers': [
    {
      'server': 1,
      'name': 'Server 1',
      'provider': 'HiAnime Sub (HLS)',
      'audio': 'sub',
      'available': true,
      'streams': [
        {
          'quality': '1080p',
          'type': 'm3u8',
          'url': 'https://cdn.test/sub/m.m3u8',
          'headers': {'Referer': 'https://anisrc.com/'},
        },
      ],
      'subtitles': [
        {'label': 'Indonesian', 'lang': 'id', 'url': 'https://cdn.test/id.vtt'},
      ],
    },
    {
      'server': 2,
      'name': 'Server 2',
      'provider': 'HiAnime Sub Backup (HLS)',
      'audio': 'sub',
      'available': true,
      'streams': [
        {
          'quality': 'Auto',
          'type': 'm3u8',
          'url': 'https://cdn.test/sub2/m.m3u8',
        },
      ],
    },
    {
      'server': 3,
      'name': 'Server 3',
      'provider': 'HiAnime Dub (HLS)',
      'audio': 'dub',
      'available': true,
      'streams': [
        {
          'quality': '1080p',
          'type': 'm3u8',
          'url': 'https://cdn.test/dub/m.m3u8',
        },
      ],
      // Dub tanpa subtitle: daftar kosong eksplisit.
      'subtitles': <dynamic>[],
    },
  ],
};

void main() {
  group('dub: audio server + available_audio', () {
    test('parse audio, label server, dan pilihan audio', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      expect(video.availableAudio, ['sub', 'dub']);
      expect(video.adaPilihanAudio, isTrue);
      expect(video.audioAktif, 'sub');
      expect(video.servers.map((s) => s.label), [
        'Server 1 · Sub',
        'Server 2 · Sub',
        'Server 3 · Dub',
      ]);
      expect(video.serverUntukAudio('dub')?.nomor, 3);
      expect(video.serverUntukAudio('sub')?.nomor, 1);
    });

    test('available_audio diturunkan dari servers bila tidak dikirim', () {
      final payload = payloadEpisode()..remove('available_audio');
      final video = EpisodeVideo.fromJson(payload);
      expect(video.availableAudio, containsAll(['sub', 'dub']));
      expect(video.adaPilihanAudio, isTrue);
    });

    test('dub tanpa subtitle tidak mewarisi subtitle sub', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      expect(video.subtitles, hasLength(1));
      final dub = video.withServer(3);
      expect(dub.selectedServer, 3);
      expect(dub.audioAktif, 'dub');
      expect(dub.subtitles, isEmpty);
      expect(dub.subtitlesFor(dub.streams.first), isEmpty);
    });

    test('pilihEpisodeServer menghormati audio pilihan', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      final dub = pilihEpisodeServer(video, '720p', 1, audio: 'dub');
      expect(dub.$1.selectedServer, 3);
      expect(dub.$2?.url, 'https://cdn.test/dub/m.m3u8');
      final sub = pilihEpisodeServer(video, '720p', 3, audio: 'sub');
      expect(sub.$1.selectedServer, 1);
    });

    test('audio pilihan tidak tersedia jatuh ke server yang ada', () {
      final payload = payloadEpisode();
      (payload['servers'] as List).removeWhere(
        (s) => (s as Map)['audio'] == 'dub',
      );
      payload['available_audio'] = ['sub'];
      final video = EpisodeVideo.fromJson(payload);
      final hasil = pilihEpisodeServer(video, '720p', 1, audio: 'dub');
      expect(hasil.$1.selectedServer, 1);
      expect(hasil.$2, isNotNull);
    });

    test('denganServerDari menggabung server dub + sub', () {
      final awal = EpisodeVideo.fromJson(payloadEpisode());
      final hanyaDub = EpisodeVideo.fromJson({
        'title': 'ONE PIECE Episode 1180',
        'available_audio': ['sub', 'dub'],
        'selected_server': 3,
        'servers': [
          {
            'server': 3,
            'audio': 'dub',
            'available': true,
            'streams': [
              {'type': 'm3u8', 'url': 'https://cdn.test/dub/m.m3u8'},
            ],
            'subtitles': <dynamic>[],
          },
        ],
      });
      final gabung = hanyaDub.denganServerDari(awal);
      expect(gabung.selectedServer, 3);
      expect(gabung.servers.map((s) => s.nomor), [1, 2, 3]);
      expect(gabung.adaPilihanAudio, isTrue);
      expect(gabung.withServer(1).streams.single.url,
          'https://cdn.test/sub/m.m3u8');
    });
  });

  group('dub: gabung server dan unduhan', () {
    test('sub tidak mewarisi subtitle response dub sesudah digabung', () {
      final awal = EpisodeVideo.fromJson(payloadEpisode());
      final dub = EpisodeVideo.fromJson({
        'selected_server': 3,
        'streams': [
          {'type': 'm3u8', 'url': 'https://cdn.test/dub/m.m3u8'},
        ],
        'servers': [
          {'server': 1, 'audio': 'sub', 'streams': <dynamic>[]},
          {'server': 3, 'audio': 'dub'},
        ],
      });
      expect(dub.selectedServer, 3);
      expect(dub.audioAktif, 'dub');
      final gabung = dub.denganServerDari(awal);
      expect(gabung.audioAktif, 'dub');
      expect(gabung.subtitles, isEmpty);
      for (final nomor in [1, 2]) {
        expect(gabung.withServer(nomor).streams, isNotEmpty);
        expect(gabung.withServer(nomor).subtitles, hasLength(1));
      }
    });

    test('server dub mati tidak ditawarkan', () {
      final payload = payloadEpisode();
      ((payload['servers'] as List)[2] as Map)['available'] = false;
      expect(EpisodeVideo.fromJson(payload).adaPilihanAudio, isFalse);
    });

    test('unduhan dan menu server mengikuti audio', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      expect(
        semuaStreamUnduh(video, 3, audio: 'dub').map((s) => s.url),
        ['https://cdn.test/dub/m.m3u8'],
      );
      expect(video.serverSeaudio.map((s) => s.nomor), [1, 2]);
      expect(video.withServer(3).serverSeaudio.map((s) => s.nomor), [3]);
    });
  });

  group('kualitas jujur', () {
    test('label 1080p API untuk master HLS menjadi Auto', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      expect(video.streams.single.quality, 'Auto');
      final mp4 = VideoStream.fromJson({
        'url': 'https://cdn.test/v.mp4',
        'quality': '720p',
        'type': 'mp4',
      });
      expect(mp4.quality, '720p');
    });

    test('parser varian master: RESOLUTION + BANDWIDTH', () {
      const playlist = '#EXTM3U\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360\n'
          '360/index.m3u8\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720\n'
          '720/index.m3u8\n'
          '#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080\n'
          '1080/index.m3u8\n';
      final induk = bacaIndukHls(
        playlist,
        Uri.parse('https://cdn.test/sub/m.m3u8'),
      );
      expect(induk.varian, hasLength(3));
      expect(induk.varian.last.tinggi, 1080);
      expect(induk.varian.last.bandwidth, 5000000);
      expect(induk.varian.last.url, 'https://cdn.test/sub/1080/index.m3u8');
    });

    test('varianKualitasHls: dedupe tinggi, tanpa RESOLUTION dibuang', () {
      const daftar = [
        VarianHls(
          url: 'https://cdn.test/720a.m3u8',
          tinggi: 720,
          bandwidth: 100,
        ),
        VarianHls(
          url: 'https://cdn.test/720b.m3u8',
          tinggi: 720,
          bandwidth: 200,
        ),
        VarianHls(url: 'https://cdn.test/x.m3u8', tinggi: 0, bandwidth: 999),
        VarianHls(
          url: 'https://cdn.test/360.m3u8',
          tinggi: 360,
          bandwidth: 50,
        ),
      ];
      final hasil = varianKualitasHls(daftar);
      expect(hasil.map((v) => v.label), ['720p', '360p']);
      expect(hasil.first.url, 'https://cdn.test/720b.m3u8');
    });

    test('opsi player: Auto + varian terbukti, memilih = URL varian', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      final master = video.streams.single;
      final opsi = opsiKualitasPlayer(video.streams, {
        master.url: const [
          VarianHls(
            url: 'https://cdn.test/sub/360.m3u8',
            tinggi: 360,
            bandwidth: 1,
          ),
          VarianHls(
            url: 'https://cdn.test/sub/1080.m3u8',
            tinggi: 1080,
            bandwidth: 2,
          ),
          VarianHls(
            url: 'https://cdn.test/sub/720.m3u8',
            tinggi: 720,
            bandwidth: 3,
          ),
        ],
      });
      expect(opsi.map((s) => s.quality), ['1080p', '720p', '360p', 'Auto']);
      final dipilih = opsi.firstWhere((s) => s.quality == '720p');
      expect(dipilih.url, 'https://cdn.test/sub/720.m3u8');
      expect(dipilih.headers['Referer'], 'https://anisrc.com/');
      expect(opsi.last.url, master.url);
    });

    test('playlist tak terbaca = Auto saja', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      final opsi = opsiKualitasPlayer(video.streams, const {});
      expect(opsi.map((s) => s.quality), ['Auto']);
    });

    test('pilihan unduh HLS Auto, urutan sumber Auto dulu', () {
      final video = EpisodeVideo.fromJson(payloadEpisode());
      final streams = semuaStreamUnduh(video, 1, audio: 'dub');
      expect(pilihanKualitasUnduh(streams), ['Auto']);
      // Sumber dub didahulukan di antara HLS.
      expect(streams.first.url, 'https://cdn.test/dub/m.m3u8');
      final urut = urutStreamUnduh([
        VideoStream.fromJson({
          'url': 'https://cdn.test/a.mp4',
          'quality': '720p',
        }),
        video.streams.single,
      ], 'Auto');
      expect(urut.first.quality, 'Auto');
    });
  });
}
