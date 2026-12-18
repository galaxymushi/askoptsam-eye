import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asksam/models.dart';
import 'package:asksam/services/ai_memory.dart';

ChatMessage _user(String text) => ChatMessage(
  id: text.hashCode.toString(),
  role: 'user',
  text: text,
  createdAt: DateTime(2026, 11, 1),
);

ChatMessage _assistant(String text) => ChatMessage(
  id: 'a$text'.hashCode.toString(),
  role: 'assistant',
  text: text,
  createdAt: DateTime(2026, 11, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('extracts facts from user messages in both languages', () {
    final facts = AiMemoryStore.extractFacts([
      _user('Macho yangu yanauma na yana kuwasha sana'),
      _assistant('Usisugue macho yako na navaa miwani'),
      _user('I wear glasses and my eyes are blurry in the evening'),
    ]);

    expect(facts, containsAll(['eye_pain', 'itching', 'wears_glasses']));
    expect(facts, contains('blurry_vision'));
    // Facts mentioned only by the assistant are not learned.
    expect(facts, hasLength(4));
  });

  test('record persists, deduplicates and clears per user', () async {
    final store = AiMemoryStore.instance;

    await store.record('u1', [_user('Macho makavu na yanatoa machozi')]);
    final facts = await store.record('u1', [
      _user('Macho makavu bado, mtoto wangu pia ana shida kama hiyo'),
    ]);

    expect(
      facts,
      containsAll(['dry_eyes', 'watering_eyes', 'child_eye_health']),
    );
    expect(await store.loadFacts('other-user'), isEmpty);

    await store.clear('u1');
    expect(await store.loadFacts('u1'), isEmpty);
  });

  test('context block is localized and empty when nothing is remembered', () {
    expect(AiMemoryStore.contextBlock(const [], 'sw'), '');

    final sw = AiMemoryStore.contextBlock(['eye_pain'], 'sw');
    expect(sw, contains('maumivu ya macho'));

    final en = AiMemoryStore.contextBlock(['eye_pain'], 'en');
    expect(en, contains('eye pain'));
  });
}
