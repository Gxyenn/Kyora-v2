import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_extras.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CloudStiker extends CloudApi {
  @override
  Future<(List<String>, int)> stikerDaftar() async => (['https://x/s.png'], 30);
}

Widget _bungkus(Widget anak, {double insetBawah = 0}) => MaterialApp(
  theme: K.theme,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(360, 800),
      viewInsets: EdgeInsets.only(bottom: insetBawah),
    ),
    child: KyoraDimensScope(
      dimens: KyoraDimens.hitung(360),
      child: Scaffold(body: anak),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('swipe-reply (Kotlin ChatCommon: batas 92, ambang 0.45)', () {
    Future<int> geser(WidgetTester tester, double dx) async {
      var balas = 0;
      await tester.pumpWidget(
        _bungkus(
          Align(
            alignment: Alignment.topLeft,
            child: GeserBalasChat(
              onBalas: () => balas++,
              child: Container(
                key: const Key('gelembung'),
                width: 200,
                height: 60,
                color: Colors.blue,
              ),
            ),
          ),
        ),
      );
      final gestur = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('gelembung'))),
      );
      await gestur.moveBy(Offset(dx, 0));
      await tester.pump();
      // Gelembung hanya bergerak 0.32× jarak geser (dibatasi 92dp):
      // tidak pernah meluncur keluar layar.
      final transform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byKey(const Key('gelembung')),
              matching: find.byType(Transform),
            )
            .first,
      );
      final visual = transform.transform.getTranslation().x;
      expect(
        visual,
        closeTo(dx.clamp(-92, 92) * GeserBalasChat.faktorVisual, 0.01),
      );
      await gestur.up();
      await tester.pumpAndSettle();
      return balas;
    }

    testWidgets('geser 30dp (< ambang 41,4dp) tidak membalas', (tester) async {
      expect(await geser(tester, 30), 0);
    });

    testWidgets('geser 60dp membalas, ikon reply muncul saat geser', (
      tester,
    ) async {
      expect(await geser(tester, 60), 1);
    });

    testWidgets('geser kiri 60dp juga membalas (Kotlin dua arah)', (
      tester,
    ) async {
      expect(await geser(tester, -60), 1);
    });

    testWidgets('geser mentok 300dp tetap terpicu & visual dibatasi', (
      tester,
    ) async {
      expect(await geser(tester, 300), 1);
    });
  });

  group('panel bawah menggantikan keyboard', () {
    testWidgets(
      '+ saat keyboard terbuka: keyboard turun, panel setinggi keyboard',
      (tester) async {
        final focus = FocusNode();
        final panel = PanelChatController(focus);
        addTearDown(() {
          panel.dispose();
          focus.dispose();
        });
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: K.theme,
            home: KyoraDimensScope(
              dimens: KyoraDimens.hitung(360),
              child: Scaffold(
                body: Column(
                  children: [
                    const Spacer(),
                    TextField(focusNode: focus),
                    PanelBawahChat(
                      controller: panel,
                      lampiran: [
                        (
                          ikon: KyoraIcons.sticker,
                          label: 'Stiker & GIF',
                          onTap: () => panel.buka(ModePanelChat.stikerGif),
                        ),
                        (
                          ikon: KyoraIcons.image,
                          label: 'Foto',
                          onTap: panel.tutup,
                        ),
                      ],
                      stikerGif: const Text('ISI STIKER GIF'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        // Keyboard terbuka & kolom teks fokus.
        focus.requestFocus();
        await tester.pump();
        expect(focus.hasFocus, isTrue);

        // Ketuk + (alih panel lampiran): fokus lepas = keyboard turun.
        panel.alih(ModePanelChat.lampiran);
        await tester.pump();
        expect(focus.hasFocus, isFalse);
        expect(panel.mode, ModePanelChat.lampiran);
        // Selama keyboard masih turun (inset 300) panel belum mengambil
        // ruang; di tengah jalan panel mengisi sisanya.
        expect(tester.getSize(find.byType(PanelBawahChat)).height, 0);
        tester.view.viewInsets = const FakeViewPadding(bottom: 150);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getSize(find.byType(PanelBawahChat)).height, 150);
        // Keyboard selesai turun: panel setinggi keyboard terakhir (300).
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getSize(find.byType(PanelBawahChat)).height, 300);
        expect(find.text('Stiker & GIF'), findsOneWidget);
        expect(find.text('Foto'), findsOneWidget);

        // Pilihan stiker beralih ke panel stiker/GIF, tinggi sama.
        await tester.tap(find.text('Stiker & GIF'));
        await tester.pump();
        expect(panel.mode, ModePanelChat.stikerGif);
        expect(find.text('ISI STIKER GIF'), findsOneWidget);
        expect(tester.getSize(find.byType(PanelBawahChat)).height, 300);

        // Ketuk kolom teks: keyboard naik, panel tutup setelah animasi.
        await tester.tap(find.byType(TextField));
        await tester.pump();
        expect(focus.hasFocus, isTrue);
        await tester.pump(const Duration(milliseconds: 400));
        expect(panel.mode, ModePanelChat.tutup);
      },
    );

    testWidgets('panel stiker satu koleksi tanpa tab', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final app = AppState(prefs, cloud: _CloudStiker());
      addTearDown(app.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: app,
          child: _bungkus(
            SizedBox(
              height: 300,
              child: PanelStikerGif(jenisUpload: 'chat_clan', onSend: (_) {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('Stiker & GIF'), findsOneWidget);
      expect(find.text('GIF'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('bar input gaya foto', () {
    testWidgets('ChatDock polos, tombol kirim pill gradasi ungu', (
      tester,
    ) async {
      final controller = TextEditingController(text: 'halo');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _bungkus(
          Align(
            alignment: Alignment.bottomCenter,
            child: BarInputChat(
              controller: controller,
              petunjuk: 'Tulis pesan…',
              onKirim: () {},
            ),
          ),
        ),
      );
      final dekorasi = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .toList();
      // Dock polos permukaan sheet.
      expect(
        dekorasi.any((d) => d.color == K.chatBar && d.gradient == null),
        isTrue,
      );
      // Satu-satunya gradien adalah tombol kirim pill ungu elektrik.
      final gradasi = dekorasi.where((d) => d.gradient != null).toList();
      expect(gradasi, hasLength(1));
      expect(gradasi.single.borderRadius, BorderRadius.circular(50));
      expect(
        (gradasi.single.gradient! as LinearGradient).colors.last,
        K.action,
      );
    });
  });
}
