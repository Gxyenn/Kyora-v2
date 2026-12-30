import 'dart:convert';
import 'dart:typed_data';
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
  test('google client id diambil dari konfigurasi server', () async {
    late http.Request request;
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'application-test',
      client: MockClient((r) async {
        request = r;
        return http.Response(
          '{"data":{"google_client_id":"abc.apps.googleusercontent.com"}}',
          200,
        );
      }),
    );
    expect(await api.googleClientId(), 'abc.apps.googleusercontent.com');
    expect(request.url.path, endsWith('/app/config'));
    expect(request.headers['x-kyora-token'], 'application-test');
    api.dispose();
  });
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

  test(
    'profile media, activity, inbox, feedback attachment and xp routes',
    () async {
      final seen = <String>[];
      final api = CloudApi(
        baseUrl: _testCloud,
        appToken: 'test',
        client: MockClient((r) async {
          final path = r.url.path.replaceFirst('/functions/v1/kyora', '');
          seen.add('${r.method} $path?${r.url.query}');
          if (path == '/media') {
            expect(r.headers['content-type'], 'image/png');
            expect(r.headers['x-jenis'], 'feedback');
            expect(r.bodyBytes, [1, 2, 3]);
            return http.Response('{"data":{"url":"/media/a.png"}}', 200);
          }
          if (path == '/profile') {
            final body = jsonDecode(r.body) as Map;
            return http.Response(
              jsonEncode({
                'data': {
                  'id': 'u1',
                  'name': 'Nakama',
                  'avatar_url': body['avatar_url'],
                  'background_url': body['background_url'],
                },
              }),
              200,
            );
          }
          if (path == '/people') {
            return http.Response(
              '{"data":{"id":"u2","name":"Teman","xp":100}}',
              200,
            );
          }
          if (path == '/people/activity') {
            return http.Response(
              '{"data":{"visible":true,"comments":[],"history":[]}}',
              200,
            );
          }
          if (path == '/inbox') {
            if (r.method == 'DELETE') return http.Response('{"data":{}}', 200);
            return http.Response(
              '{"data":{"unread":1,"items":[{"id":"i1","kind":"reply","title":"Hai"}]}}',
              200,
            );
          }
          if (path == '/xp/add') {
            return http.Response(
              '{"data":{"gained":120,"total":2100,"kyrstal":25}}',
              200,
            );
          }
          return http.Response('{"data":{"ok":true}}', 200);
        }),
      );
      final url = await api.uploadMedia(
        Uint8List.fromList([1, 2, 3]),
        'image/png',
        'feedback',
      );
      expect(url, 'https://kyora-backend.test/media/a.png');
      final saved = await api.saveProfile({
        'sub': 'u1',
        'avatar_url': 'https://a',
      });
      expect(saved.avatar, 'https://a');
      expect((await api.publicProfile('u2')).name, 'Teman');
      expect((await api.profileActivity('u2')).visible, true);
      await api.setActivityPublic(false);
      await api.setAvatarFrame('dev_gold');
      await api.setTagStyle('neon', premium: true);
      await api.deleteHistoryEpisode('u1', 'ep-1');
      await api.sendFeedback(
        sub: 'u1',
        body: 'Saran',
        category: 'Saran',
        images: ['https://kyora-backend.test/media/a.png'],
      );
      final gain = await api.xpAdd(60);
      expect(gain.gained, 120);
      expect(gain.kyrstal, 25);
      expect(seen.any((s) => s.startsWith('POST /media?')), true);
      expect(seen.any((s) => s.contains('GET /people?')), true);
      expect(
        seen.any((s) => s.startsWith('POST /profile/activity-visibility?')),
        true,
      );
      expect(
        seen.any((s) => s.startsWith('POST /profile/avatar-frame?')),
        true,
      );
      expect(
        seen.any((s) => s.startsWith('POST /profile/dev-tag-style?')),
        true,
      );
      expect(seen.any((s) => s.startsWith('DELETE /history?')), true);
      expect(seen.any((s) => s.startsWith('POST /xp/add?')), true);
      api.dispose();
    },
  );

  test('premium admin routes support monitoring, revoke and kelola', () async {
    final seen = <String>[];
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'test',
      client: MockClient((r) async {
        final path = r.url.path.replaceFirst('/functions/v1/kyora', '');
        seen.add('${r.method} $path?${r.url.query}');
        if (path == '/premium/subscribers') {
          return http.Response(
            '{"data":[{"user_id":"u1","name":"Nakama","active":true}]}',
            200,
          );
        }
        if (path == '/premium/midtrans/sync') {
          return http.Response('{"data":{"status":"settlement"}}', 200);
        }
        if (path == '/premium/revoke') {
          return http.Response('{"data":{"jenis":"sebagian"}}', 200);
        }
        if (path == '/premium/mode') {
          return http.Response('{"data":{"mode":"manual"}}', 200);
        }
        if (path == '/premium/qris-setting') {
          return http.Response('{"data":{"merchant":"DANA"}}', 200);
        }
        return http.Response('{"data":{"ok":true}}', 200);
      }),
    );
    final subs = await api.premiumSubscribers(query: 'nak');
    expect(subs.single.name, 'Nakama');
    expect(await api.premiumMidtransSync('ord-1'), 'settlement');
    expect(await api.premiumRevoke('u1', days: 3, reason: 'Uji'), false);
    await api.premiumHapusRiwayat(['h1']);
    expect(await api.premiumMode(), true);
    expect(await api.premiumMode(baru: true), true);
    expect(await api.premiumSimpanQris('QRIS'), 'DANA');
    expect(seen.any((s) => s.contains('GET /premium/subscribers?q=nak')), true);
    expect(seen.any((s) => s.contains('POST /premium/history/delete')), true);
    api.dispose();
  });

  test('skip learning routes use GET /skip and POST /skip/sample', () async {
    final seen = <String>[];
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'test',
      client: MockClient((r) async {
        final path = r.url.path.replaceFirst('/functions/v1/kyora', '');
        seen.add('${r.method} $path?${r.url.query}');
        if (path == '/skip') {
          return http.Response(
            '{"data":{"op":{"mulai":5,"selesai":90},"sumber":"manual"}}',
            200,
          );
        }
        return http.Response('{"data":{"dicatat":true}}', 200);
      }),
    );
    final skip = await api.skipTimes(
      anime: 'a',
      episode: '1',
      title: 'Anime',
      durationSeconds: 1400,
    );
    expect(skip.op?.selesai, 90);
    await api.skipSample(anime: 'a', episode: '1', from: 10, to: 100);
    expect(seen.first, contains('GET /skip?anime=a&episode=1'));
    expect(seen.last, contains('POST /skip/sample?'));
    api.dispose();
  });

  test('backup developer routes follow the /admin/backup contract', () async {
    final seen = <String>[];
    final api = CloudApi(
      baseUrl: _testCloud,
      appToken: 'test',
      client: MockClient((r) async {
        final path = r.url.path.replaceFirst('/functions/v1/kyora', '');
        seen.add('${r.method} $path ${r.body}');
        return http.Response(switch (path) {
          '/admin/backup/status' =>
            '{"data":{"drive_terhubung":true,'
                '"drive_email":"dev@kyora.test","konfigurasi_siap":true}}',
          '/admin/backup/buat' =>
            '{"data":{"nama":"kyora-2026-12-31.zip","ukuran":1468006,'
                '"waktu":"2026-12-31T00:40:00Z","terupload_drive":true}}',
          '/admin/backup/drive/daftar' =>
            '{"data":{"items":[{"id":"drive-1",'
                '"nama":"kyora-2026-12-31.zip","ukuran":1468006,'
                '"waktu":"2026-12-31T00:40:00Z"}]}}',
          _ => '{"data":{"ok":true}}',
        }, 200);
      }),
    );
    final status = await api.backupStatus();
    expect(status.terhubung, true);
    expect(status.email, 'dev@kyora.test');
    expect(status.konfigurasiSiap, true);
    final hasil = await api.backupBuat();
    expect(hasil.nama, 'kyora-2026-12-31.zip');
    expect(hasil.ukuran, 1468006);
    expect(hasil.teruploadDrive, true);
    final daftar = await api.backupDriveDaftar();
    expect(daftar.single.id, 'drive-1');
    expect(daftar.single.waktu, '2026-12-31T00:40:00Z');
    await api.backupDriveRestore('drive-1');
    expect(seen, [
      'GET /admin/backup/status ',
      'POST /admin/backup/buat {}',
      'GET /admin/backup/drive/daftar ',
      'POST /admin/backup/drive/restore {"id":"drive-1"}',
    ]);
    api.dispose();
  });
}
