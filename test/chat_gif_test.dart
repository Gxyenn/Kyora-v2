import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/chat_gif.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_extras.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('uraiRespons Giphy', () {
    test('pratinjau kecil, URL kirim downsized, dedupe, buang tak sah', () {
      final hasil = GifService.uraiRespons({
        'data': [
          {
            'id': 'a',
            'title': 'Kucing lucu',
            'images': {
              'downsized_medium': {
                'url': 'https://media.giphy.com/a.gif',
                'width': '480',
                'height': '270',
              },
              'fixed_height_small': {'url': 'https://media.giphy.com/a-s.gif'},
              'fixed_height': {'url': 'https://media.giphy.com/a-f.gif'},
            },
          },
          {
            'id': 'duplikat',
            'images': {
              'fixed_height': {'url': 'https://media.giphy.com/a.gif'},
            },
          },
          {
            'id': 'rusak',
            'images': {
              'fixed_height': {'url': 'bukan-url'},
            },
          },
          {'id': 'kosong', 'images': {}},
        ],
      });
      expect(hasil, hasLength(1));
      expect(hasil.single.url, 'https://media.giphy.com/a.gif');
      expect(hasil.single.preview, 'https://media.giphy.com/a-s.gif');
      expect(hasil.single.title, 'Kucing lucu');
      expect(hasil.single.rasio, closeTo(480 / 270, .001));
    });

    test('respons bukan peta / tanpa data = kosong', () {
      expect(GifService.uraiRespons(null), isEmpty);
      expect(GifService.uraiRespons({'data': 'x'}), isEmpty);
    });
  });

  test('kategori GIF: trending dulu, sisanya kata pencarian', () {
    expect(kategoriGif.first, ('Trending', null));
    expect(kategoriGif.map((k) => k.$1), containsAll(['Anime', 'Reaksi']));
    expect(kategoriGif.skip(1).every((k) => (k.$2 ?? '').isNotEmpty), isTrue);
  });

  test('tautanGifSah hanya http(s) berakhiran .gif', () {
    expect(tautanGifSah('https://x.test/a.gif'), isTrue);
    expect(tautanGifSah('https://x.test/a.GIF?y=1'), isTrue);
    expect(tautanGifSah('https://x.test/a.png'), isFalse);
    expect(tautanGifSah('https://x.test/gif'), isFalse);
    expect(tautanGifSah('ftp://x.test/a.gif'), isFalse);
    expect(tautanGifSah('a.gif'), isFalse);
    expect(tautanGifSah(''), isFalse);
  });

  testWidgets('tab GIF: kategori + simpanan, ketuk → pratinjau → kirim', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'chat_gif_saved': ['https://x.test/simpan.gif'],
    });
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final app = AppState(prefs);
    addTearDown(app.dispose);
    String? terkirim;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          home: Scaffold(
            body: PanelStikerGif(
              jenisUpload: 'chat_global',
              onSend: (url) => terkirim = url,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Pindah ke tab GIF.
    await tester.tap(find.text('GIF'));
    await tester.pump();
    expect(find.text('Trending'), findsOneWidget);
    expect(find.text('Anime'), findsOneWidget);
    expect(find.textContaining('GIF tersimpan (1)'), findsOneWidget);
    // Ketuk GIF tersimpan membuka pratinjau, bukan langsung kirim.
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(terkirim, isNull);
    expect(find.text('Kirim GIF'), findsOneWidget);
    expect(find.text('Hapus simpanan'), findsOneWidget);
    await tester.tap(find.text('Kirim GIF'));
    await tester.pumpAndSettle();
    expect(terkirim, 'https://x.test/simpan.gif');
  });

  testWidgets('LencanaGif menampilkan label GIF', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LencanaGif())),
    );
    expect(find.text('GIF'), findsOneWidget);
  });
}
