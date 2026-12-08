import 'package:asksam/widgets/mascot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: c!,
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('the mascot paints at every size without error',
      (tester) async {
    for (final size in [120.0, 150.0, 240.0]) {
      await tester.pumpWidget(_wrap(Mascot(height: size, thinking: true)));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the mascot keeps the Onee proportions', (tester) async {
    await tester.pumpWidget(_wrap(const Mascot(height: 150)));
    expect(tester.getSize(find.byType(Mascot)), const Size(150 * 0.727, 150));
  });

  testWidgets('the mascot hops and calls back on tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_wrap(Mascot(onTap: () => taps++)));
    await tester.tap(find.byType(Mascot));
    await tester.pump(const Duration(milliseconds: 200));
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 600));
  });
}
