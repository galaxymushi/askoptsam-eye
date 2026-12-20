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

class _EyeVoiceCommandBarState extends State<EyeVoiceCommandBar>
    with SingleTickerProviderStateMixin {
  final SpeechToText _speech = SpeechToText();
  late final AnimationController _pulse;
  bool _ready = false;
  bool _listening = false;
  String _heard = '';
  Timer? _commitTimer;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _commitTimer?.cancel();
    _pulse.dispose();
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
    final theme = Theme.of(context);
    final hasSpeech = _heard.trim().isNotEmpty;
    final quietLabel = s.pick(
      'Nasikiliza... ongea sasa',
      'Listening... speak now',
    );
    final speakingLabel = s.pick(
      'Nasikiliza... nimesikia',
      'Listening... I hear you',
    );
    final label = _listening
        ? (hasSpeech ? '"$_heard"' : quietLabel)
        : s.pick(
            'Amri ya Sauti (Tochi, Elezea, Soma, Tafuta...)',
            'Voice Command (Torch, Describe, Read, Find...)',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_listening)
            Semantics(
              liveRegion: true,
              label: hasSpeech ? speakingLabel : quietLabel,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                decoration: BoxDecoration(
                  color: hasSpeech
                      ? const Color(0xFFE8F5E9)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: hasSpeech
                        ? const Color(0xFF00C853)
                        : theme.colorScheme.primary,
                    width: 2.5,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _ListeningMic(pulse: _pulse, active: hasSpeech),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            hasSpeech ? speakingLabel : quietLabel,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: hasSpeech
                                  ? const Color(0xFF1B5E20)
                                  : theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, _) {
                        final t = _pulse.value;
                        return SizedBox(
                          height: 64,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: List.generate(9, (index) {
                              final mid = (index - 4).abs() / 4.0;
                              final base = hasSpeech ? 18.0 : 8.0;
                              final swing = hasSpeech ? 40.0 : 12.0;
                              final height =
                                  base +
                                  (1 - mid) * swing * (0.35 + 0.65 * t);
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                width: 5,
                                height: height,
                                decoration: BoxDecoration(
                                  color: hasSpeech
                                      ? const Color(0xFF00C853)
                                      : theme.colorScheme.primary.withValues(
                                          alpha: 0.65,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              );
                            }),
                          ),
                        );
                      },
                    ),
                    if (hasSpeech) ...[
                      const SizedBox(height: 6),
                      Text(
                        '"$_heard"',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1B5E20),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: _toggle,
            icon: Icon(_listening ? Icons.stop_circle : Icons.mic, size: 30),
            label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(68),
              backgroundColor: _listening
                  ? const Color(0xFF00C853)
                  : theme.colorScheme.tertiary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pulsing microphone badge shown while aEye listens for a voice command.
class _ListeningMic extends StatelessWidget {
  const _ListeningMic({required this.pulse, required this.active});

  final Animation<double> pulse;
  final bool active;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF00C853);
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final t = pulse.value;
        return Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? green : const Color(0xFFE8F5E9),
            boxShadow: [
              BoxShadow(
                color: green.withValues(alpha: 0.25 + 0.35 * t),
                blurRadius: 8 + 10 * t,
                spreadRadius: 1 + 4 * t,
              ),
            ],
          ),
          child: Icon(
            Icons.mic,
            color: active ? Colors.white : green,
            size: 28,
          ),
        );
      },
    );
  }
}
