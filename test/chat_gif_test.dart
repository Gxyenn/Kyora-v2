import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_extras.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('GIF tersimpan menyatu di koleksi, ketuk = kirim', (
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
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('GIF'), findsNothing);
    await tester.tap(find.byType(Image).first);
    await tester.pump();
    expect(terkirim, 'https://x.test/simpan.gif');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('LencanaGif menampilkan label GIF', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LencanaGif())),
    );
    expect(find.text('GIF'), findsOneWidget);
  });
}
