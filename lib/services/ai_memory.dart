import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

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

  final LocalCipher _cipher;

  String _suffix(String uid) =>
      base64Url.encode(utf8.encode(uid)).replaceAll('=', '');

  /// Encrypted store (current).
  String _key(String uid) => 'ai_memory_v2_${_suffix(uid)}';

  /// Plain string-list store written by older builds, migrated on read.
  String _legacyKey(String uid) => 'ai_memory_${_suffix(uid)}';

  Future<List<String>> loadFacts(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(uid));
    if (raw != null && raw.isNotEmpty) {
      final clear = await _cipher.tryDecrypt(raw);
      if (clear == null) return const [];
      try {
        final decoded = jsonDecode(clear);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {
        return const [];
      }
      return const [];
    }

    final legacy = prefs.getStringList(_legacyKey(uid));
    if (legacy != null && legacy.isNotEmpty) {
      await prefs.setString(
        _key(uid),
        await _cipher.encrypt(jsonEncode(legacy)),
      );
      await prefs.remove(_legacyKey(uid));
      return legacy;
    }
    return const [];
  }

  /// Merges facts mentioned in [messages] into the stored memory.
  /// Returns the full stored fact list afterwards.
  Future<List<String>> record(String uid, List<ChatMessage> messages) async {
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
    return trimmed;
  }

  Future<void> clear(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(uid));
    await prefs.remove(_legacyKey(uid));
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
