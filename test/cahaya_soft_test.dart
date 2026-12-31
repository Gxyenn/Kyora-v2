import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/widgets/cahaya_soft.dart';

void main() {
  testWidgets('CahayaSoft tidak mengubah ukuran child', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: CahayaSoft(
            warna: Color(0xFF7052E8),
            sebaran: 24,
            child: SizedBox(width: 40, height: 40),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(CahayaSoft)), const Size(40, 40));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CahayaSoft kartu lebar tetap selebar ruangnya',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CahayaSoft(
              warna: Color(0xFF7052E8),
              intensitas: .75,
              sebaran: 22,
              posisi: Alignment(-.72, 0),
              child: SizedBox(height: 76),
            ),
          ],
        ),
      ),
    );
    final lebar = tester.getSize(find.byType(CahayaSoft)).width;
    expect(lebar, tester.view.physicalSize.width /
        tester.view.devicePixelRatio);
    expect(tester.takeException(), isNull);
  });
}
