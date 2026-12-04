import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  test('catalog URLs preserve original source and safely encode query', () {
    final api = CatalogApi(prefs);
    final uri = api.uri('search', {'q': 'A & B', 'page': '2'});
    expect(uri.host, 'velydocs.ai.studio');
    expect(uri.queryParameters['source'], 'kuramanime');
    expect(uri.queryParameters['q'], 'A & B');
    api.dispose();
  });
  test(
    'catalog responses are cached; fresh request bypasses cached content',
    () async {
      var calls = 0;
      final api = CatalogApi(
        prefs,
        client: MockClient((request) async {
          calls++;
          return http.Response(
            jsonEncode({'success': true, 'data': calls}),
            200,
          );
        }),
      );
      expect((await api.request('genres'))['data'], 1);
      expect((await api.request('genres'))['data'], 1);
      expect(calls, 1);
      expect((await api.request('genres', fresh: true))['data'], 2);
      expect(prefs.getKeys().every((key) => !key.contains('key=')), true);
      api.dispose();
    },
  );
  test(
    'offline falls back to stored catalog without inventing anime',
    () async {
      var offline = false;
      final api = CatalogApi(
        prefs,
        client: MockClient((request) async {
          if (offline) throw http.ClientException('offline');
          return http.Response(
            '{"success":true,"data":[{"slug":"real"}]}',
            200,
          );
        }),
      );
      await api.request('popular');
      offline = true;
      final result = await api.request('popular', fresh: true);
      expect(result['data'][0]['slug'], 'real');
      api.dispose();
    },
  );
  test(
    'episode URLs always refresh and never enter persistent or memory cache',
    () async {
      final requests = <http.Request>[];
      final api = CatalogApi(
        prefs,
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            '{"data":{"streams":[{"url":"https://video.test/a"}]}}',
            200,
          );
        }),
      );
      await api.episode('a__episode-1');
      await api.episode('a__episode-1');
      expect(requests.length, 2);
      expect(
        requests.every((r) => r.url.queryParameters['refresh'] == 'true'),
        true,
      );
      expect(
        requests.every((r) => r.headers['Cache-Control'] == 'no-cache'),
        true,
      );
      expect(prefs.getKeys().where((k) => k.contains('episode/')), isEmpty);
      api.dispose();
    },
  );
  test(
    'episode fresh-link failure falls back to original provider endpoint',
    () async {
      final requests = <http.Request>[];
      final api = CatalogApi(
        prefs,
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.queryParameters['refresh'] == 'true') {
            return http.Response('{}', 503);
          }
          return http.Response('{"data":{"streams":[]}}', 200);
        }),
      );
      await api.episode('episode');
      expect(requests.length, 2);
      expect(requests.last.url.queryParameters.containsKey('refresh'), false);
      api.dispose();
    },
  );
  test(
    'safe error messages never expose request URLs or credentials',
    () async {
      final api = CatalogApi(
        prefs,
        client: MockClient(
          (request) async => http.Response(
            '{"error":"https://secret.test/?token=private"}',
            500,
          ),
        ),
      );
      await expectLater(
        api.request('detail/x'),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.message.contains('private'),
            'does not leak body',
            false,
          ),
        ),
      );
      api.dispose();
    },
  );
  test(
    'genre filtering and cache cleanup leave account settings intact',
    () async {
      await prefs.setString('bookmarks:user-a', '[]');
      final api = CatalogApi(
        prefs,
        client: MockClient(
          (r) async => http.Response(
            '{"data":[{"slug":"hentai","name":"Hentai"},{"slug":"action","name":"Action"}]}',
            200,
          ),
        ),
      );
      expect((await api.genres()).map((g) => g.slug), ['action']);
      await api.clearCache();
      expect(prefs.getString('bookmarks:user-a'), '[]');
      expect(prefs.getKeys().any((key) => key.startsWith('catalog:')), false);
      api.dispose();
    },
  );
}
