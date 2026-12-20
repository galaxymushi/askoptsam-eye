import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config.dart';
import '../eye/services/app_settings.dart';

/// Sends optional, consent-based signals to Firestore:
/// - feedback (thumbs up/down + optional reason), uid only
/// - one-question survey responses
/// - crash reports (only when the user agrees)
/// - anonymous daily usage counters (only when the user agrees)
/// - AI question/answer samples (only when the user agrees to share them)
///
/// Every call is best-effort and never blocks or breaks the UI.
class TelemetryService {
  TelemetryService._();

  static final TelemetryService instance = TelemetryService._();

  bool get _ready {
    if (!AppConfig.firebaseConfigured) return false;
    try {
      if (Firebase.apps.isEmpty) return false;
      return fb.FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  String? get _uid => fb.FirebaseAuth.instance.currentUser?.uid;

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  /// Thumbs up/down on an AI answer. The reason is optional and given only
  /// for thumbs down. Question/answer text is stored only when the user
  /// agreed to share AI samples.
  Future<void> sendFeedback({
    required String value,
    String? reason,
    String? sessionId,
    String? messageId,
    String? question,
    String? answer,
    String lang = 'sw',
  }) async {
    if (!_ready || (value != 'up' && value != 'down')) return;
    final uid = _uid!;
    try {
      await _db.collection('feedback').add({
        'uid': uid,
        'value': value,
        if (reason != null && reason.trim().isNotEmpty)
          'reason': _clip(reason.trim(), 300),
        if (sessionId != null) 'sessionId': sessionId,
        if (messageId != null) 'messageId': messageId,
        'lang': lang,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (AppSettings.instance.allowAiShare &&
          question != null &&
          question.trim().isNotEmpty &&
          answer != null &&
          answer.trim().isNotEmpty) {
        await _db.collection('ai_samples').add({
          'uid': uid,
          'shareAi': true,
          'value': value,
          'question': _clip(question.trim(), 1600),
          'answer': _clip(answer.trim(), 4000),
          'lang': lang,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (error) {
      debugPrint('Feedback send skipped: $error');
    }
  }

  /// One-question optional survey from Settings.
  Future<bool> sendSurvey({
    required int rating,
    String? comment,
    String lang = 'sw',
  }) async {
    if (!_ready) return false;
    final uid = _uid!;
    try {
      await _db.collection('survey_responses').add({
        'uid': uid,
        'rating': rating.clamp(1, 5),
        if (comment != null && comment.trim().isNotEmpty)
          'comment': _clip(comment.trim(), 500),
        'lang': lang,
        'version': '2.4.32',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (error) {
      debugPrint('Survey send skipped: $error');
      return false;
    }
  }

  /// Crash report. Sent only when the user allowed crash reports.
  Future<void> recordCrash(Object error, StackTrace? stack) async {
    if (!_ready || !AppSettings.instance.allowCrash) return;
    final uid = _uid!;
    try {
      await _db.collection('crash_reports').add({
        'uid': uid,
        'message': _clip(error.toString(), 500),
        'stack': _clip(stack?.toString() ?? '', 4000),
        'platform': defaultTargetPlatform.name,
        'appVersion': '2.4.32',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Crash report skipped: $e');
    }
  }

  /// Anonymous daily counter: one document per day (`usage/YYYY-MM-DD`).
  /// No user id, email or question text is written here.
  Future<void> logEvent(String name) async {
    if (!_ready || !AppSettings.instance.allowAnalytics) return;
    final safe = RegExp(r'^[a-zA-Z0-9_]{1,40}$').hasMatch(name) ? name : 'event';
    try {
      final now = DateTime.now().toUtc();
      final day =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await _db.collection('usage').doc(day).set({
        'day': day,
        'updatedAt': FieldValue.serverTimestamp(),
        'counts': {safe: FieldValue.increment(1)},
        'total': FieldValue.increment(1),
      }, SetOptions(merge: true));
    } catch (error) {
      debugPrint('Usage counter skipped: $error');
    }
  }

  /// Deletes everything this user sent to the telemetry collections
  /// (feedback, survey answers, crash reports, shared AI samples). Called
  /// when the account is deleted, before the auth account is removed.
  Future<void> deleteMyData(String uid) async {
    if (!AppConfig.firebaseConfigured) return;
    if (Firebase.apps.isEmpty) return;
    for (final name in const [
      'feedback',
      'survey_responses',
      'crash_reports',
      'ai_samples',
    ]) {
      try {
        final snap = await _db
            .collection(name)
            .where('uid', isEqualTo: uid)
            .get()
            .timeout(const Duration(seconds: 8));
        if (snap.docs.isEmpty) continue;
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit().timeout(const Duration(seconds: 8));
      } catch (error) {
        debugPrint('Delete $name for user skipped: $error');
      }
    }
  }

  static String _clip(String text, int max) =>
      text.length > max ? text.substring(0, max) : text;
}
