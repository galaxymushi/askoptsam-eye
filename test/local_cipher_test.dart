import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:asksam/services/local_cipher.dart';

/// Stands in for the platform keystore so the cipher can be exercised in a
/// plain unit test (the real keystore is only available on a device).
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

/// Simulates a device with no usable keystore.
class _BrokenKeystore extends FlutterSecureStorage {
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
    throw Exception('keystore unavailable');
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
  }) async {
    throw Exception('keystore unavailable');
  }
}

void main() {
  test('encrypted values round-trip and carry the version prefix', () async {
    final cipher = LocalCipher(storage: _MemoryKeystore());
    const plain = 'Macho yanauma na yana kuwasha — 2026';

    final sealed = await cipher.encrypt(plain);

    expect(sealed.startsWith(LocalCipher.prefix), isTrue);
    expect(sealed.contains(plain), isFalse);
    expect(await cipher.decrypt(sealed), plain);
  });

  test('the same plaintext encrypts to a different value every time', () async {
    final cipher = LocalCipher(storage: _MemoryKeystore());

    final a = await cipher.encrypt('same text');
    final b = await cipher.encrypt('same text');

    expect(a, isNot(b));
    expect(await cipher.decrypt(a), 'same text');
    expect(await cipher.decrypt(b), 'same text');
  });

  test('the key is generated once and reused across instances', () async {
    final keystore = _MemoryKeystore();
    final first = LocalCipher(storage: keystore);
    final sealed = await first.encrypt('kumbukumbu');

    expect(keystore.values, hasLength(1));
    final key = base64Decode(keystore.values.values.single);
    expect(key.length, 32, reason: 'AES-256 needs a 32-byte key');

    // A fresh instance (which is what happens on every app start) reads the
    // same key and can still decrypt old data.
    final second = LocalCipher(storage: keystore);
    expect(await second.decrypt(sealed), 'kumbukumbu');
    expect(keystore.values, hasLength(1));
  });

  test('data written by an older build is returned unchanged', () async {
    final cipher = LocalCipher(storage: _MemoryKeystore());
    const legacy = '{"s1":{"id":"s1","title":"Eye pain"}}';

    expect(await cipher.decrypt(legacy), legacy);
    expect(await cipher.tryDecrypt(legacy), legacy);
  });

  test(
    'tampered ciphertext is rejected instead of decoding silently',
    () async {
      final cipher = LocalCipher(storage: _MemoryKeystore());
      final sealed = await cipher.encrypt('has glaucoma');

      final bytes = base64Decode(sealed.substring(LocalCipher.prefix.length));
      bytes[bytes.length - 1] ^= 0xFF; // flip a bit in the MAC
      final tampered = '${LocalCipher.prefix}${base64Encode(bytes)}';

      await expectLater(
        cipher.decrypt(tampered),
        throwsA(isA<LocalCipherException>()),
      );
      // Stores read through tryDecrypt, which must not crash the app.
      expect(await cipher.tryDecrypt(tampered), isNull);
    },
  );

  test('a ciphertext from another key is rejected', () async {
    final sealed = await LocalCipher(storage: _MemoryKeystore())
        .encrypt('private note');
    final other = LocalCipher(storage: _MemoryKeystore());

    await expectLater(
      other.decrypt(sealed),
      throwsA(isA<LocalCipherException>()),
    );
  });

  test('without a keystore data stays readable rather than corrupt', () async {
    final cipher = LocalCipher(storage: _BrokenKeystore());
    const plain = '{"s1":{"id":"s1"}}';

    // Stored as-is, so the user never loses their own chat history because a
    // keystore broke on one OEM build.
    expect(await cipher.encrypt(plain), plain);
    expect(await cipher.decrypt(plain), plain);
    expect(cipher.available, isFalse);
  });
}
