import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../content/eye_facts.dart';

/// Loads eye-information facts from a remote JSON manifest so the library
/// can be updated (facts added, replaced, or hidden) without rebuilding
/// and re-releasing the APK.
///
/// Manifest shape (see content/eye_facts_remote.json in this repo):
/// {
///   "hidden": ["bundled-fact-id", ...],
///   "facts": [
///     {"id": "...", "titleSw": "...", "titleEn": "...",
///      "bodySw": "...", "bodyEn": "...", "tipSw": "...", "tipEn": "...",
///      "imageUrl": "https://...", ...optional sections...}
///   ]
/// }
///
/// The last good manifest is cached on-device; on any network or parse
/// failure the cache (or the bundled facts) is used, so the library never
/// goes blank.
class RemoteFactsService {
  RemoteFactsService._();

  static const manifestUrl = String.fromEnvironment(
    'REMOTE_FACTS_URL',
    defaultValue: 'https://raw.githubusercontent.com/galaxymushi/askoptsam-eye/main/content/eye_facts_remote.json',
  );

  static const _cacheKey = 'remote_eye_facts_manifest_v1';
  static const _fetchedAtKey = 'remote_eye_facts_fetched_at_v1';
  static const _throttle = Duration(minutes: 30);

  /// Bundled facts merged with the remote manifest (cached copy first,
  /// fresh fetch unless throttled; [force] bypasses the throttle, e.g. on
  /// pull-to-refresh).
  static Future<List<EyeFact>> loadMerged({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedRaw = prefs.getString(_cacheKey);
    final fetchedAt = prefs.getInt(_fetchedAtKey) ?? 0;
    final freshEnough =
        DateTime.now().millisecondsSinceEpoch - fetchedAt <
        _throttle.inMilliseconds;

    if (!force && freshEnough && cachedRaw != null) {
      return mergeManifest(EyeFacts.all, _decode(cachedRaw));
    }

    try {
      final response = await http
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final manifest = _decode(response.body);
        if (manifest != null) {
          await prefs.setString(_cacheKey, response.body);
          await prefs.setInt(
            _fetchedAtKey,
            DateTime.now().millisecondsSinceEpoch,
          );
          return mergeManifest(EyeFacts.all, manifest);
        }
      }
    } catch (error) {
      debugPrint('Remote facts fetch failed, using cache/bundled: $error');
    }

    if (cachedRaw != null) {
      final manifest = _decode(cachedRaw);
      if (manifest != null) return mergeManifest(EyeFacts.all, manifest);
    }
    return EyeFacts.all;
  }

  static Map<String, dynamic>? _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic>
          ? decoded
          : Map<String, dynamic>.from(decoded as Map);
    } catch (_) {
      return null;
    }
  }

  /// Applies a manifest to the bundled facts: hidden ids are removed,
  /// remote facts replace bundled ones with the same id, and new remote
  /// facts are appended in manifest order. Invalid entries are skipped.
  static List<EyeFact> mergeManifest(
    List<EyeFact> bundled,
    Map<String, dynamic>? manifest,
  ) {
    if (manifest == null) return bundled;
    final hidden = ((manifest['hidden'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final result = bundled.where((f) => !hidden.contains(f.id)).toList();

    final remote = (manifest['facts'] as List?) ?? const [];
    for (final entry in remote) {
      if (entry is! Map) continue;
      final fact = parseFact(Map<String, dynamic>.from(entry));
      if (fact == null) continue;
      final index = result.indexWhere((f) => f.id == fact.id);
      if (index >= 0) {
        result[index] = fact;
      } else if (!hidden.contains(fact.id)) {
        result.add(fact);
      }
    }
    return result.isEmpty ? bundled : result;
  }

  /// Parses one manifest fact. Returns null when a required bilingual
  /// field is missing, so a bad upload can never blank the library.
  static EyeFact? parseFact(Map<String, dynamic> map) {
    String? text(String key) {
      final value = map[key];
      if (value is String && value.trim().isNotEmpty) return value;
      return null;
    }

    List<String>? texts(String key) {
      final value = map[key];
      if (value is List) {
        final items = value.map((e) => e.toString()).toList();
        return items.isEmpty ? null : items;
      }
      return null;
    }

    final id = text('id');
    final titleSw = text('titleSw');
    final titleEn = text('titleEn');
    final bodySw = text('bodySw');
    final bodyEn = text('bodyEn');
    final tipSw = text('tipSw');
    final tipEn = text('tipEn');
    if (id == null ||
        titleSw == null ||
        titleEn == null ||
        bodySw == null ||
        bodyEn == null ||
        tipSw == null ||
        tipEn == null) {
      return null;
    }

    final imageUrl = text('imageUrl');
    return EyeFact(
      id: id,
      art: _artFromName(map['art']?.toString()),
      titleSw: titleSw,
      titleEn: titleEn,
      bodySw: bodySw,
      bodyEn: bodyEn,
      tipSw: tipSw,
      tipEn: tipEn,
      whatIsItSw: text('whatIsItSw'),
      whatIsItEn: text('whatIsItEn'),
      causesSw: texts('causesSw'),
      causesEn: texts('causesEn'),
      explanationSw: text('explanationSw'),
      explanationEn: text('explanationEn'),
      symptomsSw: texts('symptomsSw'),
      symptomsEn: texts('symptomsEn'),
      avoidSw: texts('avoidSw'),
      avoidEn: texts('avoidEn'),
      actionsSw: texts('actionsSw'),
      actionsEn: texts('actionsEn'),
      whenToSeeDoctorSw: text('whenToSeeDoctorSw'),
      whenToSeeDoctorEn: text('whenToSeeDoctorEn'),
      imageUrl: (imageUrl != null && imageUrl.startsWith('http'))
          ? imageUrl
          : null,
    );
  }

  static FactArt _artFromName(String? name) {
    for (final art in FactArt.values) {
      if (art.name == name) return art;
    }
    return FactArt.eye;
  }
}
