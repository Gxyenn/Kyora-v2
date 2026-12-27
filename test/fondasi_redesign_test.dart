import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:kyora/ui/widgets/kyora_nav_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _bungkus(Widget anak, {bool kontrasTinggi = false}) => MaterialApp(
  theme: K.theme,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(390, 800),
      highContrast: kontrasTinggi,
    ),
    child: Scaffold(body: anak),
  ),
);

void main() {
  setUp(() => ThemeController.instance.resetUntukTest());
  tearDown(() => ThemeController.instance.resetUntukTest());

  group('kontras aksen (§2.1)', () {
    test('onColor + accentText aksen sangat terang & sangat gelap ≥4.5', () {
      for (final aksen in [
        Colors.white,
        const Color(0xFFFFF59D),
        Colors.black,
        const Color(0xFF12002E),
        const Color(0xFF7052E8),
        const Color(0xFF808080),
      ]) {
        expect(
          rasioKontras(onColor(aksen), aksen),
          greaterThanOrEqualTo(4.5),
          reason: 'onColor $aksen',
        );
        expect(
          rasioKontras(teksDiPermukaan(aksen), const Color(0xFF45454B)),
          greaterThanOrEqualTo(4.5),
          reason: 'accentText gelap $aksen',
        );
        expect(
          rasioKontras(
            teksDiPermukaan(aksen, brightness: Brightness.light),
            const Color(0xFFCECED3),
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'accentText terang $aksen',
        );
      }
    });

    test('semua aksen picker: onAccent & accentText lulus', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      for (final a in katalogAksen) {
        await ThemeController.instance.select(a, preferences: prefs);
        expect(rasioKontras(K.onAccent, K.accent), greaterThanOrEqualTo(4.5));
        expect(
          rasioKontras(K.accentText, const Color(0xFF45454B)),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('teks makna di permukaan ≥4.5', () {
      for (final makna in [K.success, K.warning, K.danger, K.info, K.premium]) {
        expect(
          rasioKontras(K.teksMakna(makna), const Color(0xFF45454B)),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('token permukaan (§3.2)', () {
    test('Glass gelap: blur hanya bar 24 / modal 32, hairline putih 12', () {
      for (final level in KyoraSurfaceLevel.values) {
        final gaya = gayaPermukaan(level);
        expect(gaya.blurSigma, switch (level) {
          KyoraSurfaceLevel.bar => 24,
          KyoraSurfaceLevel.modal => 32,
          _ => 0,
        });
        expect(gaya.edgeColor, const Color.fromRGBO(255, 255, 255, 0.12));
      }
    });

    test('Basic gelap solid persis, tanpa blur/hairline', () {
      Color warna(KyoraSurfaceLevel l) =>
          gayaPermukaan(l, transparansi: false).color;
      expect(warna(KyoraSurfaceLevel.surface1), const Color(0xFF23232B));
      expect(warna(KyoraSurfaceLevel.surface2), const Color(0xFF2C2C35));
      expect(warna(KyoraSurfaceLevel.surface3), const Color(0xFF373741));
      expect(warna(KyoraSurfaceLevel.bar), const Color(0xFF17171D));
      expect(warna(KyoraSurfaceLevel.modal), const Color(0xFF17171D));
      for (final level in KyoraSurfaceLevel.values) {
        final gaya = gayaPermukaan(level, transparansi: false);
        expect(gaya.blur, isFalse);
        expect(gaya.edgeColor, isNull);
      }
    });

    test(
      'light: token §2.1/§3.2 + mekanisme switch, default tetap gelap',
      () async {
        expect(K.terang, isFalse);
        expect(K.theme.brightness, Brightness.dark);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        await ThemeController.instance.setBrightness(
          Brightness.light,
          preferences: prefs,
        );
        expect(K.textPrimary, const Color(0xFF16161C));
        expect(K.textSecondary, const Color(0xFF3F404A));
        expect(K.textMuted, const Color(0xFF50515E));
        expect(K.surface1, const Color.fromRGBO(255, 255, 255, 0.65));
        expect(K.surface2, const Color.fromRGBO(0, 0, 0, 0.05));
        expect(K.surface3, const Color.fromRGBO(0, 0, 0, 0.10));
        expect(K.divider, const Color.fromRGBO(0, 0, 0, 0.08));
        expect(K.bar, Colors.white.withValues(alpha: 0.84));
        expect(K.modal, Colors.white.withValues(alpha: 0.90));
        expect(K.backgroundTop, const Color(0xFFF7F7FA));
        expect(K.backgroundBottom, const Color(0xFFECECF2));
        expect(K.accentTint.a, closeTo(0.14, 0.001));
        expect(K.theme.brightness, Brightness.light);
        expect(
          rasioKontras(K.accentText, const Color(0xFFCECED3)),
          greaterThanOrEqualTo(4.5),
        );
        // Basic terang.
        expect(
          gayaPermukaan(
            KyoraSurfaceLevel.surface1,
            brightness: Brightness.light,
            transparansi: false,
          ).color,
          Colors.white,
        );
        expect(
          gayaPermukaan(
            KyoraSurfaceLevel.surface2,
            brightness: Brightness.light,
            transparansi: false,
          ).color,
          const Color(0xFFEBEBF0),
        );
      },
    );

    test('sakelar transparansi persisten', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await ThemeController.instance.setTransparansi(false, preferences: prefs);
      expect(K.surface1, const Color(0xFF23232B));
      expect(prefs.getBool('kyora_transparansi'), isFalse);
      ThemeController.instance.resetUntukTest();
      await ThemeController.instance.load(prefs);
      expect(ThemeController.instance.transparansi, isFalse);
      expect(ThemeController.instance.terang, isFalse);
    });
  });

  group('KyoraSurface fallback Basic', () {
    testWidgets('Glass bar: BackdropFilter; surface1 tanpa blur', (
      tester,
    ) async {
      await tester.pumpWidget(
        _bungkus(
          const Column(
            children: [
              KyoraSurface(
                level: KyoraSurfaceLevel.bar,
                child: SizedBox(height: 48, child: Text('bar')),
              ),
              KyoraSurface(
                level: KyoraSurfaceLevel.surface1,
                child: SizedBox(height: 48, child: Text('kartu')),
              ),
            ],
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('transparansi mati: solid Basic, tanpa blur', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await ThemeController.instance.setTransparansi(false, preferences: prefs);
      await tester.pumpWidget(
        _bungkus(
          const KyoraSurface(
            level: KyoraSurfaceLevel.modal,
            child: SizedBox(height: 48, child: Text('modal')),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      final dekor = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.color != null);
      expect(dekor.color, const Color(0xFF17171D));
      expect(dekor.border, isNull);
    });

    testWidgets('highContrast sistem: fallback Basic walau transparansi on', (
      tester,
    ) async {
      await tester.pumpWidget(
        _bungkus(
          const KyoraSurface(
            level: KyoraSurfaceLevel.bar,
            child: SizedBox(height: 48, child: Text('bar')),
          ),
          kontrasTinggi: true,
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
    });
  });

  group('daftar §8', () {
    testWidgets('geometri grup/baris/divider persis spec', (tester) async {
      var sakelar = false;
      await tester.pumpWidget(
        _bungkus(
          Padding(
            padding: const EdgeInsets.all(16),
            child: KyoraListGroup(
              label: 'Pemutaran',
              baris: [
                KyoraListRow(
                  judul: 'Putar berikutnya',
                  ikon: KyoraIcons.playCircle,
                  jenis: KyoraJenisBaris.sakelar,
                  sakelar: sakelar,
                  onSakelar: (v) => sakelar = v,
                ),
                const KyoraListRow(
                  judul: 'Kualitas video',
                  subjudul: 'Dipakai saat video mulai diputar',
                  ikon: KyoraIcons.highQuality,
                  jenis: KyoraJenisBaris.pilihan,
                  nilai: '720p',
                  onTap: _noop,
                ),
                const KyoraListRow(
                  judul: 'Versi',
                  ikon: KyoraIcons.info,
                  jenis: KyoraJenisBaris.info,
                  nilai: '1.0',
                ),
              ],
            ),
          ),
        ),
      );
      // Label 11.5 SemiBold muted, 8 di atas kartu.
      final label = tester.widget<Text>(find.text('Pemutaran'));
      expect(label.style?.fontSize, 11.5);
      expect(label.style?.fontWeight, FontWeight.w600);
      expect(label.style?.color, K.textMuted);
      final kartu = find.byType(KyoraSurface);
      expect(
        tester.getTopLeft(kartu).dy -
            tester.getBottomLeft(find.text('Pemutaran')).dy,
        closeTo(8, 0.5),
      );
      expect(
        tester.widget<KyoraSurface>(kartu).borderRadius,
        BorderRadius.circular(18),
      );
      // Baris min 56, judul 14 SemiBold satu baris, ikon 20.
      for (final judul in ['Putar berikutnya', 'Kualitas video', 'Versi']) {
        final baris = find.ancestor(
          of: find.text(judul),
          matching: find.byType(KyoraListRow),
        );
        expect(tester.getSize(baris.first).height, greaterThanOrEqualTo(56));
      }
      final judul = tester.widget<Text>(find.text('Kualitas video'));
      expect(judul.style?.fontSize, 14);
      expect(judul.style?.fontWeight, FontWeight.w600);
      expect(judul.maxLines, 1);
      expect(tester.widget<Icon>(find.byIcon(KyoraIcons.highQuality)).size, 20);
      // Padding baris 16×12: judul mulai 16+20+12 dari tepi kartu.
      expect(
        tester.getTopLeft(find.text('Kualitas video')).dx -
            tester.getTopLeft(kartu).dx,
        closeTo(48, 0.5),
      );
      // Divider: 2 (antar 3 baris), sejajar judul, tak ada setelah terakhir.
      final divider = find.byType(Divider);
      expect(divider, findsNWidgets(2));
      expect(
        tester.getTopLeft(divider.first).dx,
        closeTo(tester.getTopLeft(find.text('Putar berikutnya')).dx, 0.5),
      );
      expect(tester.widget<Divider>(divider.first).color, K.divider);
      // Ketuk baris sakelar membalik; baris info tidak bisa diketuk.
      await tester.tap(find.text('Putar berikutnya'));
      expect(sakelar, isTrue);
      expect(find.text('720p'), findsOneWidget);
      expect(find.text('1.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('varian navigasi/aksi/merusak + antargrup 16', (tester) async {
      var aksi = 0;
      await tester.pumpWidget(
        _bungkus(
          ListView(
            children: [
              KyoraListGroup(
                label: 'Akun',
                baris: [
                  const KyoraListRow(
                    judul: 'Profil',
                    ikon: KyoraIcons.person,
                    onTap: _noop,
                  ),
                  KyoraListRow(
                    judul: 'Segarkan',
                    ikon: KyoraIcons.refresh,
                    jenis: KyoraJenisBaris.aksi,
                    onTap: () => aksi++,
                  ),
                ],
              ),
              const KyoraListGroup(
                jarakBawah: 0,
                baris: [
                  KyoraListRow(
                    judul: 'Hapus akun',
                    ikon: KyoraIcons.deleteSweep,
                    jenis: KyoraJenisBaris.merusak,
                    onTap: _noop,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      expect(find.byIcon(KyoraIcons.chevronRight), findsOneWidget);
      await tester.tap(find.text('Segarkan'));
      expect(aksi, 1);
      final merusak = tester.widget<Text>(find.text('Hapus akun'));
      expect(merusak.style?.color, K.dangerText);
      final grup = find.byType(KyoraListGroup);
      expect(
        tester.getTopLeft(grup.last).dy - tester.getBottomLeft(grup.first).dy,
        closeTo(0, 0.5),
      );
      // Jarak antargrup = padding bawah grup pertama 16.
      final kartuPertama = find.byType(KyoraSurface).first;
      expect(
        tester.getTopLeft(find.byType(KyoraSurface).last).dy -
            tester.getBottomLeft(kartuPertama).dy,
        closeTo(16, 0.5),
      );
    });
  });

  group('komponen bersama', () {
    testWidgets(
      'chip terpilih accentTint+centang, tab surface1/3, navbar pil',
      (tester) async {
        await tester.pumpWidget(
          _bungkus(
            Column(
              children: [
                const Row(
                  children: [
                    KyoraChip(label: 'Diam', terpilih: false, onTap: _noop),
                    KyoraChip(label: 'Aktif', terpilih: true, onTap: _noop),
                  ],
                ),
                KyoraTabDalam(
                  label: const ['Satu', 'Dua'],
                  terpilih: 0,
                  onPilih: (_) {},
                ),
                KyoraNavBar(
                  selectedIndex: 0,
                  onSelect: (_) {},
                  dimens: KyoraDimens.hitung(390),
                ),
              ],
            ),
          ),
        );
        BoxDecoration dekorChip(String label) => tester
            .widgetList<AnimatedContainer>(
              find.descendant(
                of: find.ancestor(
                  of: find.text(label),
                  matching: find.byType(KyoraChip),
                ),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .first;
        expect(dekorChip('Diam').color, K.surface2);
        expect(dekorChip('Aktif').color, K.accentTint);
        expect(find.byIcon(KyoraIcons.checkCircle), findsOneWidget);
        // Tab: trek surface1, terpilih surface3.
        expect(
          tester
              .widget<KyoraSurface>(
                find.descendant(
                  of: find.byType(KyoraTabDalam),
                  matching: find.byType(KyoraSurface),
                ),
              )
              .level,
          KyoraSurfaceLevel.surface1,
        );
        final warnaTab = tester
            .widgetList<AnimatedContainer>(
              find.descendant(
                of: find.byType(KyoraTabDalam),
                matching: find.byType(AnimatedContainer),
              ),
            )
            .map((c) => (c.decoration as BoxDecoration?)?.color)
            .toSet();
        expect(warnaTab, contains(K.surface3));
        // Navbar: permukaan bar + pil aktif accent, label onAccent.
        expect(
          tester
              .widget<KyoraSurface>(
                find.descendant(
                  of: find.byType(KyoraNavBar),
                  matching: find.byType(KyoraSurface),
                ),
              )
              .level,
          KyoraSurfaceLevel.bar,
        );
        final labelAktif = tester.widget<Text>(find.text('Home'));
        expect(labelAktif.style?.color, K.onAccent);
      },
    );

    testWidgets('tombol ikon/teks + kolom galat berikon + toast bar', (
      tester,
    ) async {
      await tester.pumpWidget(
        _bungkus(
          Builder(
            builder: (context) => Column(
              children: [
                const KyoraTombol(
                  label: 'Teks',
                  jenis: KyoraJenisTombol.teks,
                  onTap: _noop,
                ),
                const KyoraTombolIkon(
                  ikon: KyoraIcons.search,
                  label: 'Cari',
                  onTap: _noop,
                ),
                const KyoraKolom(hint: 'Nama', galat: 'Nama wajib diisi'),
                TextButton(
                  onPressed: () => tampilkanToastKyora(
                    context,
                    'Tersimpan',
                    ikon: KyoraIcons.checkCircle,
                    warna: K.success,
                  ),
                  child: const Text('toast'),
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.widget<Text>(find.text('Teks')).style?.color, K.accentText);
      expect(tester.getSize(find.byType(KyoraTombolIkon)), const Size(48, 48));
      expect(find.text('Nama wajib diisi'), findsOneWidget);
      expect(find.byIcon(KyoraIcons.info), findsOneWidget);
      final kolom = tester.widget<TextField>(find.byType(TextField));
      expect(kolom.decoration!.fillColor, K.surface2);
      expect(
        (kolom.decoration!.enabledBorder! as OutlineInputBorder)
            .borderSide
            .color,
        K.danger,
      );
      await tester.tap(find.text('toast'));
      await tester.pump();
      expect(find.byType(KyoraToast), findsOneWidget);
      expect(find.text('Tersimpan'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}

void _noop() {}
