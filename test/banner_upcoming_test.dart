import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/ui/widgets/banner_upcoming.dart';
import 'package:kyora/ui/widgets/common.dart';

Anime _upcoming(String slug, String judul, {String banner = ''}) => Anime(
  slug: slug,
  title: judul,
  type: 'TV',
  genres: const ['Action', 'Fantasy'],
  banner: banner,
  releaseDisplay: '12 Apr 2027',
  countdownText: '3 bulan lagi',
);

Future<void> _pasang(WidgetTester tester, Widget child) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(20), child: child),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('banner upcoming: label tahun, tanggal, countdown, ketuk buka '
      'anime yang sama', (tester) async {
    Anime? dibuka;
    await _pasang(
      tester,
      BannerUpcomingCarousel(
        items: [
          _upcoming('upcoming-1', 'Anime Akan Rilis', banner: 'banner-1'),
        ],
        tahun: 2027,
        onOpen: (anime) => dibuka = anime,
      ),
    );

    expect(find.text('Akan Rilis 2027'), findsOneWidget);
    expect(find.text('Anime Akan Rilis'), findsOneWidget);
    expect(find.text('12 Apr 2027'), findsOneWidget);
    expect(find.text('3 bulan lagi'), findsOneWidget);
    // Gambar lebar memakai banner, bukan poster.
    expect(tester.widget<Poster>(find.byType(Poster)).url, 'banner-1');

    await tester.tap(find.text('Anime Akan Rilis'));
    expect(dibuka?.slug, 'upcoming-1');
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('banner upcoming auto-geser ke kartu berikutnya', (
    tester,
  ) async {
    await _pasang(
      tester,
      BannerUpcomingCarousel(
        items: [
          _upcoming('upcoming-1', 'Pertama'),
          _upcoming('upcoming-2', 'Kedua'),
        ],
        tahun: 2027,
        intervalGeser: const Duration(milliseconds: 1000),
        onOpen: (_) {},
      ),
    );
    final controller = tester
        .widget<PageView>(find.byType(PageView))
        .controller!;
    expect(controller.page, 0);

    // Timer bisa dijadwal ulang saat dependensi rute berubah di awal;
    // beri waktu longgar sampai animasi geser tuntas.
    for (var i = 0; i < 20 && controller.page != 1; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(controller.page, 1);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('skeleton banner upcoming seukuran carousel aslinya', (
    tester,
  ) async {
    await _pasang(
      tester,
      const Align(
        alignment: Alignment.topCenter,
        child: SkeletonBannerUpcoming(),
      ),
    );
    expect(find.byType(Skeleton), findsWidgets);
    expect(
      tester.getSize(find.byType(SkeletonBannerUpcoming)).height,
      tinggiBannerUpcoming + 10 + 7,
    );
    expect(tester.takeException(), isNull);
  });
}
