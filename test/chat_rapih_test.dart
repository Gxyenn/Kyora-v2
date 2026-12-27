import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/global_chat_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/chat_ui.dart';
import 'package:kyora/ui/widgets/kyora_nav_bar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CloudChat extends CloudApi {
  @override
  Future<List<GlobalRoom>> globalRooms() async => [
    GlobalRoom.fromJson({'id': 'umum', 'name': 'Umum', 'kind': 'room'}),
    GlobalRoom.fromJson({
      'id': 'info',
      'name': 'Pengumuman',
      'kind': 'announcement',
    }),
  ];

  @override
  Future<List<GlobalMessage>> globalMessages(String roomId) async => [
    GlobalMessage.fromJson({
      'id': 'm1',
      'user_id': 'orang',
      'body': 'Halo semua',
      'created_at': 1767000000000,
      'author': {'name': 'Nakama'},
    }),
  ];

  @override
  Future<void> markGlobalRead(String roomId) async {}

  @override
  Future<Map<String, HasilPoll>> pollHasil(List<String> ids) async => {};
}

Widget _bungkus(
  Widget anak, {
  Size ukuran = const Size(360, 640),
  double skalaFont = 1,
  double insetBawah = 0,
}) => MaterialApp(
  theme: K.theme,
  home: MediaQuery(
    data: MediaQueryData(
      size: ukuran,
      textScaler: TextScaler.linear(skalaFont),
      disableAnimations: true,
      viewInsets: EdgeInsets.only(bottom: insetBawah),
    ),
    child: KyoraDimensScope(
      dimens: KyoraDimens.hitung(ukuran.width),
      child: KyoraBackdrop(child: anak),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('chat tanpa tema obrolan', () {
    test('token gelembung/bar tenang dari K, bukan katalog tema', () {
      expect(K.chatBubbleLain, K.kartuTipis);
      expect(K.chatBubbleSendiri, K.action.withValues(alpha: 0.42));
      expect(K.chatBar, K.sheetSurface);
      expect(dekorasiGelembung(dariAku: true).gradient, isNotNull);
      expect(dekorasiGelembung(dariAku: false).gradient, isNotNull);
      // Gelembung orang lain: garis hairline sangat lembut, bukan border keras.
      final border = dekorasiGelembung(dariAku: false).border;
      expect(border, isNotNull);
      expect(border!.top.color, K.hairlineSoft);
    });

    testWidgets(
      'global chat: latar = Home, tanpa pemilih tema, tema tersimpan diabaikan',
      (tester) async {
        // Sisa data tema lama di prefs: tidak dibaca, tidak dihapus,
        // tidak diterapkan.
        SharedPreferences.setMockInitialValues({
          'tema_tamu': 'neon',
          'kyora_chat_tema': 'sakura',
        });
        final prefs = await SharedPreferences.getInstance();
        final app = AppState(prefs, cloud: _CloudChat());
        addTearDown(app.dispose);

        await tester.pumpWidget(
          ChangeNotifierProvider<AppState>.value(
            value: app,
            child: _bungkus(const GlobalChatScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Scaffold transparan di atas KyoraBackdrop yang sama dengan Home.
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
        expect(scaffold.backgroundColor, Colors.transparent);
        final latar = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(KyoraBackdrop),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        expect((latar.decoration as BoxDecoration).gradient, K.latarGradient);

        // Tidak ada UI tema obrolan; pesan + composer tampil normal.
        expect(find.byTooltip('Tema obrolan'), findsNothing);
        expect(find.text('Halo semua'), findsOneWidget);
        expect(find.byType(BarInputChat), findsOneWidget);
        expect(find.byTooltip('Tambah'), findsOneWidget);
        await tester.tap(find.byTooltip('Tambah'));
        await tester.pumpAndSettle();
        expect(find.text('Stiker & GIF'), findsOneWidget);
        expect(find.text('Foto'), findsOneWidget);
        // Tamu tanpa Premium tidak ditawari gift.
        expect(find.text('Gift Premium'), findsNothing);

        // Gelembung chat: kaca bergradasi.
        final gelembung = tester
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .where(
              (d) =>
                  d.gradient != null &&
                  (d.borderRadius == sudutGelembung(false) ||
                      d.borderRadius == sudutGelembung(true)),
            );
        expect(gelembung, isNotEmpty);

        // Data tema lama utuh (diabaikan, bukan dirusak).
        expect(prefs.getString('tema_tamu'), 'neon');
        expect(prefs.getString('kyora_chat_tema'), 'sakura');
        expect(tester.takeException(), isNull);

        // Lepas layar supaya timer polling berhenti.
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  });

  group('bar input chat', () {
    testWidgets('320dp + font besar: tidak overflow, kirim pill 54x48', (
      tester,
    ) async {
      final controller = TextEditingController(
        text:
            'Pesan yang cukup panjang untuk membungkus beberapa baris '
            'di layar sempit dengan font besar',
      );
      addTearDown(controller.dispose);
      var terkirim = 0;
      await tester.pumpWidget(
        _bungkus(
          Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              children: [
                const Expanded(child: SizedBox.shrink()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: BarInputChat(
                    controller: controller,
                    petunjuk: 'Tulis pesan…',
                    onKirim: () => terkirim++,
                    atas: [
                      ChatBalasBar(
                        judul: 'Membalas Nakama dengan nama sangat panjang',
                        cuplikan:
                            'Cuplikan pesan yang juga sangat panjang '
                            'supaya harus terpotong rapi',
                        onBatal: () {},
                      ),
                    ],
                    kiri: [
                      TombolChat(KyoraIcons.sticker, 'Stiker & GIF', () {}),
                      TombolChat(KyoraIcons.image, 'Foto', () {}),
                      TombolChat(KyoraIcons.gift, 'Gift Premium', () {}),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ukuran: const Size(320, 640),
          skalaFont: 1.15,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      // Kolom tulis masih lega, tombol kirim pill 54x48.
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(80));
      expect(tester.getSize(find.byType(TombolKirimChat)), const Size(54, 48));
      // Tombol aksi kompak 36dp, ikon menu 20dp seragam.
      final tombol = tester.getSize(find.byType(TombolChat).first);
      expect(tombol.width, 40); // 36 + padding kanan 4
      for (final ikon in tester.widgetList<Icon>(
        find.descendant(
          of: find.byType(BarInputChat),
          matching: find.byType(Icon),
        ),
      )) {
        expect(
          ikon.size,
          anyOf(
            K.ikonAksi - 1,
            K.ikonMenu,
            K.ikonMenu - 1,
            K.ikonKecil,
            16,
            15,
          ),
        );
      }

      await tester.tap(find.byType(TombolKirimChat));
      expect(terkirim, 1);
    });

    testWidgets('keyboard naik: bar input ikut naik di atas inset', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _bungkus(
          Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              children: [
                const Expanded(child: SizedBox.shrink()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  child: BarInputChat(
                    controller: controller,
                    petunjuk: 'Tulis pesan…',
                    onKirim: () {},
                  ),
                ),
              ],
            ),
          ),
          insetBawah: 300,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Dasar bar berada di atas keyboard (640 - 300), tidak tertutup.
      expect(
        tester.getRect(find.byType(BarInputChat)).bottom,
        lessThanOrEqualTo(340),
      );
    });
  });

  group('ikon seragam', () {
    test('token ikon + tema bawaan satu ukuran/warna/sentuh', () {
      expect(K.ikonKecil, 19);
      expect(K.ikonMenu, 22);
      expect(K.ikonAksi, 24);
      expect(K.sentuhMin, 48);
      expect(K.theme.iconTheme.size, K.ikonAksi);
      expect(K.theme.iconTheme.color, K.text);
      final gaya = K.theme.iconButtonTheme.style!;
      expect(
        gaya.minimumSize!.resolve({}),
        const Size(K.sentuhMin, K.sentuhMin),
      );
      expect(gaya.iconSize!.resolve({}), K.ikonAksi);
    });

    testWidgets('navbar 320dp: ikon Kyora satu ukuran, label hanya tab aktif', (
      tester,
    ) async {
      var terpilih = 0;
      await tester.pumpWidget(
        _bungkus(
          Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: StatefulBuilder(
              builder: (context, setState) => KyoraNavBar(
                selectedIndex: terpilih,
                onSelect: (i) => setState(() => terpilih = i),
                dimens: KyoraDimens.hitung(320),
              ),
            ),
          ),
          ukuran: const Size(320, 640),
          skalaFont: 1.15,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final ikon = tester
          .widgetList<Icon>(
            find.descendant(
              of: find.byType(KyoraNavBar),
              matching: find.byType(Icon),
            ),
          )
          .toList();
      expect(ikon, hasLength(5));
      expect(ikon.map((i) => i.icon), [
        KyoraIcons.home,
        KyoraIcons.apps,
        KyoraIcons.calendarMonth,
        KyoraIcons.bookmark,
        KyoraIcons.person,
      ]);
      // Semua ikon navbar ukuran dimens yang sama (kompak 23dp).
      expect(
        ikon.every((i) => i.size == KyoraDimens.hitung(320).navBarIkon),
        isTrue,
      );
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Profil'), findsNothing);

      await tester.tap(find.byIcon(KyoraIcons.person));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(terpilih, 4);
      expect(find.text('Profil'), findsOneWidget);
      expect(find.text('Beranda'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
