import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/clan.dart';
import 'package:kyora/data/cloud_api.dart';
import 'package:kyora/data/download_service.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/data/notifikasi_lokal.dart';
import 'package:kyora/state/app_state.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/downloads_screen.dart';
import 'package:kyora/ui/screens/maintenance_screen.dart';
import 'package:kyora/ui/screens/notifications_screen.dart';
import 'package:kyora/ui/screens/premium_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Cloud extends CloudApi {
  @override
  Future<PremiumInfo> premiumInfo() async => PremiumInfo.fromJson({
    'active': false,
    'payment_mode': 'midtrans',
    'midtrans_siap': true,
    'packages': [
      {
        'id': '1w',
        'name': '1 Minggu',
        'price': 5000,
        'normal_price': 10000,
        'discount_percent': 50,
        'duration_days': 7,
        'bonus_kyrstal': 500,
      },
      {
        'id': '1y',
        'name': '1 Tahun',
        'price': 65000,
        'duration_days': 365,
        'bonus_kyrstal': 20000,
      },
    ],
    'history': [
      {
        'id': 'h1',
        'package_name': '1 Bulan',
        'amount': 10000,
        'status': 'approved',
        'created_at': 1700000000000,
      },
    ],
  });

  @override
  Future<FriendState> friends() async => const FriendState();

  @override
  Future<AffinityState> affinityState() async =>
      AffinityState.fromJson(const {});

  @override
  Future<int> chatUnread() async => 0;

  Future<(List<ClanNotification>, int)> clanNotifications() async =>
      (const <ClanNotification>[], 0);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;

  Future<void> mount(
    WidgetTester tester,
    Widget home, {
    Future<void> Function(SharedPreferences prefs)? seed,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    if (seed != null) await seed(prefs);
    app = AppState(prefs, cloud: _Cloud());
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: app,
        child: MaterialApp(
          theme: K.theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(2),
            ),
            child: KyoraDimensScope(
              dimens: KyoraDimens.hitung(320),
              child: inner!,
            ),
          ),
          home: home,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  testWidgets(
    'premium 320dp font200%: rencana list §8, terpilih accentTint+centang, '
    'harga tabular, tab switching',
    (tester) async {
      await mount(tester, const PremiumScreen());
      expect(tester.takeException(), isNull);

      // Banner reward gradien emas + teks onPremium.
      final banner = tester
          .widgetList<Container>(find.byType(Container))
          .where(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).gradient != null,
          )
          .first;
      final gradien =
          (banner.decoration! as BoxDecoration).gradient! as LinearGradient;
      expect(gradien.colors.first, K.premium);

      // Baris rencana: min 56, ikon 20, grup radius 18.
      final baris = find.byType(KyoraListRow);
      expect(baris, findsWidgets);
      for (final e in baris.evaluate()) {
        expect(
          tester.getSize(find.byWidget(e.widget)).height,
          greaterThanOrEqualTo(56),
        );
      }
      final ikonPaket = find.descendant(
        of: baris.first,
        matching: find.byIcon(KyoraIcons.star),
      );
      expect(tester.widget<Icon>(ikonPaket).size, 20);

      // Terpilih (paket pertama) accentTint + centang.
      expect(
        find.descendant(
          of: baris.first,
          matching: find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color == K.accentTint,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: baris.first,
          matching: find.byIcon(KyoraIcons.checkCircle),
        ),
        findsOneWidget,
      );

      // Harga tabular.
      final harga = tester.widget<Text>(find.text('Rp65.000'));
      expect(
        harga.style!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );

      // Tab switching bolak-balik tanpa overflow.
      for (final label in ['Benefit', 'Riwayat', 'Paket']) {
        final tab = find.text(label).first;
        await tester.ensureVisible(tab);
        await tester.pump();
        await tester.tap(tab);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'tab $label');
      }
      expect(find.text('1 Tahun'), findsWidgets);
    },
  );

  testWidgets('notifikasi 320dp font200%: baris §8 min56, tab switching', (
    tester,
  ) async {
    await mount(
      tester,
      const NotificationsScreen(),
      seed: (prefs) => NotifikasiLokal(prefs).simpan([
        InboxItem(
          id: 'n1',
          kind: 'reply',
          title: 'Balasan baru',
          body: 'Isi balasan komentar yang cukup panjang untuk dua baris',
          refSlug: 'anime-episode-1',
          fromId: 'u1',
          fromName: 'Teman',
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ),
        InboxItem(
          id: 'n2',
          kind: 'friend',
          title: 'Permintaan teman',
          body: 'Seseorang ingin berteman',
          isRead: true,
          createdAt: DateTime.now().millisecondsSinceEpoch - 3600000,
        ),
      ]),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    final baris = find.byType(KyoraListRow);
    expect(baris, findsWidgets);
    for (final e in baris.evaluate()) {
      expect(
        tester.getSize(find.byWidget(e.widget)).height,
        greaterThanOrEqualTo(56),
      );
    }
    // Belum dibaca = accentTint.
    expect(
      find.byWidgetPredicate((w) => w is ColoredBox && w.color == K.accentTint),
      findsWidgets,
    );

    for (final label in ['Komentar', 'Clan', 'Semua']) {
      await tester.tap(find.text(label).first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'tab $label');
    }
  });

  testWidgets(
    'unduhan 320dp font200%: baris §8 min56, status berikon+kata, dok mode',
    (tester) async {
      DownloadManager.instance.tasks = [
        DownloadTask(
          episodeSlug: 'anime-a-episode-1',
          animeSlug: 'anime-a',
          animeTitle: 'Anime A',
          episodeTitle: 'Episode 1',
          poster: '',
          sources: const [],
          directory: '',
          quality: '720p',
          status: 'done',
          sizeBytes: 1024 * 1024,
        ),
        DownloadTask(
          episodeSlug: 'anime-a-episode-2',
          animeSlug: 'anime-a',
          animeTitle: 'Anime A',
          episodeTitle: 'Episode 2',
          poster: '',
          sources: const [],
          directory: '',
          quality: '720p',
          status: 'downloading',
          received: 50,
          total: 100,
          sizeBytes: 512 * 1024,
        ),
      ];
      addTearDown(() => DownloadManager.instance.tasks = []);
      await mount(tester, const DownloadsScreen());
      expect(tester.takeException(), isNull);
      expect(find.textContaining('siap diputar offline'), findsWidgets);
      expect(find.text('Anime'), findsWidgets);

      await tester.tap(find.text('Anime A').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);

      final baris = find.byType(KyoraListRow);
      expect(baris, findsWidgets);
      for (final e in baris.evaluate()) {
        expect(
          tester.getSize(find.byWidget(e.widget)).height,
          greaterThanOrEqualTo(56),
        );
      }
      expect(find.textContaining('Selesai'), findsWidgets);
      expect(find.textContaining('Mengunduh 50%'), findsWidgets);
      expect(find.byIcon(KyoraIcons.checkCircle), findsWidgets);
    },
  );

  testWidgets('maintenance 320dp font200% tanpa overflow', (tester) async {
    await mount(tester, const MaintenanceScreen());
    expect(find.text('Kyora sedang dirawat'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
