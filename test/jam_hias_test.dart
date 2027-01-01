import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kyora/ui/widgets/jam_hias.dart';

void main() {
  testWidgets('PutaranHemat maju saat aktif, diam saat senyap atau stop', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final putaran = PutaranHemat(duration: const Duration(seconds: 1))
      ..repeat();
    await tester.pump(const Duration(milliseconds: 330));
    expect(putaran.value, closeTo(.33, .001));

    putaran.senyap = true;
    final tahan = putaran.value;
    await tester.pump(const Duration(milliseconds: 330));
    expect(putaran.value, tahan);

    putaran.senyap = false;
    await tester.pump(const Duration(milliseconds: 99));
    expect(putaran.value, greaterThan(tahan));
    putaran.dispose();
  });
}
