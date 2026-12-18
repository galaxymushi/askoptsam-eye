import 'dart:math' as math;

import 'package:asksam/content/eye_facts.dart';
import 'package:asksam/content/fact_photos.dart';
import 'package:asksam/l10n.dart';
import 'package:asksam/screens/fact_screen.dart';
import 'package:asksam/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG 2.2 relative luminance of an opaque colour.
double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  final light = math.max(a, b);
  final dark = math.min(a, b);
  return (light + 0.05) / (dark + 0.05);
}

TextStyle _styleOf(WidgetTester tester, String text) {
  final widget = tester.widget<Text>(find.text(text));
  return widget.style ?? const TextStyle();
}

void main() {
  final fact = EyeFacts.all.firstWhere((f) => factPhotos.containsKey(f.id));

  Future<void> pumpFact(
    WidgetTester tester, {
    required Brightness brightness,
  }) async {
    // Tall surface so the whole article is laid out: the disclaimer sits at
    // the end of a lazy ListView and would otherwise never be built.
    tester.view.physicalSize = const Size(800, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final theme = brightness == Brightness.light
        ? AppTheme.light()
        : AppTheme.dark();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: L10nScope(
          strings: Strings('sw'),
          child: FactScreen(fact: fact),
        ),
      ),
    );
    await tester.pump();
  }

  for (final brightness in Brightness.values) {
    final background = brightness == Brightness.light
        ? AppColors.page
        : AppColors.darkPage;
    final name = brightness == Brightness.light ? 'light' : 'dark';

    testWidgets('the medical disclaimer is readable ($name theme)', (
      tester,
    ) async {
      await pumpFact(tester, brightness: brightness);
      final text = Strings('sw').get('factDisclaimer');
      final style = _styleOf(tester, text);

      expect(style.fontSize, greaterThanOrEqualTo(14));
      expect(
        _contrast(style.color!, background),
        greaterThanOrEqualTo(4.5),
        reason: 'disclaimer must reach WCAG AA for body text',
      );
    });

    testWidgets('the photo credit is readable ($name theme)', (tester) async {
      await pumpFact(tester, brightness: brightness);
      final photo = factPhotos[fact.id]!;
      final text = Strings('sw').format('photoCredit', {
        'author': photo.author,
        'license': photo.license,
      });
      final style = _styleOf(tester, text);

      expect(style.fontSize, greaterThanOrEqualTo(14));
      expect(
        _contrast(style.color!, background),
        greaterThanOrEqualTo(4.5),
        reason: 'attribution must reach WCAG AA for body text',
      );
    });
  }
}
