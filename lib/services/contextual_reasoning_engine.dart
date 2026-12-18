import 'package:flutter/foundation.dart';

import '../eye/services/camera_motion_tracker.dart';

/// Recognizes what the user is trying to accomplish across conversations.
enum UserGoal {
  clinicalConsultation,
  mobilityNavigation,
  documentReading,
  objectSearch,
  cameraInspection,
  generalAssistance,
}

/// Dynamic contextual model representing the current user situation,
/// physical environment, recent hazards, and conversation memory.
class SituationalModel {
  const SituationalModel({
    required this.goal,
    required this.isLowLight,
    required this.targetObject,
    required this.lastReportedHazard,
    required this.symptomsReported,
    required this.recentSceneSummary,
    required this.lastUpdated,
  });

  final UserGoal goal;
  final bool isLowLight;
  final String? targetObject;
  final String? lastReportedHazard;
  final List<String> symptomsReported;
  final String? recentSceneSummary;
  final DateTime lastUpdated;
}

/// Advanced Contextual Reasoning Engine for AskOptSam (JARVIS Mode).
/// Maintains long-term situational awareness across both voice, chat,
/// and camera vision, enabling proactive assistance and context retention.
class ContextualReasoningEngine extends ChangeNotifier {
  ContextualReasoningEngine._();

  static final ContextualReasoningEngine instance =
      ContextualReasoningEngine._();

  UserGoal _currentGoal = UserGoal.generalAssistance;
  bool _isLowLight = false;
  String? _targetObject;
  String? _lastReportedHazard;
  final List<String> _symptomsReported = [];
  final List<String> _recentKeyInsights = [];
  String? _recentSceneSummary;
  DateTime _lastUpdated = DateTime.now();

  SituationalModel get currentModel => SituationalModel(
    goal: _currentGoal,
    isLowLight: _isLowLight,
    targetObject: _targetObject,
    lastReportedHazard: _lastReportedHazard,
    symptomsReported: List.unmodifiable(_symptomsReported),
    recentSceneSummary: _recentSceneSummary,
    lastUpdated: _lastUpdated,
  );

  /// Ingests user input to deduce the user's primary goal.
  void updateFromUserInput(String input) {
    final lower = input.toLowerCase().trim();
    _lastUpdated = DateTime.now();

    // Check for camera movement inquiry
    if (CameraMotionTracker.instance.currentState.isMoving ||
        lower.contains('camera') ||
        lower.contains('kamera') ||
        lower.contains('movement') ||
        lower.contains('mwelekeo')) {
      _currentGoal = UserGoal.cameraInspection;
    }
    // Check for reading intent
    else if (lower.contains('read') ||
        lower.contains('soma') ||
        lower.contains('maandishi') ||
        lower.contains('label') ||
        lower.contains('kopo') ||
        lower.contains('dawa')) {
      _currentGoal = UserGoal.documentReading;
    }
    // Check for mobility / navigation intent
    else if (lower.contains('tembea') ||
        lower.contains('walk') ||
        lower.contains('navigate') ||
        lower.contains('njia') ||
        lower.contains('hatua') ||
        lower.contains('steps') ||
        lower.contains('elekea') ||
        lower.contains('mlango') ||
        lower.contains('kwenda') ||
        lower.contains('naenda')) {
      _currentGoal = UserGoal.mobilityNavigation;
    }
    // Check for object search intent
    else if (lower.contains('wapi') ||
        lower.contains('where is') ||
        lower.contains('tafuta') ||
        lower.contains('find') ||
        lower.contains('look for')) {
      _currentGoal = UserGoal.objectSearch;
      _extractTargetObject(input);
    }
    // Check for clinical / symptom inquiry
    else if (lower.contains('macho') ||
        lower.contains('eye') ||
        lower.contains('maumivu') ||
        lower.contains('pain') ||
        lower.contains('kuwasha') ||
        lower.contains('itch') ||
        lower.contains('blur') ||
        lower.contains('kutoa machozi') ||
        lower.contains('red eye')) {
      _currentGoal = UserGoal.clinicalConsultation;
      _recordSymptom(input);
    }

    notifyListeners();
  }

  void _recordSymptom(String text) {
    final lower = text.toLowerCase();
    final symptomMap = <String, List<String>>{
      'maumivu': [
        'maumivu',
        'pain',
        'yanauma',
        'inauma',
        'uma',
        'hurt',
        'aching',
      ],
      'kuwasha': ['kuwasha', 'washa', 'itching', 'itch'],
      'kutoa machozi': ['kutoa machozi', 'machozi', 'tearing', 'watery'],
      'ukungu': ['ukungu', 'blurry', 'blur', 'haoni vizuri', 'hafifu'],
      'wekundu': ['wekundu', 'redness', 'macho mekundu', 'red eye'],
      'kichwa': ['kichwa', 'headache'],
    };

    for (final entry in symptomMap.entries) {
      if (entry.value.any((kw) => lower.contains(kw))) {
        if (!_symptomsReported.contains(entry.key)) {
          _symptomsReported.add(entry.key);
        }
      }
    }
    if (_symptomsReported.length > 8) {
      _symptomsReported.removeAt(0);
    }
  }

