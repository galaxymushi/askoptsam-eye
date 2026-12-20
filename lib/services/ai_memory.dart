import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models.dart';
import 'local_cipher.dart';

/// Long-term AI memory: small, user-visible facts learned from past chats
/// (symptoms reported, glasses, related conditions...) that are injected
/// into the system prompt of new conversations, ChatGPT-style.
///
/// Facts are extracted deterministically from the user's own messages,
/// stored per account on-device, and can be turned off or cleared at any
/// time from the AI settings sheet in the chat screen. The stored blob is
/// encrypted with [LocalCipher], because a memory fact ("has glaucoma") is
/// health information.
class AiMemoryStore {
  AiMemoryStore({LocalCipher? cipher})
    : _cipher = cipher ?? LocalCipher.instance;

  static final AiMemoryStore instance = AiMemoryStore();

  static const int maxFacts = 40;

  /// One cloud memory document per AI: users/{uid}/ai_memory/{aiId}.
  static const aiIds = ['askoptsam', 'aeye', 'voice'];

  final LocalCipher _cipher;

  bool get _cloudReady {
    if (!AppConfig.firebaseConfigured) return false;
    try {
      if (Firebase.apps.isEmpty) return false;
      return fb.FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  CollectionReference<Map<String, dynamic>> _cloudMemory(
    String uid,
    String aiId,
  ) => FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('ai_memory');

  Future<void> _syncCloud(String uid, String aiId, List<String> facts) async {
    if (!_cloudReady) return;
    try {
      await _cloudMemory(uid, aiId).doc(aiId).set({
        'ai': aiId,
        'facts': facts,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 6));
    } catch (error) {
      debugPrint('AI memory cloud sync skipped: $error');
    }
  }

  String _suffix(String uid) =>
      base64Url.encode(utf8.encode(uid)).replaceAll('=', '');

  /// Encrypted store (current).
  String _key(String uid) => 'ai_memory_v2_${_suffix(uid)}';

  /// Plain string-list store written by older builds, migrated on read.
  String _legacyKey(String uid) => 'ai_memory_${_suffix(uid)}';

  Future<List<String>> loadFacts(String uid, {String aiId = 'askoptsam'}) async {
    final prefs = await SharedPreferences.getInstance();
    var facts = <String>[];
    final raw = prefs.getString(_key(uid));
    if (raw != null && raw.isNotEmpty) {
      final clear = await _cipher.tryDecrypt(raw);
      if (clear != null) {
        try {
          final decoded = jsonDecode(clear);
          if (decoded is List) {
            facts = decoded.map((e) => e.toString()).toList();
          }
        } catch (_) {}
      }
    } else {
      final legacy = prefs.getStringList(_legacyKey(uid));
      if (legacy != null && legacy.isNotEmpty) {
        await prefs.setString(
          _key(uid),
          await _cipher.encrypt(jsonEncode(legacy)),
        );
        await prefs.remove(_legacyKey(uid));
        facts = legacy;
      }
    }

    // Pull the server-side copy for this AI and merge it with local facts.
    if (_cloudReady) {
      try {
        final snap = await _cloudMemory(uid, aiId)
            .doc(aiId)
            .get()
            .timeout(const Duration(seconds: 6));
        final cloud = snap.data()?['facts'];
        if (cloud is List && cloud.isNotEmpty) {
          final merged = [...facts];
          for (final item in cloud) {
            final fact = item.toString();
            if (fact.isNotEmpty && !merged.contains(fact)) merged.add(fact);
          }
          if (merged.length != facts.length) {
            facts = merged;
            await prefs.setString(
              _key(uid),
              await _cipher.encrypt(jsonEncode(facts)),
            );
          }
        }
      } catch (error) {
        debugPrint('AI memory cloud load skipped: $error');
      }
    }
    return facts;
  }

  /// Merges facts mentioned in [messages] into the stored memory.
  /// Returns the full stored fact list afterwards.
  Future<List<String>> record(
    String uid,
    List<ChatMessage> messages, {
    String aiId = 'askoptsam',
  }) async {
    final existing = await loadFacts(uid);
    final merged = [...existing];
    for (final fact in extractFacts(messages)) {
      if (!merged.contains(fact)) merged.add(fact);
    }
    final trimmed = merged.length > maxFacts
        ? merged.sublist(merged.length - maxFacts)
        : merged;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(uid),
      await _cipher.encrypt(jsonEncode(trimmed)),
    );
    await _syncCloud(uid, aiId, trimmed);
    return trimmed;
  }

  Future<void> clear(String uid, {String? aiId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(uid));
    await prefs.remove(_legacyKey(uid));
    if (!_cloudReady) return;
    final ids = aiId == null ? aiIds : [aiId];
    for (final id in ids) {
      try {
        await _cloudMemory(
          uid,
          id,
        ).doc(id).delete().timeout(const Duration(seconds: 6));
      } catch (error) {
        debugPrint('AI memory cloud delete skipped: $error');
      }
    }
  }

  /// Keyword rules: canonical fact key -> (English label, Kiswahili label,
  /// trigger words in either language).
  static const _rules = <String, (String, String, List<String>)>{
    'eye_pain': (
      'has reported eye pain',
      'ameliripoti maumivu ya macho',
      ['maumivu', 'yanauma', 'inauma', 'eye pain', 'aching', 'hurt'],
    ),
    'itching': (
      'has reported itching in the eyes',
      'ameliripoti kuwasha kwa macho',
      ['kuwasha', 'washa', 'itching', 'itchy'],
    ),
    'blurry_vision': (
      'has reported blurry vision',
      'ameliripoti kuona ukungu',
      ['ukungu', 'blurry', 'blurred', 'haoni vizuri', 'hafifu', 'hazy'],
    ),
    'watering_eyes': (
      'has reported watery eyes',
      'ameliripoti macho kutoa machozi',
      ['kutoa machozi', 'machozi', 'tearing', 'watery eyes'],
    ),
    'redness': (
      'has reported redness in the eyes',
      'ameliripoti macho mekundu',
      ['wekundu', 'red eye', 'bloodshot', 'macho mekundu'],
    ),
    'dry_eyes': (
      'has reported dry eyes',
      'ameliripoti macho makavu',
      ['makavu', 'kukauka', 'dry eyes', 'gritty', 'mchanga machoni'],
    ),
    'tired_eyes': (
      'has reported tired or strained eyes',
      'ameliripoti macho kuchoka',
      ['macho kuchoka', 'yanauchoka', 'tired eyes', 'eye strain', 'machoka'],
    ),
    'headache': (
      'has reported headaches together with eye discomfort',
      'ameliripoti maumivu ya kichwa pamoja na usumbufu wa macho',
      ['kichwa', 'headache'],
    ),
    'wears_glasses': (
      'wears glasses',
      'anavaa miwani',
      ['miwani', 'glasi', 'glasses', 'spectacles'],
    ),
    'screen_strain': (
      'spends long hours on screens',
      'anatumia muda mrefu kwenye skrini',
      ['skrini', 'screen', 'kompyuta', 'computer'],
    ),
    'child_eye_health': (
      "has asked about their child's eye health",
      'ameuliza kuhusu afya ya macho ya mtoto wake',
      ['mtoto wangu', 'my child', 'mtoto wa'],
    ),
    'diabetes': (
      'has mentioned diabetes',
      'ametaja kisukari',
      ['kisukari', 'diabetes'],
    ),
    'blood_pressure': (
      'has mentioned blood pressure',
      'ametaja shinikizo la damu',
      ['shinikizo', 'blood pressure', 'hypertension'],
    ),
  };

  /// Extracts memory facts from the user's own messages only.
  static List<String> extractFacts(List<ChatMessage> messages) {
    final facts = <String>[];
    for (final message in messages) {
      if (!message.isUser) continue;
      final text = message.text.toLowerCase();
      if (text.trim().isEmpty) continue;
      for (final entry in _rules.entries) {
        if (facts.contains(entry.key)) continue;
        if (entry.value.$3.any(text.contains)) facts.add(entry.key);
      }
    }
    return facts;
  }

  /// Prompt block describing the remembered facts, or '' when there is
  /// nothing remembered yet.
  static String contextBlock(List<String> facts, String lang) {
    if (facts.isEmpty) return '';
    final isEn = lang.toLowerCase().startsWith('en');
    final lines = facts
        .map((fact) {
          final rule = _rules[fact];
          if (rule == null) return null;
          return '- ${isEn ? rule.$1 : rule.$2}';
        })
        .whereType<String>()
        .join('\n');
    if (lines.isEmpty) return '';
    return isEn
        ? '\n[Long-term memory about this user, learned from past chats. '
              'Use it only where relevant and never mention it as a list:\n'
              '$lines\n]'
        : '\n[Kumbukumbu ya muda mrefu kuhusu mtumiaji huyu, '
              'iliyojifunzwa kwenye mazungumzo yaliyopita. '
              'Tumia tu pale inapofaa na usiitaje kama orodha:\n'
              '$lines\n]';
  }
}
