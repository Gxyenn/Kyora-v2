import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kyora/data/chat_gif.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/media_upload.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/clan_subscreens.dart';
import 'package:kyora/ui/screens/global_chat_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_extras.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:kyora/ui/widgets/warna_nama.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// GIF minimal sah: header + LSD tanpa GCT + frame-frame GCE + trailer.
Uint8List gifDenganDelay(List<int> delayCs) {
  final b = <int>[...utf8.encode('GIF89a'), 1, 0, 1, 0, 0, 0, 0];
  for (final d in delayCs) {
    b.addAll([0x21, 0xF9, 4, 0, d & 0xFF, (d >> 8) & 0xFF, 0, 0]);
    // Image descriptor 1x1 + LZW minimum + satu sub-blok + terminator.
    b.addAll([0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 0x01, 0]);
  }
  b.add(0x3B);
  return Uint8List.fromList(b);
}

class _Server {
  final permintaan = <String>[];
  bool onlineGagal = false;
  int online = 7;

  CloudApi get cloud => CloudApi(
    appToken: 'token-test',
    baseUrl: 'https://kyora.test',
    client: MockClient((r) async {
      final path = r.url.path;
      permintaan.add('${r.method} $path');
      http.Response json(Object data, [int status = 200]) =>
          http.Response(jsonEncode({'data': data}), status);
      switch (path) {
        case '/presence/online':
          return onlineGagal
              ? http.Response('{"error":"x"}', 500)
              : json({'online': online});
        case '/global/rooms':
          return json([
            {'id': 'umum', 'name': 'Umum', 'kind': 'room'},
            {'id': 'info', 'name': 'Pengumuman', 'kind': 'announcement'},
          ]);
        case '/global/messages':
          final room = r.url.queryParameters['room'];
          return json([
            {
              'id': 'm-stk',
              'user_id': 'orang',
              'body': '#stk https://x/stk.png',
              'created_at': 1767000000000,
              'author': {'name': 'AdminSatu', 'role': 'admin'},
            },
            if (room == 'umum')
              {
                'id': 'm-poll',
                'user_id': 'orang',
                'body': '#poll {"q":"Pilih?","o":["A","B"]}',
                'created_at': 1767000001000,
                'author': {'name': 'Nakama'},
              },
          ]);
        case '/inbox/thread':
          return json([
            {
              'id': 'dm-stk',
              'user_id': 'teman',
              'body': '#stk https://x/dm.png',
              'created_at': 1767000000000,
              'author': {'name': 'Teman'},
            },
          ]);
        case '/global/poll':
          return json({
            'm-poll': {
              'counts': [3, 1],
              'mine': -1,
            },
          });
        case '/clan/me':
          return json({});
        case '/clan/c1/chat':
          // Server: terbaru dulu; klien membalik jadi kronologis.
          return json({
            'online_count': 2,
            'items': [
              {
                'id': 'm2',
                'user_id': 'aku2',
                'name': 'Pembalas',
                'body': 'setuju',
                'reply_id': 'm1',
                'reply_name': 'PengirimAsal',
                'reply_preview': 'Stiker',
                'created_at': '2026-12-27T00:01:00Z',
              },
              {
                'id': 'm1',
                'user_id': 'orang',
                'name': 'PengirimAsal',
                'body': '#stk https://x/clan.png',
                'avatar_frame': 'kb001,nc=ve001',
                'created_at': '2026-12-27T00:00:00Z',
              },
            ],
          });
        case '/stiker':
          if (r.method == 'POST') {
            permintaan.add('POST /stiker ${r.body}');
            return json({});
          }
          return json({'stiker': [], 'maks': 30});
        default:
          return json({});
      }
    }),
  );
}

Widget _bungkus(Widget anak) => MaterialApp(
  theme: K.theme,
  home: MediaQuery(
    data: const MediaQueryData(size: Size(400, 800), disableAnimations: true),
    child: KyoraDimensScope(
      dimens: KyoraDimens.hitung(400),
      child: Scaffold(body: anak),
    ),
  ),
);

Future<AppState> _app(_Server server) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return AppState(prefs, cloud: server.cloud);
}

Finder _gambarUrl(String url) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is NetworkImage &&
      (w.image as NetworkImage).url == url,
);

/// Semua Image.network di test dijawab PNG 1x1 supaya tidak ada
/// NetworkImageLoadException (HttpClient test bawaan menjawab 400).
class _GambarHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _KlienGambar();
}

class _KlienGambar extends Fake implements HttpClient {
  @override
  bool autoUncompress = true;
  @override
  void close({bool force = false}) {}
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _PermintaanGambar();
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _PermintaanGambar();
}

class _PermintaanGambar extends Fake implements HttpClientRequest {
  @override
  HttpHeaders get headers => _HeaderGambar();
  @override
  Future<HttpClientResponse> close() async => _ResponsGambar();
}

