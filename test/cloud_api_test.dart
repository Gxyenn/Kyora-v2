import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/cloud_api.dart';

const _testCloud = 'https://kyora-backend.test/functions/v1/kyora';

void main() {
  test(
    'Google token exchanges for Kyora session and requests preserve header contract',
    () async {
      final requests = <http.Request>[];
      final api = CloudApi(
        baseUrl: _testCloud,
        appToken: 'application-test',
        client: MockClient((r) async {
          requests.add(r);
          return http.Response(
            r.url.path.endsWith('/session')
                ? '{"data":{"token":"session-test"}}'
                : '{"data":{"id":"google-sub"}}',
            200,
          );
        }),
      );
      await api.createSession('google-id-test');
      await api.me();
      expect(requests.first.headers['x-google-id-token'], 'google-id-test');
      expect(requests.first.headers['x-kyora-token'], 'application-test');
      expect(requests.last.headers['x-kyora-session'], 'session-test');
      expect(requests.last.url.host, 'kyora-backend.test');
      api.dispose();
    },
  );
  test('401 retries only once with a refreshed session', () async {
    var requests = 0;
    var refreshes = 0;
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'test',
      client: MockClient((r) async {
        requests++;
        return http.Response(
          requests == 1 ? '{"error":"expired"}' : '{"data":{"id":"a"}}',
          requests == 1 ? 401 : 200,
        );
      }),
    );
    api.refreshSession = () async {
      refreshes++;
      api.session = 'fresh';
      return true;
    };
    expect((await api.me()).id, 'a');
    expect(requests, 2);
    expect(refreshes, 1);
    api.dispose();
  });
  test('persistent 401 cannot cause an authentication refresh loop', () async {
    var count = 0;
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'test',
      client: MockClient((r) async {
        count++;
        return http.Response('{"error":"expired"}', 401);
      }),
    );
    api.refreshSession = () async => true;
    await expectLater(api.me(), throwsA(isA<AppFailure>()));
    expect(count, 2);
    api.dispose();
  });
  test(
    'invalid application token is not treated as an expired Google session',
    () async {
      var refreshed = false;
      final api = CloudApi(
        baseUrl: _testCloud,
        appToken: 'wrong',
        client: MockClient(
          (r) async => http.Response('{"error":"Token tidak valid"}', 401),
        ),
      );
      api.refreshSession = () async {
        refreshed = true;
        return true;
      };
      await expectLater(api.me(), throwsA(isA<AppFailure>()));
      expect(refreshed, false);
      api.dispose();
    },
  );
  test(
    'history progress uses the original body envelope on the configured backend',
    () async {
      final api = CloudApi(
        baseUrl: _testCloud,
        appToken: 'test',
        client: MockClient((r) async {
          final body = jsonDecode(r.body) as Map;
          expect(r.url.path, '/functions/v1/kyora/history');
          expect(body['sub'], 'google-sub');
          expect(body['entry']['position_ms'], 1200);
          return http.Response('{"data":{}}', 200);
        }),
      );
      await api.call(
        'POST',
        '/history',
        body: {
          'sub': 'google-sub',
          'entry': {'position_ms': 1200},
        },
      );
      api.dispose();
    },
  );

  test(
    'comment like, delete, feedback and leaderboard use backend routes',
    () async {
      final seen = <String>[];
      final api = CloudApi(
        baseUrl: _testCloud,
        appToken: 'test',
        client: MockClient((r) async {
          final path = r.url.path.replaceFirst('/functions/v1/kyora', '');
          seen.add('${r.method} $path?${r.url.query}');
          if (path == '/comments/like') {
            return http.Response('{"data":{"likes":5,"liked":true}}', 200);
          }
          if (path == '/leaderboard/level') {
            return http.Response(
              '{"data":{"entries":[{"rank":1,"user_id":"u","username":"A","xp":1000,"level":2}]}}',
              200,
            );
          }
          if (path == '/clan/leaderboard') {
            return http.Response(
              '{"data":{"items":[{"rank":1,"clan_id":"c","name":"C","level":2,"total_xp":50}]}}',
              200,
            );
          }
          return http.Response('{"data":{"ok":true}}', 200);
        }),
      );
      expect(await api.likeComment('c1', true, sub: 'u1'), 5);
      await api.deleteComment('c1', sub: 'u1', email: 'a@b.test');
      await api.sendFeedback(sub: 'u1', body: 'Masukan', category: 'Saran');
      expect((await api.leaderboardLevel()).single.username, 'A');
      expect((await api.leaderboardClan()).single.name, 'C');
      expect(seen.any((s) => s.startsWith('POST /comments/like?')), true);
      expect(seen.any((s) => s.startsWith('DELETE /comments?')), true);
      expect(seen.any((s) => s.startsWith('POST /feedback?')), true);
      expect(
        seen.any((s) => s.contains('GET /leaderboard/level?limit=100')),
        true,
      );
      expect(seen.any((s) => s.contains('GET /clan/leaderboard?')), true);
      api.dispose();
    },
  );
}
