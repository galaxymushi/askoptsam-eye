import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models.dart';
import '../utils/validators.dart';

class AuthException implements Exception {
  const AuthException(this.code);
  final String code;

  @override
  String toString() => code;
}

abstract class AuthService {
  bool get isCloud;

  Future<AppUser?> restore();
  Future<AppUser> signIn(String email, String password);
  Future<AppUser> signUp(String name, String email, String password);
  Future<void> sendReset(String email);
  Future<void> resetLocalPassword(String email, String newPassword);
  Future<void> changePassword(String currentPassword, String newPassword);
  Future<void> updateName(String name);
  Future<void> signOut();

  /// Permanently deletes the signed-in account. Google Play requires this to
  /// be reachable inside the app for any app with accounts, and the caller is
  /// responsible for wiping the account's local data first.
  Future<void> deleteAccount({String? password});
}

Future<AuthService> createAuthService() async {
  if (AppConfig.firebaseConfigured) {
    try {
      return FirebaseAuthService(fallback: LocalAuthService());
    } catch (error) {
      debugPrint('Cloud sign-in unavailable, using on-device accounts: $error');
    }
  }
  return LocalAuthService();
}

/// On-device accounts used when offline or when no Firebase project is configured.
/// Passwords are salted and hashed; nothing leaves the phone.
class LocalAuthService implements AuthService {
  static const _accountsKey = 'local_accounts';
  static const _sessionKey = 'local_session';

  final Map<String, Map<String, String>> _accounts = {};
  AppUser? _user;
  bool _loaded = false;

  @override
  bool get isCloud => false;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_accountsKey);
    if (raw != null) {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      decoded.forEach((email, value) {
        _accounts[email] = Map<String, String>.from(value as Map);
      });
    }
    final session = prefs.getString(_sessionKey);
    if (session != null && _accounts.containsKey(session)) {
      _user = _userFrom(session);
    }
    _loaded = true;
  }

  AppUser _userFrom(String email) {
    final record = _accounts[email]!;
    return AppUser(uid: email, email: email, name: record['name'] ?? '');
  }

  String _hash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt:$password')).toString();

  String _salt() {
    final rand = Random.secure();
    return base64Url.encode(List.generate(16, (_) => rand.nextInt(256)));
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accountsKey, jsonEncode(_accounts));
    if (_user == null) {
      await prefs.remove(_sessionKey);
    } else {
      await prefs.setString(_sessionKey, _user!.email);
    }
  }

  /// Mirrors a verified cloud login locally so the account also works offline.
  Future<void> cacheVerifiedAccount({
    required String name,
    required String email,
    required String password,
  }) async {
    await _ensureLoaded();
    final key = email.trim().toLowerCase();
    final salt = _salt();
    final existingName = _accounts[key]?['name'] ?? '';
    _accounts[key] = {
      'name': name.trim().isNotEmpty ? name.trim() : existingName,
      'salt': salt,
      'password': _hash(password, salt),
    };
    _user = _userFrom(key);
    await _persist();
  }

  @override
  Future<AppUser?> restore() async {
    await _ensureLoaded();
    return _user;
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    await _ensureLoaded();
    final key = email.trim().toLowerCase();
    final record = _accounts[key];
    if (record == null) throw const AuthException('user-not-found');
    if (_hash(password, record['salt']!) != record['password']) {
      throw const AuthException('wrong-password');
    }
    _user = _userFrom(key);
    await _persist();
    return _user!;
  }

  @override
  Future<AppUser> signUp(String name, String email, String password) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    if (!isStrongPassword(password)) {
      throw const AuthException('weak-password');
    }
    await _ensureLoaded();
    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) throw const AuthException('email-in-use');
    final salt = _salt();
    _accounts[key] = {
      'name': name.trim(),
      'salt': salt,
      'password': _hash(password, salt),
    };
    _user = _userFrom(key);
    await _persist();
    return _user!;
  }

  @override
  Future<void> sendReset(String email) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    await _ensureLoaded();
    if (!_accounts.containsKey(email.trim().toLowerCase())) {
      throw const AuthException('user-not-found');
    }
  }

  @override
  Future<void> resetLocalPassword(String email, String newPassword) async {
    if (!isStrongPassword(newPassword)) {
      throw const AuthException('weak-password');
    }
    await _ensureLoaded();
    final key = email.trim().toLowerCase();
    final record = _accounts[key];
    if (record == null) {
      throw const AuthException('user-not-found');
    }
    final salt = _salt();
    record['salt'] = salt;
    record['password'] = _hash(newPassword, salt);
    await _persist();
  }

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    if (!isStrongPassword(newPassword)) {
      throw const AuthException('weak-password');
    }
    await _ensureLoaded();
    final user = _user;
    if (user == null) throw const AuthException('user-not-found');
    final record = _accounts[user.email];
    if (record == null) throw const AuthException('user-not-found');
    if (_hash(currentPassword, record['salt']!) != record['password']) {
      throw const AuthException('wrong-password');
    }
    final salt = _salt();
    record['salt'] = salt;
    record['password'] = _hash(newPassword, salt);
    await _persist();
  }

  @override
  Future<void> updateName(String name) async {
    await _ensureLoaded();
    final user = _user;
    if (user == null) return;
    if (_accounts.containsKey(user.email)) {
      _accounts[user.email]!['name'] = name.trim();
    }
    _user = user.copyWith(name: name.trim());
    await _persist();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    await _persist();
  }

  @override
  Future<void> deleteAccount({String? password}) async {
    await _ensureLoaded();
    final user = _user;
    if (user == null) return;
    _accounts.remove(user.email);
    _user = null;
    await _persist();
  }
}

