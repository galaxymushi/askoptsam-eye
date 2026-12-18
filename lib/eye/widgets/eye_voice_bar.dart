import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../l10n/strings.dart';
import '../services/app_settings.dart';
import '../services/speech_service.dart';

enum EyeVoiceIntentType {
  describe,
  read,
  ask,
  findObject,
  torchOn,
  torchOff,
  torchToggle,
  autoOn,
  autoOff,
  autoToggle,
  repeat,
  faster,
  slower,
  stopSpeaking,
  goHome,
  visualQuestion,
}

class EyeVoiceIntent {
  const EyeVoiceIntent(this.type, {this.argument});

  final EyeVoiceIntentType type;
  final String? argument;
}

/// Parses spoken Kiswahili or English commands inside the aEye screens so blind
/// users can control every feature without touching small UI buttons.
EyeVoiceIntent parseEyeVoiceCommand(String raw) {
  final cleaned = raw.trim();
  final norm = cleaned
      .toLowerCase()
      .replaceAll(RegExp(r'[^\w\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  if (norm.isEmpty) {
    return const EyeVoiceIntent(EyeVoiceIntentType.describe);
  }

  // Stop speaking
  if (const [
    'nyamaza',
    'simama',
    'acha',
    'tuliza',
    'stop',
    'quiet',
    'silence',
  ].any((w) => norm == w || norm.startsWith('$w '))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.stopSpeaking);
  }

  // Go home / back (whole-word check so "rudia" doesn't match "rudi")
  if (const [
    'nyumbani',
    'rudi',
    'rudi nyumbani',
    'toka',
    'home',
    'back',
    'go back',
    'go home',
  ].any(
    (w) =>
        norm == w ||
        norm.startsWith('$w ') ||
        norm.endsWith(' $w') ||
        norm.contains(' $w '),
  )) {
    return const EyeVoiceIntent(EyeVoiceIntentType.goHome);
  }

  // Torch controls
  if (const [
    'washa tochi',
    'washa mwanga',
    'fungua tochi',
    'turn on flashlight',
    'turn on torch',
    'flashlight on',
    'torch on',
    'light on',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.torchOn);
  }
  if (const [
    'zima tochi',
    'zima mwanga',
    'funga tochi',
    'turn off flashlight',
    'turn off torch',
    'flashlight off',
    'torch off',
    'light off',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.torchOff);
  }
  if (norm == 'tochi' ||
      norm == 'mwanga' ||
      norm == 'flashlight' ||
      norm == 'torch') {
    return const EyeVoiceIntent(EyeVoiceIntentType.torchToggle);
  }

  // Auto-describe controls
  if (const [
    'anza moja kwa moja',
    'washa moja kwa moja',
    'anza auto',
    'auto on',
    'start auto',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.autoOn);
  }
  if (const [
    'simamisha moja kwa moja',
    'zima moja kwa moja',
    'acha auto',
    'auto off',
    'stop auto',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.autoOff);
  }
  if (norm == 'auto' || norm == 'moja kwa moja') {
    return const EyeVoiceIntent(EyeVoiceIntentType.autoToggle);
  }

  // Speech rate controls
  if (const [
    'ongeza kasi',
    'sema haraka',
    'harakisha',
    'haraka',
    'faster',
    'speed up',
    'increase speed',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.faster);
  }
  if (const [
    'punguza kasi',
    'sema polepole',
    'polepole',
    'slower',
    'slow down',
    'decrease speed',
  ].any((w) => norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.slower);
  }

  // Repeat
  if (const [
    'rudia',
    'sema tena',
    'sikiliza tena',
    'repeat',
    'say again',
    'listen again',
  ].any((w) => norm == w || norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.repeat);
  }

  // Find object
  final findMatch = RegExp(
    r'^(?:tafuta|nitafutie|angalia\s+wapi|find|locate|look\s+for)\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(cleaned);
  if (findMatch != null) {
    final target = findMatch.group(1)?.trim();
    if (target != null && target.isNotEmpty) {
      return EyeVoiceIntent(EyeVoiceIntentType.findObject, argument: target);
    }
  }

  // Read text
  if (const [
    'soma',
    'soma maandishi',
    'nisomee',
    'read',
    'read text',
  ].any((w) => norm == w || norm.startsWith('$w '))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.read);
  }

  // Ask
  if (const [
    'uliza',
    'uliza swali',
    'nina swali',
    'ask',
    'ask question',
  ].any((w) => norm == w)) {
    return const EyeVoiceIntent(EyeVoiceIntentType.ask);
  }

  // Describe
  if (const [
    'elezea',
    'elezea tena',
    'elezea mazingira',
    'mbele',
    'describe',
    'describe again',
    'what is ahead',
    'what is in front',
  ].any((w) => norm == w || norm.contains(w))) {
    return const EyeVoiceIntent(EyeVoiceIntentType.describe);
  }

  return EyeVoiceIntent(EyeVoiceIntentType.visualQuestion, argument: cleaned);
}

