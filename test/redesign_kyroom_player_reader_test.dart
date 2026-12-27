import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/kyroom_screen.dart';
import 'package:kyora/ui/screens/reader_screen.dart';
import 'package:kyora/ui/screens/watch_screen.dart';
import 'package:kyora/ui/theme.dart';
import 'package:kyora/ui/widgets/kyora_komponen.dart';
import 'package:kyora/ui/widgets/suara_widgets.dart';

/// Redesign KYROOM+PLAYER+READER: ukuran panel chat §7.7, dok aksi
/// §9.1, sheet daftar §8, popup anggota modal — di 320dp + font 200%
/// tanpa overflow.
void main() {
  Future<void> pompa320(
    WidgetTester tester,
    Widget child, {
    double tinggi = 640,
  }) async {
    tester.view.physicalSize = Size(320, tinggi);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, anak) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: anak!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('panel chat: bar blur, 292 tinggi, maks 340 lebar, handle', (
    tester,
  ) async {
    var geser = Offset.zero;
    var reset = false;
    await pompa320(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: 296, // 320 - margin 24, di bawah maks 340
          height: CangkangPanelChatKyroom.tinggi,
          child: CangkangPanelChatKyroom(
            terbuka: true,
            onGeser: (d) => geser += d,
            onResetPosisi: () => reset = true,
            onTutup: () {},
            child: const Center(child: Text('No messages yet. Say hi.')),
          ),
        ),
      ),
    );
    expect(CangkangPanelChatKyroom.tinggi, inInclusiveRange(280, 300));
    expect(CangkangPanelChatKyroom.lebarMaks, 340);
    final ukuran = tester.getSize(find.byType(CangkangPanelChatKyroom));
    expect(ukuran.width, lessThanOrEqualTo(340));
    expect(ukuran.height, inInclusiveRange(280, 300));
    final permukaan = tester.widget<KyoraSurface>(
      find.byType(KyoraSurface).first,
    );
    expect(permukaan.level, KyoraSurfaceLevel.bar);
    expect(find.byType(BackdropFilter), findsWidgets);
    expect(find.byType(KyoraDragHandle), findsOneWidget);
    expect(find.text('Room chat'), findsOneWidget);
    // Seret dari header, ketuk dua kali reset posisi.
    await tester.drag(find.text('Room chat'), const Offset(0, -40));
    await tester.pump();
    expect(geser.dy, lessThan(0));
    await tester.tap(find.text('Room chat'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Room chat'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(reset, isTrue);
  });

  testWidgets('badge unread danger, label 99+', (tester) async {
    await pompa320(
      tester,
      Center(
        child: TombolPanggilan(
          ikon: KyoraIcons.chatBubble,
          label: 'Chat',
          aktif: false,
          lencana: 150,
          onTap: () {},
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
    final wadah = tester.widget<Container>(
      find.ancestor(of: find.text('99+'), matching: find.byType(Container)),
    );
    expect((wadah.decoration! as BoxDecoration).color, K.danger);
  });

  testWidgets('popup anggota modal: X, ikon mute di bar emote, host §8', (
    tester,
  ) async {
    String? emote;
    var senyap = false;
    String? aksiHost;
    await pompa320(
      tester,
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: PopupAnggotaKyroom(
            nama: 'Anggota Dengan Nama Sangat Panjang Sekali',
            avatarUrl: '',
            bingkai: '',
            userId: 'u1',
            senyap: false,
            sayaHost: true,
            dibisukan: false,
            onTutup: () {},
            onEmote: (k) => emote = k,
            onSenyap: () => senyap = true,
            onAksiHost: (a) => aksiHost = a,
          ),
        ),
      ),
      tinggi: 900,
    );
    final permukaan = tester.widget<KyoraSurface>(
      find.byType(KyoraSurface).first,
    );
    expect(permukaan.level, KyoraSurfaceLevel.modal);
    expect(find.byType(KyoraTombolTutup), findsOneWidget);
    expect(find.text('Send emote'), findsOneWidget);
    expect(find.byIcon(KyoraIcons.volumeUp), findsOneWidget);
    expect(find.byType(KyoraListGroup), findsOneWidget);
    expect(find.text('Mute for everyone'), findsOneWidget);
    expect(find.text('Remove from room'), findsOneWidget);
    await tester.tap(find.byIcon(KyoraIcons.volumeUp));
    expect(senyap, isTrue);
    await tester.tap(find.text('Tomat'));
    expect(emote, 'tomat');
    await tester.ensureVisible(find.text('Remove from room'));
    await tester.tap(find.text('Remove from room'));
    expect(aksiHost, 'keluarkan');
  });

  testWidgets('dok seek player: pil bar 48, muat 320 font200', (tester) async {
    await pompa320(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DokSeekPemutar(
            posisi: const Duration(minutes: 12, seconds: 34),
            durasi: const Duration(minutes: 24, seconds: 5),
            fraksiBuffered: .5,
            onSeek: (_) {},
            layarPenuh: false,
            onKunci: () {},
            onLayarPenuh: () {},
            formatWaktu: (d) =>
                '${d.inMinutes.toString().padLeft(2, '0')}:'
                '${(d.inSeconds % 60).toString().padLeft(2, '0')}',
          ),
        ),
      ),
    );
    final ukuran = tester.getSize(find.byType(DokSeekPemutar));
    expect(ukuran.height, 48);
    expect(ukuran.width, lessThanOrEqualTo(320));
    // Dok di atas video: warna bar solid, tanpa blur live.
    expect(find.byType(BackdropFilter), findsNothing);
    final warnaDok = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(Scaffold),
            matching: find.byType(Container),
          ),
        )
        .map((c) => (c.decoration as BoxDecoration?)?.color);
    expect(warnaDok, contains(K.bar));
    expect(find.text('12:34'), findsOneWidget);
    expect(find.text('24:05'), findsOneWidget);
  });

  testWidgets('dok reader: pil bar, slider+aksi muat 320 font200', (
    tester,
  ) async {
    await pompa320(
      tester,
      Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DokBacaKyora(
            halaman: 128,
            total: 340,
            nilaiSlider: 127,
            maksSlider: 339,
            onSlider: (_) {},
            onSliderSelesai: (_) {},
            adaSebelumnya: true,
            adaBerikutnya: true,
            adaDaftar: true,
            vertikal: true,
            autoJalan: true,
            kecepatan: 3,
            onSebelumnya: () {},
            onBerikutnya: () {},
            onDaftar: () {},
            onAuto: () {},
            onKecepatan: () {},
          ),
        ),
      ),
    );
    expect(find.text('128/340'), findsOneWidget);
    expect(find.text('3x'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    final warnaDok = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(Scaffold),
            matching: find.byType(Container),
          ),
        )
        .map((c) => (c.decoration as BoxDecoration?)?.color);
    expect(warnaDok, contains(K.bar));
    expect(
      tester.getSize(find.byType(DokBacaKyora)).width,
      lessThanOrEqualTo(320),
    );
  });

  testWidgets('sheet modal daftar §8: baris 56+, centang terpilih, 320/200%', (
    tester,
  ) async {
    String? dipilih;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, anak) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: anak!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: KyoraTombol(
                label: 'Buka',
                onTap: () => showKyoraSheet<void>(
                  context,
                  tinggiMaks: 0.75,
                  builder: (s) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      KyoraSheetHeader(
                        judul: 'Daftar chapter',
                        ikon: KyoraIcons.playlistPlay,
                        onClose: () => Navigator.pop(s),
                      ),
                      KyoraListGroup(
                        label: 'Chapter',
                        jarakBawah: 0,
                        baris: [
                          for (var i = 1; i <= 3; i++)
                            KyoraListRow(
                              judul: 'Chapter $i dengan judul panjang',
                              ikon: KyoraIcons.playlistPlay,
                              jenis: KyoraJenisBaris.aksi,
                              trailing: i == 2
                                  ? Icon(
                                      KyoraIcons.checkCircle,
                                      size: 18,
                                      color: K.accentText,
                                    )
                                  : null,
                              onTap: () {
                                dipilih = 'ch$i';
                                Navigator.pop(s);
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(KyoraDragHandle), findsOneWidget);
    expect(find.byIcon(KyoraIcons.checkCircle), findsOneWidget);
    final baris = tester.getSize(find.byType(KyoraListRow).first);
    expect(baris.height, greaterThanOrEqualTo(56));
    await tester.tap(find.textContaining('Chapter 3'));
    await tester.pumpAndSettle();
    expect(dipilih, 'ch3');
  });

  test('mediaScrim tepat 60% hitam', () {
    expect(K.mediaScrim, const Color.fromRGBO(0, 0, 0, 0.60));
  });
}
