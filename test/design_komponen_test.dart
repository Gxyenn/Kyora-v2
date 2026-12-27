import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/data/extra_models.dart';
import 'package:kyora/data/models.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/broadcast_offline.dart';
import 'package:kyora/ui/widgets/common.dart';
import 'package:kyora/ui/widgets/kyora_nav_bar.dart';
import 'package:kyora/ui/widgets/mode_sheet.dart';
import 'package:kyora/ui/widgets/unduh_sheet.dart';

Widget _bungkus(Widget anak, {Size ukuran = const Size(390, 800)}) =>
    MaterialApp(
      theme: K.theme,
      home: MediaQuery(
        data: MediaQueryData(size: ukuran),
        child: Scaffold(body: anak),
      ),
    );

BoxDecoration _dekorasi(WidgetTester tester, Finder f) => tester
    .widgetList<Container>(
      find.descendant(of: f, matching: find.byType(Container)),
    )
    .map((c) => c.decoration)
    .whereType<BoxDecoration>()
    .first;

void main() {
  testWidgets('popup info: permukaan modal, X kanan atas, tanpa tombol Close', (
    tester,
  ) async {
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showKyoraDialog<void>(
              context,
              judul: 'Info',
              isi: 'Isi popup.',
            ),
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    final dialog = tester.widget<Dialog>(find.byType(Dialog));
    expect(dialog.backgroundColor, Colors.transparent);
    final permukaan = tester.widget<KyoraSurface>(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(KyoraSurface),
      ),
    );
    expect(permukaan.level, KyoraSurfaceLevel.modal);
    expect(permukaan.borderRadius, BorderRadius.circular(K.radiusPopup));
    final penghalang = tester.widget<ModalBarrier>(
      find.byType(ModalBarrier).last,
    );
    expect(penghalang.color, K.modalScrim);
    expect(find.byType(KyoraTombolTutup), findsOneWidget);
    expect(tester.getSize(find.byType(KyoraTombolTutup)), const Size(36, 36));
    expect(find.text('Close'), findsNothing);
    expect(find.text('Tutup'), findsNothing);
    expect(find.text('Batal'), findsNothing);

    await tester.tap(find.byType(KyoraTombolTutup));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('popup keputusan bahaya: tombol danger + batal surface2', (
    tester,
  ) async {
    bool? hasil;
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              hasil = await showKyoraDialog<bool>(
                context,
                judul: 'Hapus?',
                labelKonfirmasi: 'Hapus',
                bahaya: true,
                ikon: KyoraIcons.deleteSweep,
              );
            },
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.byType(KyoraTombolTutup), findsNothing);
    final warna = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => (c.decoration as BoxDecoration?)?.color)
        .toSet();
    expect(warna, contains(K.danger));
    expect(warna, contains(K.surface2));
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(hasil, isTrue);
  });

  testWidgets('sheet: modal, radius atas 30, drag handle, scrim modal', (
    tester,
  ) async {
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showKyoraSheet<void>(
              context,
              builder: (_) =>
                  const KyoraSheetHeader(judul: 'Judul sheet', subjudul: 'Sub'),
            ),
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();

    expect(find.byType(KyoraDragHandle), findsOneWidget);
    final permukaan = tester
        .widgetList<KyoraSurface>(find.byType(KyoraSurface))
        .where((m) => m.level == KyoraSurfaceLevel.modal);
    expect(permukaan, isNotEmpty);
    expect(
      permukaan.map((m) => m.borderRadius).toSet(),
      contains(
        const BorderRadius.vertical(top: Radius.circular(K.radiusSheet)),
      ),
    );
    final penghalang = tester.widget<ModalBarrier>(
      find.byType(ModalBarrier).last,
    );
    expect(penghalang.color, K.modalScrim);
  });

  testWidgets('navbar: pil bar blur, aktif melebar accent berlabel', (
    tester,
  ) async {
    var terpilih = 0;
    await tester.pumpWidget(
      _bungkus(
        Align(
          alignment: Alignment.bottomCenter,
          child: StatefulBuilder(
            builder: (context, atur) => KyoraNavBar(
              selectedIndex: terpilih,
              onSelect: (i) => atur(() => terpilih = i),
              dimens: KyoraDimens.hitung(390),
            ),
          ),
        ),
      ),
    );
    final dock = tester.widget<KyoraSurface>(
      find
          .descendant(
            of: find.byType(KyoraNavBar),
            matching: find.byType(KyoraSurface),
          )
          .first,
    );
    expect(dock.level, KyoraSurfaceLevel.bar);
    expect(dock.borderRadius, BorderRadius.circular(K.radiusPil));
    expect(
      find.descendant(
        of: find.byType(KyoraNavBar),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Explore'), findsNothing);
    // Pil aktif lebih lebar daripada slot diam.
    final lebarAktif = tester.getSize(find.text('Home')).width;
    expect(lebarAktif, greaterThan(0));

    await tester.tap(find.byIcon(KyoraIcons.calendarMonth));
    await tester.pumpAndSettle();
    expect(terpilih, 2);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Home'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tombol: varian warna, nonaktif redup, memuat lebar tetap', (
    tester,
  ) async {
    await tester.pumpWidget(
      _bungkus(
        const Column(
          children: [
            KyoraTombol(label: 'Utama', onTap: _noop),
            KyoraTombol(
              label: 'Sekunder',
              jenis: KyoraJenisTombol.sekunder,
              onTap: _noop,
            ),
            KyoraTombol(
              label: 'Emas',
              jenis: KyoraJenisTombol.emas,
              onTap: _noop,
            ),
            KyoraTombol(
              label: 'Bahaya',
              jenis: KyoraJenisTombol.bahaya,
              onTap: _noop,
            ),
            KyoraTombol(label: 'Mati', onTap: null),
          ],
        ),
      ),
    );
    BoxDecoration dekor(String label) => _dekorasi(
      tester,
      find.ancestor(of: find.text(label), matching: find.byType(KyoraTombol)),
    );
    expect(dekor('Utama').color, K.accent);
    expect(dekor('Sekunder').color, K.surface2);
    expect(dekor('Emas').color, K.premium);
    expect(dekor('Bahaya').color, K.danger);
    expect(dekor('Mati').color, K.surface2);
    for (final label in ['Utama', 'Sekunder', 'Emas', 'Bahaya', 'Mati']) {
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text(label),
                matching: find.byType(KyoraTombol),
              ),
            )
            .height,
        greaterThanOrEqualTo(48),
      );
    }

    await tester.pumpWidget(
      _bungkus(
        const Center(
          child: KyoraTombol(label: 'Simpan', onTap: _noop),
        ),
      ),
    );
    final sebelum = tester.getSize(find.byType(KyoraTombol));
    await tester.pumpWidget(
      _bungkus(
        const Center(
          child: KyoraTombol(label: 'Simpan', onTap: null, memuat: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getSize(find.byType(KyoraTombol)), sebelum);
  });

  testWidgets('chip, tab dalam, kolom popup, baris aksi, banner, dok', (
    tester,
  ) async {
    await tester.pumpWidget(
      _bungkus(
        ListView(
          children: [
            const Row(
              children: [
                KyoraChip(label: 'Diam', terpilih: false, onTap: _noop),
                KyoraChip(label: 'Aktif', terpilih: true, onTap: _noop),
              ],
            ),
            KyoraTabDalam(
              label: const ['Daftar', 'Saya', 'Gacha'],
              terpilih: 1,
              onPilih: (_) {},
            ),
            const KyoraKolom(hint: 'Layar'),
            const KyoraKolom(hint: 'Popup', diPopup: true),
            const KyoraBarisAksi(
              ikon: KyoraIcons.deleteSweep,
              judul: 'Hapus',
              bahaya: true,
              onTap: _noop,
            ),
            const KyoraBannerPromo(judul: 'Promo', pesan: 'Isi promo'),
            KyoraDokAksi(
              slot: const [
                KyoraSlotDok(
                  ikon: KyoraIcons.playArrow,
                  label: 'Putar',
                  onTap: _noop,
                  aktif: true,
                ),
                KyoraSlotDok(
                  ikon: KyoraIcons.download,
                  label: 'Unduh',
                  onTap: _noop,
                ),
              ],
            ),
          ],
        ),
      ),
    );

    BoxDecoration dekorTeks(String label, Type tipe) => _dekorasi(
      tester,
      find.ancestor(of: find.text(label), matching: find.byType(tipe)),
    );
    expect(dekorTeks('Diam', KyoraChip).color, K.surface2);
    expect(dekorTeks('Aktif', KyoraChip).color, K.accentTint);
    expect(find.byIcon(KyoraIcons.checkCircle), findsOneWidget);
    expect(
      tester
          .getSize(
            find.ancestor(
              of: find.text('Diam'),
              matching: find.byType(KyoraChip),
            ),
          )
          .height,
      greaterThanOrEqualTo(36),
    );

    final trek = tester.widget<KyoraSurface>(
      find
          .descendant(
            of: find.byType(KyoraTabDalam),
            matching: find.byType(KyoraSurface),
          )
          .first,
    );
    expect(trek.level, KyoraSurfaceLevel.surface1);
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

    final kolom = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(kolom[0].decoration!.fillColor, K.surface2);
    expect(kolom[1].decoration!.fillColor, K.surface2);

    final ikonBaris = tester.widget<Icon>(
      find.descendant(
        of: find.byType(KyoraBarisAksi),
        matching: find.byType(Icon),
      ),
    );
    expect(ikonBaris.size, inInclusiveRange(18, 20));
    expect(ikonBaris.color, K.dangerText);

    final promo = dekorTeks('Promo', KyoraBannerPromo);
    expect(promo.border, isNull);
    expect(promo.borderRadius, BorderRadius.circular(K.radiusKartu));
    final gradien = promo.gradient! as LinearGradient;
    expect(gradien.colors.first.a, closeTo(0.18, 0.001));
    expect(gradien.colors.last.a, closeTo(0.04, 0.001));

    expect(find.text('Putar'), findsOneWidget);
    expect(find.text('Unduh'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('banner offline permukaan bar radius 18 + X', (tester) async {
    var ditutup = false;
    await tester.pumpWidget(
      _bungkus(
        OfflineBanner(
          jumlahSiap: 2,
          onOpenDownloads: () {},
          onDismiss: () => ditutup = true,
        ),
      ),
    );
    final permukaan = tester.widget<KyoraSurface>(
      find.descendant(
        of: find.byType(KyoraBannerRingkas),
        matching: find.byType(KyoraSurface),
      ),
    );
    expect(permukaan.level, KyoraSurfaceLevel.bar);
    expect(permukaan.borderRadius, BorderRadius.circular(K.radiusBannerStatus));
    await tester.tap(find.byType(KyoraTombolTutup));
    expect(ditutup, isTrue);
  });

  testWidgets('broadcast: X kanan atas, tanpa tombol Mengerti/Tutup', (
    tester,
  ) async {
    var ditutup = false;
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showBroadcastDialog(
              context,
              BroadcastInfo.fromJson({'title': 'Halo', 'message': 'Isi'}),
              onDismiss: () => ditutup = true,
            ),
            child: const Text('Buka'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.text('Mengerti'), findsNothing);
    expect(find.text('Tutup'), findsNothing);
    expect(find.byType(KyoraTombolTutup), findsOneWidget);
    await tester.tap(find.byType(KyoraTombolTutup));
    await tester.pumpAndSettle();
    expect(ditutup, isTrue);
  });

  testWidgets('sheet mode & unduh memakai komponen bersama', (tester) async {
    String? mode;
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => mode = await pilihMode(context, 'anime'),
            child: const Text('Mode'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mode'));
    await tester.pumpAndSettle();
    expect(find.byType(KyoraListGroup), findsOneWidget);
    expect(find.byType(KyoraListRow), findsNWidgets(5));
    await tester.tap(find.text('Manga'));
    await tester.pumpAndSettle();
    expect(mode, 'manga');

    PilihanUnduh? pilihan;
    const eps = [Episode('e1', 'Ep 1', '1'), Episode('e2', 'Ep 2', '2')];
    await tester.pumpWidget(
      _bungkus(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              pilihan = await pilihUnduhan(
                context,
                judul: 'Judul',
                episodes: eps,
                awal: eps.first,
                kualitas: const ['720p', '480p'],
              );
            },
            child: const Text('Unduh'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Unduh'));
    await tester.pumpAndSettle();
    expect(find.byType(KyoraChip), findsNWidgets(2));
    expect(find.byType(KyoraTombol), findsOneWidget);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unduh 1 episode'));
    await tester.pumpAndSettle();
    expect(pilihan?.kualitas, '480p');
    expect(pilihan?.episodes.single.slug, 'e1');
  });

  testWidgets('status kosong/error: ikon 32 + coba lagi berikon refresh', (
    tester,
  ) async {
    var coba = 0;
    await tester.pumpWidget(
      _bungkus(StatusPanel(title: 'Kosong', onRetry: () => coba++)),
    );
    final ikon = tester.widget<Icon>(find.byIcon(KyoraIcons.cloudOff));
    expect(ikon.size, inInclusiveRange(28, 36));
    expect(find.byIcon(KyoraIcons.refresh), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    expect(coba, 1);
  });
}

void _noop() {}