/// Large, accessible voice-command button for blind and low-vision users inside
/// the aEye camera screens so they can trigger any action hands-free.
class EyeVoiceCommandBar extends StatefulWidget {
  const EyeVoiceCommandBar({super.key, required this.onIntent});

  final Future<void> Function(EyeVoiceIntent intent) onIntent;

  @override
  State<EyeVoiceCommandBar> createState() => _EyeVoiceCommandBarState();
}

class _EyeVoiceCommandBarState extends State<EyeVoiceCommandBar> {
  final SpeechToText _speech = SpeechToText();
  bool _ready = false;
  bool _listening = false;
  String _heard = '';
  Timer? _commitTimer;

  @override
  void dispose() {
    _commitTimer?.cancel();
    _speech.stop();
    super.dispose();
  }

  Future<void> _toggle() async {
    final s = S.of(context);
    if (_listening) {
      _commitTimer?.cancel();
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      if (_heard.trim().isNotEmpty) {
        await _dispatch(_heard.trim());
      }
      return;
    }

    await SpeechService.instance.stop();
    HapticFeedback.mediumImpact();

    if (!_ready) {
      try {
        _ready = await _speech.initialize(
          onStatus: (status) {
            if (!mounted) return;
            if (status == 'done' || status == 'notListening') {
              setState(() => _listening = false);
            }
          },
          onError: (_) {
            if (mounted) setState(() => _listening = false);
          },
        );
      } catch (_) {
        _ready = false;
      }
    }

    if (!_ready) {
      if (!mounted) return;
      await SpeechService.instance.speak(s.askMicDenied, force: true);
      return;
    }

    setState(() {
      _listening = true;
      _heard = '';
    });

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: s.sw ? 'sw-TZ' : 'en-US',
        partialResults: true,
        cancelOnError: true,
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (result) {
        if (!mounted) return;
        final words = result.recognizedWords.trim();
        setState(() => _heard = words);
        _commitTimer?.cancel();
        if (result.finalResult && words.isNotEmpty) {
          setState(() => _listening = false);
          unawaited(_dispatch(words));
        } else if (words.isNotEmpty) {
          _commitTimer = Timer(const Duration(milliseconds: 1600), () {
            if (mounted && _listening && _heard.trim().isNotEmpty) {
              _speech.stop();
              setState(() => _listening = false);
              unawaited(_dispatch(_heard.trim()));
            }
          });
        }
      },
    );
  }

  Future<void> _dispatch(String spoken) async {
    final intent = parseEyeVoiceCommand(spoken);
    final s = S.of(context);

    // Handle global speed / stop commands directly if needed, then delegate
    if (intent.type == EyeVoiceIntentType.faster) {
      final next = (AppSettings.instance.speechRate + 0.25).clamp(0.25, 2.0);
      await AppSettings.instance.setSpeechRate(next);
      await SpeechService.instance.setRate(next);
      await SpeechService.instance.speak(
        s.pick('Kasi imeongezwa.', 'Speech speed increased.'),
        force: true,
      );
      return;
    }
    if (intent.type == EyeVoiceIntentType.slower) {
      final next = (AppSettings.instance.speechRate - 0.25).clamp(0.25, 2.0);
      await AppSettings.instance.setSpeechRate(next);
      await SpeechService.instance.setRate(next);
      await SpeechService.instance.speak(
        s.pick('Kasi imepunguzwa.', 'Speech speed decreased.'),
        force: true,
      );
      return;
    }
    if (intent.type == EyeVoiceIntentType.stopSpeaking) {
      await SpeechService.instance.stop();
      return;
    }

    await widget.onIntent(intent);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final label = _listening
        ? (_heard.isNotEmpty
              ? '"$_heard"'
              : s.pick('Nasikiliza amri yako...', 'Listening for command...'))
        : s.pick(
            'Amri ya Sauti (Tochi, Elezea, Soma, Tafuta...)',
            'Voice Command (Torch, Describe, Read, Find...)',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FilledButton.icon(
        onPressed: _toggle,
        icon: Icon(_listening ? Icons.stop_circle : Icons.mic, size: 30),
        label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(68),
          backgroundColor: _listening
              ? const Color(0xFF00C853)
              : Theme.of(context).colorScheme.tertiary,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }
}
