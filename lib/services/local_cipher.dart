import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypts the health-adjacent data AskOptSam keeps on the device: chat
/// history and the AI memory facts.
///
/// AES-256-GCM from `package:cryptography`, with a random key generated once
/// and kept in the platform keystore through `flutter_secure_storage` (Android:
/// EncryptedSharedPreferences / Keystore). Nothing leaves the phone.
///
/// Values are written as `v1:<base64(nonce | ciphertext | mac)>`. Anything
/// without that prefix is data written by an older build: it is returned
/// unchanged so existing users keep their chats, and it gets encrypted the
/// next time the store saves.
class LocalCipher {
  LocalCipher({FlutterSecureStorage? storage, String? keyOverride})
    : _storage = storage ?? const FlutterSecureStorage(),
      _keyOverride = keyOverride == null || keyOverride.isEmpty
          ? null
          : keyOverride;

  static final LocalCipher instance = LocalCipher();

  static const prefix = 'v1:';
  static const _keyStore = 'local_data_key_v1';
  static const _nonceLength = 12;
  static const _macLength = 16;

  final FlutterSecureStorage _storage;
  final String? _keyOverride;

  SecretKey? _cachedKey;
  bool _keyUnavailable = false;

  final AesGcm _algorithm = AesGcm.with256bits();

  /// True when encryption is active. False on platforms where the secure
  /// keystore is missing (for example the web build), where data is stored
  /// unencrypted rather than becoming unreadable.
  bool get available => !_keyUnavailable || _cachedKey != null;

  Future<SecretKey?> _key() async {
    if (_cachedKey != null) return _cachedKey;
    if (_keyUnavailable) return null;

    try {
      if (_keyOverride != null && _keyOverride.isNotEmpty) {
        return _cachedKey = SecretKey(base64Decode(_keyOverride));
      }
      final stored = await _storage.read(key: _keyStore);
      if (stored != null && stored.isNotEmpty) {
        return _cachedKey = SecretKey(base64Decode(stored));
      }
      final random = Random.secure();
      final bytes = List<int>.generate(32, (_) => random.nextInt(256));
      await _storage.write(key: _keyStore, value: base64Encode(bytes));
      return _cachedKey = SecretKey(bytes);
    } catch (error) {
      // No keystore (web, locked device, broken OEM build): fall back to
      // plain storage so the user never loses access to their own chats.
      debugPrint('Local data encryption unavailable: $error');
      _keyUnavailable = true;
      return null;
    }
  }

  Future<String> encrypt(String plaintext) async {
    final key = await _key();
    if (key == null) return plaintext;
    final nonce = _algorithm.newNonce();
    final box = await _algorithm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: nonce,
    );
    final payload = <int>[...box.nonce, ...box.cipherText, ...box.mac.bytes];
    return '$prefix${base64Encode(payload)}';
  }

  /// Decrypts a stored value. Legacy plaintext passes through unchanged.
  Future<String> decrypt(String stored) async {
    if (!stored.startsWith(prefix)) return stored;
    final key = await _key();
    if (key == null) {
      throw const LocalCipherException('key-unavailable');
    }
    try {
      final bytes = base64Decode(stored.substring(prefix.length));
      if (bytes.length <= _nonceLength + _macLength) {
        throw const LocalCipherException('corrupt');
      }
      final nonce = bytes.sublist(0, _nonceLength);
      final mac = bytes.sublist(bytes.length - _macLength);
      final cipherText = bytes.sublist(_nonceLength, bytes.length - _macLength);
      final clear = await _algorithm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return utf8.decode(clear);
    } on LocalCipherException {
      rethrow;
    } catch (error) {
      throw LocalCipherException('tampered: $error');
    }
  }

  /// Backwards-compatible read used by the stores: corrupted or undecryptable
  /// data reads as empty instead of crashing the app.
  Future<String?> tryDecrypt(String stored) async {
    try {
      return await decrypt(stored);
    } catch (error) {
      debugPrint('Could not decrypt local data: $error');
      return null;
    }
  }
}

class LocalCipherException implements Exception {
  const LocalCipherException(this.kind);
  final String kind;

  @override
  String toString() => 'LocalCipherException($kind)';
}