/// Firebase Authentication service storing only accounts, usernames
/// (`displayName`), and passwords in Firebase Auth, with local caching for
/// instant offline access.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({LocalAuthService? fallback})
    : _fallback = fallback ?? LocalAuthService();

  final fb.FirebaseAuth _auth = fb.FirebaseAuth.instance;
  final LocalAuthService _fallback;
  AppUser? _user;

  @override
  bool get isCloud => true;

  @override
  Future<AppUser?> restore() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    try {
      await user.reload();
    } catch (_) {}
    final refreshed = _auth.currentUser ?? user;
    final name = refreshed.displayName ?? '';
    return _user = AppUser(
      uid: refreshed.uid,
      email: refreshed.email ?? '',
      name: name,
    );
  }

  @override
  Future<AppUser> signIn(String email, String password) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      final name = user.displayName ?? '';
      await _fallback.cacheVerifiedAccount(
        name: name,
        email: user.email ?? email.trim(),
        password: password,
      );
      return _user = AppUser(
        uid: user.uid,
        email: user.email ?? email.trim(),
        name: name,
      );
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'network-request-failed') {
        return _fallback.signIn(email, password);
      }
      if (e.code == 'invalid-credential') {
        throw const AuthException('wrong-password');
      }
      throw AuthException(e.code);
    }
  }

  @override
  Future<AppUser> signUp(String name, String email, String password) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    if (!isStrongPassword(password)) {
      throw const AuthException('weak-password');
    }
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(name.trim());
      await _saveProfile(user.uid, name.trim());
      await _fallback.cacheVerifiedAccount(
        name: name.trim(),
        email: user.email ?? email.trim(),
        password: password,
      );
      return _user = AppUser(
        uid: user.uid,
        email: user.email ?? email.trim(),
        name: name.trim(),
      );
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'network-request-failed') {
        return _fallback.signUp(name, email, password);
      }
      throw AuthException(e.code);
    }
  }

  @override
  Future<void> sendReset(String email) async {
    if (!isValidEmail(email)) throw const AuthException('invalid-email');
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on fb.FirebaseAuthException catch (e) {
      throw AuthException(e.code);
    }
  }

  @override
  Future<void> resetLocalPassword(String email, String newPassword) =>
      _fallback.resetLocalPassword(email, newPassword);

  @override
  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    if (!isStrongPassword(newPassword)) {
      throw const AuthException('weak-password');
    }
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      await _fallback.changePassword(currentPassword, newPassword);
      return;
    }
    try {
      final cred = fb.EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
      await _fallback.cacheVerifiedAccount(
        name: user.displayName ?? '',
        email: user.email!,
        password: newPassword,
      );
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'invalid-credential') {
        throw const AuthException('wrong-password');
      }
      throw AuthException(e.code);
    }
  }

  @override
  Future<void> updateName(String name) async {
    final user = _auth.currentUser;
    if (user != null) {
      await user.updateDisplayName(name.trim());
      await _saveProfile(user.uid, name.trim());
    }
    await _fallback.updateName(name);
    _user = _user?.copyWith(name: name.trim());
  }

  Future<void> _saveProfile(String uid, String name) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'name': name,
        'updatedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Profile cloud sync skipped: $e');
    }
  }

  @override
  Future<void> signOut() async {
    _user = null;
    await _fallback.signOut();
    try {
      await _auth.signOut();
    } catch (_) {}
  }

  @override
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      await _fallback.deleteAccount();
      _user = null;
      return;
    }
    try {
      // Firebase requires a fresh sign-in before deletion; ask for the
      // password rather than silently failing on older sessions.
      if (password != null && password.isNotEmpty) {
        final cred = fb.EmailAuthProvider.credential(
          email: email,
          password: password,
        );
        await user.reauthenticateWithCredential(cred);
      }
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .delete();
      } catch (error) {
        debugPrint('Cloud profile delete skipped: $error');
      }
      await user.delete();
      await _fallback.deleteAccount();
      _user = null;
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        throw const AuthException('requires-recent-login');
      }
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AuthException('wrong-password');
      }
      throw AuthException(e.code);
    }
  }
}