  void _extractTargetObject(String text) {
    final clean = text.replaceAll(RegExp(r'[?!.,]'), '').trim();
    final words = clean.split(' ');
    if (words.length >= 2) {
      _targetObject = words.sublist(1).join(' ');
    }
  }

  /// Updates environmental visual state from camera analysis.
  void updateFromVisualObservation({
    required String sceneSummary,
    bool isLowLight = false,
    String? detectedHazard,
  }) {
    _recentSceneSummary = sceneSummary;
    _isLowLight = isLowLight;
    if (detectedHazard != null) {
      _lastReportedHazard = detectedHazard;
    }
    _lastUpdated = DateTime.now();
    notifyListeners();
  }

  /// Generates a proactive JARVIS-style recommendation based on
  /// situational analysis without requiring an explicit command.
  String? generateProactiveSuggestion({String lang = 'sw'}) {
    final isEn = lang.toLowerCase().startsWith('en');

    // 1. Proactive Hazard Warning
    if (_lastReportedHazard != null) {
      final hazard = _lastReportedHazard!;
      return isEn
          ? 'Attention: Hazard detected nearby ($hazard). Please pause or proceed with caution.'
          : 'Tahadhari: Kuna kizuizi kimetambuliwa mbele yako ($hazard). Tafadhali simama au tembea kwa uangalifu.';
    }

    // 2. Proactive Lighting Coaching
    if (_isLowLight) {
      return isEn
          ? 'The scene is quite dark. I have turned on the flashlight so I can see clearly for you.'
          : 'Mazingira yana giza. Nimewasha tochi ili niweze kukuona na kukuongoza vizuri.';
    }

    // 3. Proactive Clinical Guidance when symptoms compound
    if (_symptomsReported.contains('maumivu') &&
        _symptomsReported.contains('ukungu')) {
      return isEn
          ? 'Since you mentioned both eye pain and blurry vision, please avoid rubbing your eyes. Would you like me to connect you with Optsam Eye Care for clinical evaluation?'
          : 'Kwa kuwa umetaja maumivu pamoja na uoni hafifu, tafadhali usisugue macho yako. Je, ungependa nikuunganishe na kliniki ya Optsam Eye Care kwa uchunguzi wa daktari?';
    }

    // 4. Proactive Object Found
    if (_currentGoal == UserGoal.objectSearch &&
        _targetObject != null &&
        _recentSceneSummary != null &&
        _recentSceneSummary!.toLowerCase().contains(
          _targetObject!.toLowerCase(),
        )) {
      return isEn
          ? 'Good news: I spotted your $_targetObject in the current camera view.'
          : 'Habari njema: Nimeiona $_targetObject yako kwenye mwelekeo wa kamera ya sasa.';
    }

    return null;
  }

  /// Builds a compact system context block for Gemini to ground its replies
  /// in the live real-world physical context.
  String getSystemContextBlock(String lang) {
    final isEn = lang.toLowerCase().startsWith('en');
    final motion = CameraMotionTracker.instance.currentState.describe(
      lang: lang,
    );

    final buffer = StringBuffer();
    buffer.writeln('\n[JARVIS Real-Time Contextual Telemetry:');
    buffer.writeln('• User Current Objective: ${_currentGoal.name}');
    buffer.writeln('• Physical Camera Motion: $motion');
    if (_isLowLight) {
      buffer.writeln('• Environment Lighting: Low light / Dark (Torch active)');
    }
    if (_targetObject != null) {
      buffer.writeln('• User Search Target: $_targetObject');
    }
    if (_symptomsReported.isNotEmpty) {
      buffer.writeln('• Reported Symptoms: ${_symptomsReported.join(', ')}');
    }
    if (_recentSceneSummary != null) {
      buffer.writeln('• Recent Scene Snapshot: $_recentSceneSummary');
    }
    buffer.writeln(
      isEn
          ? 'Behavior Guidance: Be fast, intelligent, and proactive like JARVIS. Prioritize safety, direct answers, and concise clinical clarity without robotic fluff.]'
          : 'Mwongozo wa Utendaji: Kuwa mahiri, mwenye kasi na mwenye kutoa majibu ya moja kwa moja kama JARVIS. Tanguliza usalama, majibu mafupi na sahihi bila maneno marefu yasiyo na lazima.]',
    );

    return buffer.toString();
  }

  /// Clears situational state when session resets.
  void reset() {
    _currentGoal = UserGoal.generalAssistance;
    _isLowLight = false;
    _targetObject = null;
    _lastReportedHazard = null;
    _symptomsReported.clear();
    _recentKeyInsights.clear();
    _recentSceneSummary = null;
    _lastUpdated = DateTime.now();
    notifyListeners();
  }
}
