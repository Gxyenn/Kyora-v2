import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/core/config.dart';
import 'package:kyora/data/catalog_api.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/screens/schedule_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Katalog palsu: hasil jadwal diprogram per tes.
class _FakeCatalog extends CatalogApi {
  _FakeCatalog(super.preferences);

  Future<List<ScheduleDay>> Function()? handler;
  int calls = 0;

  @override
  Future<List<ScheduleDay>> schedule({String? mode, String? day}) {
    calls++;
    return handler!();
  }
}

const _namaHari = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];

String get _hariIni => _namaHari[DateTime.now().weekday - 1];

Anime _anime(String slug, String judul) => Anime(
  slug: slug,
  title: judul,
  episode: '12',
  status: 'Ongoing',
  tanggal: '19:00 WIB',
  score: '8.5',
  studio: 'Studio Uji',
  genres: const ['Action'],
  synopsis: 'Sinopsis uji.',
);

List<ScheduleDay> _seminggu({int perHari = 3, Set<String> kosong = const {}}) =>
    [
      for (final hari in _namaHari)
        ScheduleDay(
          day: hari,
          slug: hari.toLowerCase(),
          count: kosong.contains(hari) ? 0 : perHari,
          items: kosong.contains(hari)
              ? const []
              : [
                  for (var j = 0; j < perHari; j++)
                    _anime('$hari-$j', '$hari Judul $j'),
                ],
        ),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppState app;
  late _FakeCatalog catalog;

  Future<void> siapkan([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues(prefs);
    final sp = await SharedPreferences.getInstance();
    catalog = _FakeCatalog(sp);
    app = AppState(sp, catalog: catalog);
  }

  tearDown(() => app.dispose());

  Future<void> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          restorationScopeId: 'kyora',
          builder: (context, inner) =>
              KyoraDimensScope(dimens: KyoraDimens.hitung(390), child: inner!),
          home: const Scaffold(body: ScheduleScreen()),
        ),
      ),
    );
  }

  ScrollPosition posisiVertikal(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ),
      )
      .position;

  testWidgets('membuka hari ini: judul, label Hari ini, badge, kartu', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = () async => _seminggu();
    await mount(tester);
    await tester.pumpAndSettle();

    expect(find.text('Jadwal Rilis'), findsOneWidget);
    expect(find.text('$_hariIni · Hari ini'), findsOneWidget);
    expect(find.text('3 judul'), findsOneWidget);
    expect(find.text('$_hariIni Judul 0'), findsOneWidget);
    // Jam tayang tampil sebagai chip tanggal di kartu.
    expect(find.text('19:00 WIB'), findsWidgets);
  });

  testWidgets('ketuk kapsul pindah hari, label Hari ini hilang', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = () async => _seminggu();
    await mount(tester);
    await tester.pumpAndSettle();

    final lain = _namaHari.firstWhere((h) => h != _hariIni);
    final kapsul = find.text(lain.substring(0, 3));
    await tester.ensureVisible(kapsul);
    await tester.pumpAndSettle();
    await tester.tap(kapsul);
    await tester.pumpAndSettle();

    expect(find.text(lain), findsOneWidget);
    expect(find.text('$lain Judul 0'), findsOneWidget);
    expect(find.text('$_hariIni · Hari ini'), findsNothing);
  });

  testWidgets('strip tidak tergulir melewati ujung untuk hari terakhir', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = () async => _seminggu();
    await mount(tester);
    await tester.pumpAndSettle();

    final kapsul = find.text('Min');
    await tester.ensureVisible(kapsul);
    await tester.pumpAndSettle();
    await tester.tap(kapsul);
    await tester.pumpAndSettle();

    final strip = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(strip.pixels, lessThanOrEqualTo(strip.maxScrollExtent));
    expect(tester.getTopRight(kapsul).dx, lessThanOrEqualTo(390));
    expect(find.text('Minggu Judul 0'), findsOneWidget);
  });

  testWidgets('header melipat dulu sebelum daftar bergerak (pre-scroll)', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = () async => _seminggu(perHari: 20);
    await mount(tester);
    await tester.pumpAndSettle();

    final judulY = tester.getTopLeft(find.text('Jadwal Rilis')).dy;
    final kartu = find.text('$_hariIni Judul 0');

    // Seret ke atas sedikit: seluruh delta dimakan header.
    await tester.drag(kartu, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(posisiVertikal(tester).pixels, 0);
    expect(tester.getTopLeft(find.text('Jadwal Rilis')).dy, lessThan(judulY));

    // Seret jauh: header habis, daftar ikut bergerak.
    await tester.drag(kartu, const Offset(0, -400));
    await tester.pumpAndSettle();
    final pixels = posisiVertikal(tester).pixels;
    expect(pixels, greaterThan(0));
    expect(tester.getTopLeft(find.text('Jadwal Rilis')).dy, lessThan(0));

    // Seret ke bawah sedikit: header muncul dulu, daftar diam.
    final judulYTerlipat = tester.getTopLeft(find.text('Jadwal Rilis')).dy;
    // Kartu pertama sudah di luar layar setelah header melipat penuh;
    // seret dari tengah daftar yang terlihat.
    await tester.dragFrom(const Offset(195, 420), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(posisiVertikal(tester).pixels, pixels);
    expect(
      tester.getTopLeft(find.text('Jadwal Rilis')).dy,
      greaterThan(judulYTerlipat),
    );
  });

  testWidgets('lemparan (fling) ikut melipat header lalu daftar', (
    tester,
  ) async {
    await siapkan();
    catalog.handler = () async => _seminggu(perHari: 20);
    await mount(tester);
    await tester.pumpAndSettle();

    await tester.fling(
      find.text('$_hariIni Judul 0'),
      const Offset(0, -300),
      1200,
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('Jadwal Rilis')).dy, lessThan(0));
    expect(posisiVertikal(tester).pixels, greaterThan(0));
  });

  testWidgets('error: panel generik Kotlin, coba lagi memuat ulang', (
    tester,
  ) async {
    await siapkan();
    var gagal = true;
    catalog.handler = () async {
      if (gagal) throw const AppFailure('HTTP 500 — gagal memuat data');
      return _seminggu();
    };
    await mount(tester);
    await tester.pumpAndSettle();

    // Pesan teknis tidak ditampilkan mentah (ErrorState Kotlin).
    expect(find.text('Belum bisa memuat'), findsOneWidget);
    expect(find.text('Periksa internetmu, lalu coba lagi.'), findsOneWidget);
    expect(find.textContaining('HTTP 500'), findsNothing);

    gagal = false;
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(catalog.calls, 2);
    expect(find.text('$_hariIni · Hari ini'), findsOneWidget);
  });

  testWidgets('jadwal kosong dan hari kosong', (tester) async {
    await siapkan();
    catalog.handler = () async => const [];
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada jadwal'), findsOneWidget);
    expect(find.text('Belum ada anime yang terjadwal.'), findsOneWidget);
  });

  testWidgets('hari ini tanpa judul: pesan per hari', (tester) async {
    await siapkan();
    catalog.handler = () async => _seminggu(kosong: {_hariIni});
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada anime tayang hari $_hariIni'), findsOneWidget);
    expect(find.text('0 judul'), findsOneWidget);
  });

  testWidgets('mode komik: judul Rilis Terbaru + subjudul kosong komik', (
    tester,
  ) async {
    await siapkan({'content_mode': 'manga'});
    catalog.handler = () async => const [];
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.text('Rilis Terbaru'), findsOneWidget);
    expect(
      find.text('Belum ada rilis chapter dalam 7 hari terakhir.'),
      findsOneWidget,
    );
  });

  testWidgets('memuat: skeleton strip + daftar', (tester) async {
    await siapkan();
    final tahan = Completer<List<ScheduleDay>>();
    catalog.handler = () => tahan.future;
    await mount(tester);
    await tester.pump();

    expect(find.text('Jadwal Rilis'), findsOneWidget);
    expect(find.byType(Skeleton), findsWidgets);
    expect(find.byType(AnimeListSkeleton), findsOneWidget);

    tahan.complete(_seminggu());
    await tester.pumpAndSettle();
    expect(find.text('$_hariIni · Hari ini'), findsOneWidget);
  });
}