class _HeaderGambar extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _ResponsGambar extends Fake implements HttpClientResponse {
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
  );
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _png.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(_png).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _GambarHttp();

  group('gelembung sendiri = lawan, Kyroom pengecualian', () {
    test('warna sama, ekor sudut tetap beda', () {
      final sendiri = dekorasiGelembung(dariAku: true);
      final lawan = dekorasiGelembung(dariAku: false);
      expect(
        (sendiri.gradient! as LinearGradient).colors,
        (lawan.gradient! as LinearGradient).colors,
      );
      expect(sendiri.borderRadius, sudutGelembung(true));
      expect(lawan.borderRadius, sudutGelembung(false));
      expect(sendiri.borderRadius, isNot(lawan.borderRadius));
    });

    test('Kyroom: sendiri aksen, lawan tetap kaca standar', () {
      final sendiri = dekorasiGelembung(dariAku: true, kyroom: true);
      final lawan = dekorasiGelembung(dariAku: false, kyroom: true);
      expect(
        (sendiri.gradient! as LinearGradient).colors,
        isNot((lawan.gradient! as LinearGradient).colors),
      );
      expect(
        (lawan.gradient! as LinearGradient).colors,
        (dekorasiGelembung(dariAku: false).gradient! as LinearGradient).colors,
      );
    });
  });

  group('warna nama', () {
    test('wakil = warna tengah palet', () {
      expect(wakilWarnaNama('ve001'), katalogWarnaNama['ve001']!.$2[1]);
      expect(wakilWarnaNama('vl001'), katalogWarnaNama['vl001']!.$2[2]);
    });

    test('fase monotonik terkuantisasi 30fps', () {
      expect(langkahFaseWarnaNama(Duration.zero), 0);
      expect(langkahFaseWarnaNama(const Duration(milliseconds: 16)), 0);
      expect(langkahFaseWarnaNama(const Duration(milliseconds: 34)), 1);
      // Dalam satu langkah fase diam; langkah berikutnya maju.
      expect(
        faseWarnaNama(const Duration(milliseconds: 40), 4000),
        faseWarnaNama(const Duration(milliseconds: 60), 4000),
      );
      expect(
        faseWarnaNama(const Duration(milliseconds: 100), 4000),
        greaterThan(faseWarnaNama(const Duration(milliseconds: 40), 4000)),
      );
      // Monotonik naik sampai membungkus periode.
      var sebelumnya = -1.0;
      for (var ms = 0; ms < 4000; ms += 100) {
        final f = faseWarnaNama(Duration(milliseconds: ms), 4000);
        expect(f, greaterThanOrEqualTo(sebelumnya));
        sebelumnya = f;
      }
    });
  });

  group('online global', () {
    test('parser toleran bentuk respons', () {
      expect(parseOnlinePresence({'online': 7}), 7);
      expect(parseOnlinePresence({'online_count': '9'}), 9);
      expect(parseOnlinePresence({'count': 3}), 3);
      expect(parseOnlinePresence({'total': 4}), 4);
      expect(parseOnlinePresence(5), 5);
      expect(parseOnlinePresence([1, 2]), 2);
      expect(
        parseOnlinePresence({
          'online': [1, 2, 3],
        }),
        3,
      );
      expect(parseOnlinePresence({'online': -1}), isNull);
      expect(parseOnlinePresence({'lain': 1}), isNull);
      expect(parseOnlinePresence(null), isNull);
      expect(parseOnlinePresence({'online': true}), isNull);
    });

    testWidgets('header tampil N online; gagal -> sembunyi', (tester) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(const GlobalChatScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('7 online'), findsOneWidget);
      expect(server.permintaan, contains('GET /presence/online'));
      await tester.pumpWidget(const SizedBox.shrink());

      final serverGagal = _Server()..onlineGagal = true;
      final appGagal = await _app(serverGagal);
      addTearDown(appGagal.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appGagal,
          child: _bungkus(const GlobalChatScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('online'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('stiker tap -> popup simpan koleksi, react hilang, polling tetap', () {
    testWidgets('global: popup + POST /stiker, tanpa react, poll tampil', (
      tester,
    ) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(const GlobalChatScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Polling tetap jalan (model HasilPoll tidak dihapus).
      expect(find.byType(PollCard), findsOneWidget);
      expect(find.text('Pilih?'), findsOneWidget);

      // Nama admin warna dasar putih (K.text), bukan biru K.admin.
      final namaAdmin = tester.widget<NamaWarna>(
        find.byWidgetPredicate((w) => w is NamaWarna && w.teks == 'AdminSatu'),
      );
      expect(namaAdmin.cadangan, K.text);
      expect(namaAdmin.cadangan, isNot(K.admin));

      // Tap stiker: popup kecil, bukan preview fullscreen.
      await tester.tap(_gambarUrl('https://x/stk.png'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Simpan ke koleksi stiker'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsNothing);
      await tester.tap(find.text('Simpan ke koleksi stiker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        server.permintaan.where((p) => p.startsWith('POST /stiker {')),
        hasLength(1),
      );
      expect(find.text('Stiker disimpan ke koleksi.'), findsOneWidget);

      // Tekan lama: menu aksi tanpa baris react.
      await tester.longPress(find.text('Pilih?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Icons.thumb_up_rounded), findsNothing);
      expect(find.byIcon(Icons.sentiment_very_satisfied_rounded), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('pengumuman: tap stiker popup simpan juga', (tester) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(const GlobalChatScreen(roomId: 'info')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(_gambarUrl('https://x/stk.png'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Simpan ke koleksi stiker'), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('DM: tap stiker popup simpan juga', (tester) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(
            const GlobalChatScreen(
              peer: ChatPerson(id: 'teman', name: 'Teman'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(_gambarUrl('https://x/dm.png'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Simpan ke koleksi stiker'), findsOneWidget);
      await tester.tap(find.text('Simpan ke koleksi stiker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        server.permintaan.where((p) => p.startsWith('POST /stiker {')),
        hasLength(1),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('clan: tap stiker popup + kutipan kosmetik nama', (
      tester,
    ) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(
            const ClanChatScreen(
              clanId: 'c1',
              clanName: 'ClanUji',
              tertanam: true,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Kutipan menampilkan kosmetik warna nama pengirim asal (ve001).
      final kutipan = tester.widget<NamaWarna>(
        find.byWidgetPredicate(
          (w) => w is NamaWarna && w.teks == 'PengirimAsal' && w.ukuran == 10.5,
        ),
      );
      expect(kutipan.id, 've001');

      // Tunggu animasi scroll-ke-bawah selesai supaya tap tidak meleset.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(_gambarUrl('https://x/clan.png'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Simpan ke koleksi stiker'), findsOneWidget);
      await tester.tap(find.text('Simpan ke koleksi stiker'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        server.permintaan.where((p) => p.startsWith('POST /stiker {')),
        hasLength(1),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('GIF bebas Premium, batas durasi 30dtk & unggahan <5MB', () {
    test('durasi GIF dari delay frame; >30dtk ditolak, =30dtk lolos', () {
      expect(durasiGif(gifDenganDelay([100, 100])), const Duration(seconds: 2));
      final pas30 = gifDenganDelay(List.filled(30, 100));
      expect(durasiGif(pas30), const Duration(seconds: 30));
      expect(
        galatLampiranChat(bytes: pas30, jenis: 'chat_global', nama: 'a.gif'),
        isNull,
      );
      final lebih = gifDenganDelay(List.filled(31, 100));
      expect(
        galatLampiranChat(bytes: lebih, jenis: 'stiker', nama: 'a.gif'),
        contains('melebihi batas 30 detik'),
      );
      expect(durasiGif(Uint8List.fromList(utf8.encode('bukan gif'))), isNull);
    });

    test('unggahan GIF >=5MB ditolak, di bawah 5MB lolos', () {
      final pas = Uint8List(maksUnggahGifByte)..setAll(0, gifDenganDelay([10]));
      expect(
        galatLampiranChat(bytes: pas, jenis: 'chat_clan', nama: 'a.gif'),
        contains('harus di bawah 5 MB'),
      );
      final diBawah = gifDenganDelay([10]);
      expect(diBawah.length, lessThan(maksUnggahGifByte));
      expect(
        galatLampiranChat(bytes: diBawah, jenis: 'chat_clan', nama: 'a.gif'),
        isNull,
      );
    });

    test('Giphy: durasi metadata >30dtk disaring, tanpa metadata lolos', () {
      Map<String, Object> item(String id, [Map<String, Object>? extra]) => {
        'id': id,
        ...?extra,
        'images': {
          'fixed_height': {'url': 'https://media.giphy.com/$id.gif'},
        },
      };
      final hasil = GifService.uraiRespons({
        'data': [
          item('panjang', {'duration': '45'}),
          item('pas', {'duration': 30}),
          item('tanpa-metadata'),
          item('ms', {'duration_ms': 31000}),
        ],
      });
      expect(hasil.map((g) => g.id), ['pas', 'tanpa-metadata']);
      expect(hasil.first.durasi, const Duration(seconds: 30));
      expect(hasil.first.melebihiBatasDurasi, isFalse);
    });

    testWidgets('non-Premium bisa buka picker GIF', (tester) async {
      final server = _Server();
      final app = await _app(server);
      addTearDown(app.dispose);
      // Tanpa user login/Premium sama sekali.
      expect(app.user?.isPremium ?? false, isFalse);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(
            SizedBox(
              height: 320,
              child: PanelStikerGif(jenisUpload: 'chat_global', onSend: (_) {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('GIF'), findsOneWidget);
      await tester.tap(find.text('GIF'));
      await tester.pump();
      expect(find.text('Cari GIF…'), findsOneWidget);
      expect(find.textContaining('Premium'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
