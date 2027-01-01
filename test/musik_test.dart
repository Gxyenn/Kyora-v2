import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/music.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('musik memakai rute /music, mode anime tidak berubah', () async {
    SharedPreferences.setMockInitialValues({});
    final alamat = <Uri>[];
    final api = CatalogApi(
      await SharedPreferences.getInstance(),
      baseUrl: 'https://kyora.test/anime',
      client: MockClient((request) async {
        alamat.add(request.url);
        return http.Response('{"data":[{"id":"1","title":"Lagu"}]}', 200);
      }),
    );
    final lagu = await api.musikTrending('id');
    expect(lagu.single.judul, 'Lagu');
    expect(alamat.single.path, '/music/trending');
    expect(alamat.single.queryParameters['country'], 'id');
    expect(api.mode, 'anime');
    api.dispose();
  });

  test('stream penuh didahulukan, embed dilewati', () {
    final detail = DetailLagu.fromJson({
      'id': '1',
      'streams': [
        {'type': 'm4a', 'is_full_track': false, 'url': 'https://a.test/p.m4a'},
        {'type': 'embed', 'is_full_track': true, 'url': 'https://a.test/e'},
        {'type': 'm3u8', 'is_full_track': true, 'url': 'https://a.test/f.m3u8'},
      ],
    });
    expect(detail.bisaDiputar.map((s) => s.tipe), ['m3u8', 'm4a']);
  });

  test('server cadangan hanya server lain dengan audio sama', () {
    Map<String, dynamic> server(int n, String audio) => {
      'server': n,
      'audio': audio,
      'streams': [
        {'type': 'm3u8', 'url': 'https://a.test/$n.m3u8'},
      ],
    };
    final video = EpisodeVideo.fromJson({
      'selected_server': 1,
      'servers': [server(1, 'sub'), server(2, 'sub'), server(3, 'dub')],
    });
    final cadangan = cadanganServer(video);
    expect(cadangan.map((c) => c.$1.selectedServer), [2]);
  });
}
