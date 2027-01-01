import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';

Map<String, dynamic> server(String audio, int n) => {
  'server': n,
  'audio': audio,
  'available': true,
  'streams': [
    {'type': 'm3u8', 'url': 'https://cdn.test/$audio$n/m.m3u8'},
  ],
};

Map<String, dynamic> subs(String nama) => {
  'url': 'https://cdn.test/$nama.vtt',
  'label': 'Indonesian',
  'lang': 'id',
};

/// Bentuk response episode VelyDocs v3.4: `servers[]` hanya audio aktif,
/// nomor server mulai dari 1 di tiap audio.
Map<String, dynamic> payload() => {
  'title': 'ONE PIECE Episode 1180',
  'selected_audio': 'sub',
  'selected_server': 1,
  'available_audio': ['sub', 'dub'],
  'subtitles': [subs('sub')],
  'subtitles_by_audio': {
    'sub': [subs('sub')],
    'dub': [subs('dub')],
  },
  'servers': [server('sub', 1), server('sub', 2)],
  'servers_by_audio': {
    'sub': [server('sub', 1), server('sub', 2)],
    'dub': [server('dub', 1)],
  },
};

void main() {
  test('Sub dan Dub bernomor sama tidak saling menimpa', () {
    final video = EpisodeVideo.fromJson(payload());
    expect(video.servers.map((s) => s.label), [
      'Server 1 · Sub',
      'Server 2 · Sub',
      'Server 1 · Dub',
    ]);
    expect(video.audioAktif, 'sub');
    expect(video.serverSeaudio.map((s) => s.nomorApi), [1, 2]);
  });

  test('pindah ke Dub memakai stream dan subtitle Dub', () {
    final video = EpisodeVideo.fromJson(payload());
    final dub = video.withServer(video.serverUntukAudio('dub')!.nomor);
    expect(dub.audioAktif, 'dub');
    expect(dub.streams.single.url, 'https://cdn.test/dub1/m.m3u8');
    expect(dub.subtitles.single.url, 'https://cdn.test/dub.vtt');
    final sub = dub.withServer(1);
    expect(sub.streams.single.url, 'https://cdn.test/sub1/m.m3u8');
    expect(sub.subtitles.single.url, 'https://cdn.test/sub.vtt');
  });

  test('server utama dihitung dari nomor API di kedua audio', () {
    final video = EpisodeVideo.fromJson(payload());
    final dub = pilihEpisodeServer(video, '720p', 2, audio: 'dub');
    expect(dub.$1.audioAktif, 'dub');
    expect(dub.$2?.url, 'https://cdn.test/dub1/m.m3u8');
  });

  test('response ?audio=dub tanpa servers_by_audio digabung benar', () {
    final awal = payload()
      ..remove('servers_by_audio')
      ..remove('subtitles_by_audio');
    final hanyaDub = EpisodeVideo.fromJson({
      'selected_audio': 'dub',
      'selected_server': 1,
      'available_audio': ['sub', 'dub'],
      'servers': [server('dub', 1)],
    });
    final gabung = hanyaDub.denganServerDari(EpisodeVideo.fromJson(awal));
    expect(gabung.audioAktif, 'dub');
    expect(gabung.servers.map((s) => s.nomor), [1, 2, offsetDub + 1]);
    expect(
      gabung.withServer(1).streams.single.url,
      'https://cdn.test/sub1/m.m3u8',
    );
  });
}
