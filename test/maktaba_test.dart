import 'dart:io';

import 'package:asksam/content/eye_facts.dart';
import 'package:asksam/content/eye_facts_extra.dart';
import 'package:asksam/content/fact_photos.dart';
import 'package:asksam/widgets/fact_slideshow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _slideshow({required bool reduceMotion, required Duration interval}) {
  return MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: child!,
    ),
    home: Scaffold(
      body: SizedBox(
        height: 300,
        child: FactSlideshow(
          facts: EyeFactsExtra.all.take(3).toList(),
          interval: interval,
          itemBuilder: (context, fact) => Center(child: Text(fact.id)),
        ),
      ),
    ),
  );
}

void main() {
  test('the library holds 30 facts with unique ids', () {
    final ids = EyeFacts.all.map((f) => f.id).toList();
    expect(ids, hasLength(30));
    expect(ids.toSet(), hasLength(30));
  });

  test('every new fact owns a photo whose asset is on disk', () {
    for (final fact in EyeFactsExtra.all) {
      final photo = photoFor(fact);
      expect(photo, isNotNull, reason: '${fact.id} has no photo');
      expect(
        File(photo!.asset).existsSync(),
        isTrue,
        reason: '${fact.id} points at a missing asset ${photo.asset}',
      );
      expect(photo.author.trim(), isNotEmpty);
      expect(photo.license.trim(), isNotEmpty);
      expect(photo.sourceUrl, startsWith('https://commons.wikimedia.org/'));
    }
  });

  test('the daily fact moves one by one through the whole library', () {
    final start = DateTime.utc(2026, 1, 1);
    final cycle = [
      for (var day = 0; day < EyeFacts.all.length; day++)
        EyeFacts.forDay(start.add(Duration(days: day))).id,
    ];
    expect(cycle.toSet(), hasLength(EyeFacts.all.length));
    // And the next day starts the cycle again, in the same order.
    expect(
      EyeFacts.forDay(start.add(Duration(days: EyeFacts.all.length))).id,
      cycle.first,
    );
  });

  testWidgets('the slideshow moves to the next fact on its own', (
    tester,
  ) async {
    await tester.pumpWidget(
      _slideshow(reduceMotion: false, interval: const Duration(seconds: 5)),
    );
    expect(find.text(EyeFactsExtra.all[0].id), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text(EyeFactsExtra.all[1].id), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('the slideshow stays still when motion is reduced', (
    tester,
  ) async {
    await tester.pumpWidget(
      _slideshow(reduceMotion: true, interval: const Duration(seconds: 5)),
    );
    await tester.pump(const Duration(seconds: 30));

    expect(find.text(EyeFactsExtra.all[0].id), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
  });
}
