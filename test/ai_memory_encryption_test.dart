import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asksam/models.dart';
import 'package:asksam/services/ai_memory.dart';
import 'package:asksam/services/local_cipher.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// In-memory keystore so encryption runs in a plain unit test.
class _MemoryKeystore extends FlutterSecureStorage {
  final Map<String, String> values = {};

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => values[key];
}

ChatMessage _user(String text) => ChatMessage(
  id: text.hashCode.toString(),
  role: 'user',
  text: text,
  createdAt: DateTime(2026, 12, 1),
);

String _suffix(String uid) =>
    base64Url.encode(utf8.encode(uid)).replaceAll('=', '');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalCipher cipher;
  late AiMemoryStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cipher = LocalCipher(storage: _MemoryKeystore());
    store = AiMemoryStore(cipher: cipher);
  });

  test('memory facts are stored encrypted, not as plain prefs', () async {
    final uid = 'user-1';
    await store.record(uid, [_user('Macho yanauma na yana kuwasha')]);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('ai_memory_v2_${_suffix(uid)}');

    expect(raw, isNotNull);
    expect(raw!.startsWith(LocalCipher.prefix), isTrue);
    expect(raw.contains('Macho yanauma'), isFalse);
    // The old plaintext list must not be written by the new code.
    expect(prefs.getStringList('ai_memory_${_suffix(uid)}'), isNull);

    expect(await store.loadFacts(uid), isNotEmpty);
  });

  test(
    'facts written by an older build are migrated to the encrypted key',
    () async {
      final uid = 'user-2';
      final legacyKey = 'ai_memory_${_suffix(uid)}';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(legacyKey, ['Nina miwani', 'Macho yanauma']);

      final facts = await store.loadFacts(uid);

      expect(facts, ['Nina miwani', 'Macho yanauma']);
      expect(prefs.getStringList(legacyKey), isNull);
      final migrated = prefs.getString('ai_memory_v2_${_suffix(uid)}');
      expect(migrated, isNotNull);
      expect(migrated!.startsWith(LocalCipher.prefix), isTrue);
    },
  );

  test('a corrupted memory blob reads as empty instead of crashing', () async {
    final uid = 'user-3';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'ai_memory_v2_${_suffix(uid)}',
      '${LocalCipher.prefix}not-base64!!',
    );

    expect(await store.loadFacts(uid), isEmpty);
  });

  test('clear removes both the encrypted and the legacy key', () async {
    final uid = 'user-4';
    final prefs = await SharedPreferences.getInstance();
    await store.record(uid, [_user('Macho yanauma')]);
    await prefs.setStringList('ai_memory_${_suffix(uid)}', ['old']);

    await store.clear(uid);

    expect(prefs.getString('ai_memory_v2_${_suffix(uid)}'), isNull);
    expect(prefs.getStringList('ai_memory_${_suffix(uid)}'), isNull);
    expect(await store.loadFacts(uid), isEmpty);
  });
}
