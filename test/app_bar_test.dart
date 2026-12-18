import 'dart:io';

import 'package:asksam/widgets/ask_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pushSecondPage(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => child)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('AskAppBar shows the shared back chevron and the title', (
    tester,
  ) async {
    await _pushSecondPage(
      tester,
      const Scaffold(
        appBar: AskAppBar(title: 'Maktaba'),
        body: SizedBox(),
      ),
    );

    expect(find.byIcon(Icons.chevron_left_rounded), findsOneWidget);
    expect(find.text('Maktaba'), findsOneWidget);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.chevron_left_rounded)).size,
      30,
    );
  });

  testWidgets('AskAppBar draws no back button when it cannot pop', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          appBar: AskAppBar(title: 'Nyumbani'),
          body: SizedBox(),
        ),
      ),
    );

    expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
  });

  test('every screen uses AskAppBar instead of its own AppBar', () {
    final offenders = <String>[];
    for (final dir in ['lib/screens', 'lib/eye/widgets']) {
      for (final entity in Directory(dir).listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = entity.readAsStringSync();
        if (RegExp(r'(?<!Ask)AppBar\(').hasMatch(source)) {
          offenders.add(entity.path);
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
