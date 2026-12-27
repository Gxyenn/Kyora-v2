import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/kyora_icons.dart';
import 'package:kyora/ui/screens/kyroom_screen.dart';
import 'package:kyora/ui/widgets/suara_widgets.dart';

void main() {
  group('lencana belum dibaca §9.1', () {
    test('label maksimal 99+', () {
      expect(labelLencanaBelumDibaca(1), '1');
      expect(labelLencanaBelumDibaca(99), '99');
      expect(labelLencanaBelumDibaca(100), '99+');
      expect(labelLencanaBelumDibaca(150), '99+');
    });

    Future<void> pompa(WidgetTester tester, int lencana) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TombolPanggilan(
            ikon: KyoraIcons.chatBubble,
            label: 'Chat',
            aktif: false,
            lencana: lencana,
            onTap: () {},
          ),
        ),
      ),
    );

    testWidgets('badge tampil hanya bila ada unread, min 18dp', (tester) async {
      await pompa(tester, 0);
      expect(find.text('0'), findsNothing);
      await pompa(tester, 3);
      expect(find.text('3'), findsOneWidget);
      final ukuran = tester.getSize(
        find.ancestor(of: find.text('3'), matching: find.byType(Container)),
      );
      expect(ukuran.width, greaterThanOrEqualTo(18));
      expect(ukuran.height, greaterThanOrEqualTo(18));
      await pompa(tester, 150);
      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('geseran panel chat §9.1', () {
    Offset batasi(Offset geser) => batasiGeserPanelChat(
      geser: geser,
      layar: const Size(360, 800),
      lebarPanel: 340,
      tinggiPanel: 292,
      atasAman: 24,
      bawahDasar: 128,
      bawahMin: 32,
    );

    test('tidak keluar layar kiri/kanan', () {
      // Panel 340 di layar 360: ruang geser horizontal hanya 2dp.
      expect(batasi(const Offset(500, 0)).dx, 2);
      expect(batasi(const Offset(-500, 0)).dx, -2);
    });

    test('tidak menutupi status bar dan tidak turun melewati nav', () {
      // Atas panel awal: 800-128-292=380; batas atas aman 24+8=32.
      expect(batasi(const Offset(0, -1000)).dy, -348);
      expect(batasi(const Offset(0, 1000)).dy, 96);
    });

    test('geseran wajar dipertahankan (posisi awet di room)', () {
      expect(batasi(const Offset(1, -40)), const Offset(1, -40));
      expect(batasi(Offset.zero), Offset.zero);
    });
  });
}
