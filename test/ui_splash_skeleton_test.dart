import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/ui/screens/splash_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/beranda_pilihan.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:kyora/ui/widgets/podium_papan.dart';

/// Splash lembut + skeleton seukuran komponen asli (area UI splash/skeleton).
/// Ukuran diukur dengan font PlusJakartaSans asli, sama seperti aplikasi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('PlusJakartaSans');
    for (final weight in [
      'regular',
      'medium',
      'semibold',
      'bold',
      'extrabold',
    ]) {
      loader.addFont(rootBundle.load('assets/fonts/plus_jakarta_$weight.ttf'));
    }
    await loader.load();
  });

  Future<void> mountSplash(
    WidgetTester tester, {
    required bool disableAnimations,
    required Future<bool> Function() healthCheck,
    Future<bool> Function()? onlineCheck,
    required void Function() onFinished,
    required void Function() onSelesai,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: K.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: disableAnimations),
          child: child!,
        ),
        home: SplashScreen(
          healthCheck: healthCheck,
          onlineCheck: onlineCheck,
          onFinished: onFinished,
          onSelesai: onSelesai,
        ),
      ),
    );
  }

  double opacityLogo(WidgetTester tester) {
    final opacities = tester
        .widgetList<Opacity>(
          find.ancestor(
            of: find.byType(KyoraMark),
            matching: find.byType(Opacity),
          ),
        )
        .map((o) => o.opacity)
        .toList();
    // Opacity terdekat = pudar masuk logo; yang terluar = pudar keluar.
    return opacities.first;
  }

  group('splash', () {
    testWidgets('masuk lembut: logo memudar, nama menyusul, keluar memudar', (
      tester,
    ) async {
      var finished = false;
      var selesai = false;
      final health = Completer<bool>();
      await mountSplash(
        tester,
        disableAnimations: false,
        healthCheck: () => health.future,
        onFinished: () => finished = true,
        onSelesai: () => selesai = true,
      );
      expect(find.byType(KyoraMark), findsOneWidget);
      expect(find.text('Menghubungkan server'), findsNothing);
      // Awal masuk logo belum terlihat, lalu memudar masuk bertahap.
      expect(opacityLogo(tester), lessThan(0.05));
      await tester.pump(const Duration(milliseconds: 3400));
      expect(opacityLogo(tester), inExclusiveRange(0, 1));
      // Animasi tuntas, server belum: tetap di splash dan tampilkan status.
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pump();
      expect(opacityLogo(tester), 1);
      expect(find.text('Menghubungkan server'), findsOneWidget);
      expect(finished, isFalse);
      // Health menjawab: keluar memudar lalu selesai, tanpa error.
      // Batas loop harus longgar: sisa hold splash (maks 1.150 ms)
      // dihitung dari DateTime.now() asli, sedangkan Future.delayed-nya
      // berjalan di jam palsu test. Di mesin cepat waktu nyata yang
      // berlalu sebelum health menjawab kecil, jadi sisa hold hampir
      // penuh dan total kebutuhan jam palsu (sisa + 150 ms + pudar
      // keluar 420 ms + 2 frame) melewati 10 x 200 ms; di mesin lambat
      // sisa hold menyusut dan 10 pump cukup. 30 x 200 ms memberi ruang
      // di kedua keadaan tanpa mengubah yang diasertakan.
      health.complete(true);
      for (var i = 0; i < 30 && !selesai; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(finished, isTrue);
      expect(selesai, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('server cepat tetap menunggu animasi tuntas', (tester) async {
      var selesai = false;
      var finished = false;
      await mountSplash(
        tester,
        disableAnimations: false,
        healthCheck: () async => true,
        onFinished: () => finished = true,
        onSelesai: () => selesai = true,
      );
      await tester.pump(const Duration(milliseconds: 4000));
      expect(finished, isFalse);
      for (var i = 0; i < 20 && !selesai; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(selesai, isTrue);
    });

    testWidgets('reduced-motion: tampil utuh seketika, gerbang tetap jalan', (
      tester,
    ) async {
      var finished = false;
      var selesai = false;
      await mountSplash(
        tester,
        disableAnimations: true,
        healthCheck: () async => true,
        onFinished: () => finished = true,
        onSelesai: () => selesai = true,
      );
      expect(opacityLogo(tester), 1);
      await tester.pump(const Duration(milliseconds: 3500));
      expect(finished, isTrue);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(selesai, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gerbang menunggu koneksi lalu lanjut saat online', (
      tester,
    ) async {
      var selesai = false;
      var panggilanOnline = 0;
      await mountSplash(
        tester,
        disableAnimations: true,
        onlineCheck: () async => ++panggilanOnline >= 3,
        healthCheck: () async => true,
        onFinished: () {},
        onSelesai: () => selesai = true,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1300));
      expect(find.text('Menunggu koneksi'), findsOneWidget);
      expect(selesai, isFalse);
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(selesai, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('skeleton seukuran asli', () {
    Future<Size> ukur(
      WidgetTester tester,
      Widget child, {
      double lebar = 358,
    }) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: inner!,
          ),
          home: Scaffold(
            body: KyoraDimensScope(
              dimens: KyoraDimens.hitung(390),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: lebar,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyedSubtree(key: const ValueKey('ukur'), child: child),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getSize(find.byKey(const ValueKey('ukur')));
    }

    final anime = Anime.fromJson({
      'slug': 'x',
      'title': 'Judul Anime yang Cukup Panjang untuk Dua Baris Penuh',
      'episode': '12',
      'score': '8.7',
      'type': 'TV',
      'status': 'Ongoing',
      'tanggal': '27 Des',
      'totalEpisodes': '24',
      'genres': ['Action', 'Drama'],
      'studio': 'Studio Uji',
      'synopsis':
          'Sinopsis panjang yang mengisi beberapa baris teks pada kartu '
          'daftar supaya tinggi kontennya realistis untuk pengukuran.',
    });

    testWidgets('kartu anime = AnimeTile (130 → 259)', (tester) async {
      final asli = await ukur(
        tester,
        AnimeTile(anime, onTap: () {}),
        lebar: 130,
      );
      final kerangka = await ukur(
        tester,
        const KyoraAnimeCardSkeleton(),
        lebar: 130,
      );
      expect(asli, const Size(130, 259));
      expect(kerangka, asli);
    });

    testWidgets('baris daftar = AnimeListRow (176)', (tester) async {
      final asli = await ukur(tester, AnimeListRow(anime: anime, onTap: () {}));
      final kerangka = await ukur(tester, const KyoraListRowSkeleton(tepi: 0));
      expect(asli.height, 176);
      expect(kerangka, asli);
      final daftar = await ukur(
        tester,
        const KyoraListSkeleton(count: 3, tepi: 0),
      );
      expect(daftar.height, 176 * 3 + 10 * 2);
    });

    testWidgets('grid 3 kolom & rel seksi beranda', (tester) async {
      // Kolom (358-2*13)/3 = 110,67; poster 166 + teks 64 = 230.
      final grid = await ukur(tester, const KyoraGridSkeleton(count: 3));
      expect(grid.height, closeTo(230, 0.1));
      final gridDuaBaris = await ukur(
        tester,
        const KyoraGridSkeleton(count: 6),
      );
      expect(gridDuaBaris.height, closeTo(230 * 2 + 16, 0.1));
      final rel = await ukur(tester, const KyoraRailSkeleton(), lebar: 390);
      expect(rel.height, 259);
      final seksi = await ukur(
        tester,
        const KyoraRailSectionSkeleton(),
        lebar: 390,
      );
      expect(seksi.height, 90 + 259);
    });

    testWidgets('hero + judul seksi + pil genre beranda', (tester) async {
      expect((await ukur(tester, const KyoraHeroSkeleton())).height, 229);
      expect(
        (await ukur(tester, const KyoraHeroSkeleton(titik: 1))).height,
        212,
      );
      expect(
        (await ukur(
          tester,
          const KyoraSectionTitleSkeleton(),
          lebar: 390,
        )).height,
        90,
      );
      expect(
        (await ukur(
          tester,
          const KyoraSectionTitleSkeleton(aksi: false),
          lebar: 390,
        )).height,
        66,
      );
      final pil = await ukur(tester, const KyoraGenrePillsSkeleton());
      // Baris pil 36 + jarak 9: tinggi total selalu n*36 + (n-1)*9.
      expect((pil.height + 9) % 45, 0);
      expect(pil.height, greaterThanOrEqualTo(81));
    });

    testWidgets('podium = BannerTiga, kartu peringkat 66/79', (tester) async {
      final asli = await ukur(
        tester,
        BannerTiga(
          label: 'LEVEL',
          aksen: K.accent,
          baris: [
            for (var i = 1; i <= 3; i++)
              BarisPapan(
                rank: i,
                nama: 'Pengguna $i',
                avatar: '',
                nilai: 'Lv.${10 - i}',
                keterangan: '1.000 XP',
              ),
          ],
        ),
      );
      final kerangka = await ukur(tester, const KyoraPodiumSkeleton());
      expect(kerangka.height, closeTo(asli.height, 1));
      expect(kerangka.width, asli.width);
      expect((await ukur(tester, const KyoraRankCardSkeleton())).height, 66);
      expect(
        (await ukur(tester, const KyoraRankCardSkeleton(info: true))).height,
        79,
      );
      expect(
        (await ukur(tester, const KyoraLeaderboardSkeleton(count: 2))).height,
        kerangka.height + 8 + 66 + 8 + 66,
      );
    });

    testWidgets('kepala profil 411, dengan level 482', (tester) async {
      expect(
        (await ukur(tester, const KyoraProfileHeaderSkeleton())).height,
        411,
      );
      expect(
        (await ukur(
          tester,
          const KyoraProfileHeaderSkeleton(level: true),
        )).height,
        482,
      );
    });

    testWidgets('baris pengguna pencarian = ListTile asli (72)', (
      tester,
    ) async {
      final asli = await ukur(
        tester,
        Material(
          color: K.surface,
          borderRadius: BorderRadius.circular(16),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: const ClipOval(
              child: Poster('', width: 42, height: 42, label: 'Nama'),
            ),
            title: const Text(
              'Nama Pengguna',
              maxLines: 1,
              style: TextStyle(
                color: K.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: const Text(
              'ID 123456',
              style: TextStyle(color: K.muted, fontSize: 11.5),
            ),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () {},
          ),
        ),
      );
      final kerangka = await ukur(tester, const KyoraUserRowSkeleton());
      expect(asli.height, 72);
      expect(kerangka, asli);
      expect(
        (await ukur(tester, const KyoraUserListSkeleton(count: 3))).height,
        72 * 3 + 8 * 2,
      );
    });

    testWidgets('detail: poster 42% aspek 0,66 + tombol + sinopsis', (
      tester,
    ) async {
      final ukuran = await ukur(
        tester,
        const KyoraDetailSkeleton(gulir: false),
        lebar: 390,
      );
      // Hero 60 + poster 227,8 + 16 + judul 56 + 3 + 16 + 8 + 19 + 12 +
      // pil 30 + 18 = 465,8; tombol 70; sinopsis 209. Total 744,8.
      expect(ukuran.height, closeTo(744.8, 1));
      final poster = tester.getSize(find.byType(KyoraSkeleton).first);
      expect(poster.width, closeTo((390 - 32) * .42, 0.1));
      expect(poster.height, closeTo(poster.width / .66, 0.1));
    });

    testWidgets('genre Beranda: loading skeleton, kosong ada coba lagi', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Widget bungkus(Widget anak) => MaterialApp(
        theme: K.theme,
        builder: (context, inner) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: inner!,
        ),
        home: Scaffold(body: anak),
      );
      await tester.pumpWidget(
        bungkus(
          GenrePilihan(
            genres: const [],
            memuat: true,
            pad: 20,
            onGenre: (_) {},
            onSemua: null,
          ),
        ),
      );
      // Loading: skeleton ubin, bukan kosong/"belum ada data".
      expect(find.byType(Skeleton), findsWidgets);
      expect(find.text('Genre belum bisa dimuat'), findsNothing);
      var coba = 0;
      await tester.pumpWidget(
        bungkus(
          GenrePilihan(
            genres: const [],
            pad: 20,
            onGenre: (_) {},
            onSemua: null,
            onCobaLagi: () => coba++,
          ),
        ),
      );
      expect(find.text('Genre belum bisa dimuat'), findsOneWidget);
      await tester.tap(find.text('Coba lagi'));
      expect(coba, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('satu label aksesibilitas per varian, diam saat '
        'reduced-motion', (tester) async {
      await ukur(tester, const KyoraLeaderboardSkeleton(count: 2));
      // Podium + 2 kartu = 3 label; balok-balok di dalamnya tidak diumumkan.
      expect(find.bySemanticsLabel('Sedang memuat'), findsNWidgets(3));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });
  });
}
