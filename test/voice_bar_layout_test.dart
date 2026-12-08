import 'package:asksam/eye/services/app_settings.dart';
import 'package:asksam/eye/theme.dart';
import 'package:asksam/eye/widgets/accessible_scaffold.dart';
import 'package:asksam/eye/widgets/eye_ui.dart';
import 'package:asksam/l10n.dart';
import 'package:asksam/screens/eye_assistant_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _withBar({required double textScale}) {
  return MaterialApp(
    theme: AppTheme.build(AppThemeMode.daylight),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: L10nScope(
        strings: Strings('sw'),
        child: const Scaffold(
          body: SizedBox.shrink(),
          bottomNavigationBar: SpeechActivityBar(),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
  });

  testWidgets('the stop-speaking bar never covers the last list item',
      (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: L10nScope(
          strings: Strings('sw'),
          child: const EyeAssistantScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Scroll to the very end of the home list, where the voice note sits last.
    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 200));

    final bar = tester.getRect(find.byType(SpeechActivityBar));
    final note = tester.getRect(find.byType(BottomNote));

    expect(
      note.bottom,
      lessThanOrEqualTo(bar.top),
      reason: 'BottomNote $note must end above the bar $bar',
    );
  });

  testWidgets('the stop-speaking bar is visually separated from the content',
      (tester) async {
    await tester.pumpWidget(_withBar(textScale: 1.0));
    await tester.pump();

    final container = tester.widget<Container>(
      find.byKey(const Key('speech-activity-bar')),
    );
    final decoration = container.decoration! as BoxDecoration;
    final border = decoration.border! as Border;

    expect(border.top.width, greaterThan(0));
    expect(border.top.color.a, greaterThan(0));
    expect(decoration.boxShadow, isNotEmpty);
  });

  testWidgets('the stop-speaking bar grows with the 3.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_withBar(textScale: 3.0));
    await tester.pump();

    // No overflow, and the button itself gets taller than its 60px floor so
    // the wrapped label stays readable instead of being clipped.
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(OutlinedButton)).height,
      greaterThan(60),
    );
  });
}
