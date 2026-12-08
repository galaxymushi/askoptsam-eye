import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../services/app_settings.dart';
import '../services/camera_motion_tracker.dart';
import '../services/gemini_service.dart';
import '../services/gemini_voice.dart';
import '../../services/contextual_reasoning_engine.dart';
import '../services/haptics.dart';
import '../services/speech_service.dart';
import '../widgets/accessible_scaffold.dart';
import '../widgets/camera_shell.dart';
import '../widgets/eye_camera.dart';
import '../widgets/eye_ui.dart';
import '../widgets/eye_voice_bar.dart';
import '../widgets/semantic_control.dart';
import 'ask_screen.dart';
import 'read_screen.dart';
import 'settings_screen.dart';

class DescribeScreen extends StatefulWidget {
  const DescribeScreen({
    super.key,
    this.autoStart = false,
    this.targetObject,
  });

  final bool autoStart;
  final String? targetObject;

  @override
  State<DescribeScreen> createState() => _DescribeScreenState();
}

class _DescribeScreenState extends State<DescribeScreen> {
  CameraController? _camera;
  bool _busy = false;
  bool _auto = false;
  bool _torch = false;
  bool _didAutoStart = false;
  String? _description;
  String? _error;
  bool _prefetched = false;
  final List<String> _sceneMemory = [];
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    CameraMotionTracker.instance.startTracking();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    CameraMotionTracker.instance.stopTracking();
    super.dispose();
  }

  Future<void> _describe() async {
    final controller = _camera;
    if (controller == null ||
        !controller.value.isInitialized ||
        _busy ||
        controller.value.isTakingPicture) {
      return;
    }
    final s = S.of(context);
    _prefetched = false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picture = await controller.takePicture();
      final bytes = await picture.readAsBytes();
      final result = await GeminiService.describeScene(
        bytes,
        previousDescriptions: List<String>.unmodifiable(_sceneMemory),
        targetObject: widget.targetObject,
        onPartialText: (partial) {
          if (mounted) {
            setState(() => _description = partial);
          }
          // Synthesize the first sentence while the image answer is still
          // streaming, so speech starts as soon as the answer is complete.
          if (!_prefetched && partial.trim().length >= 15 && RegExp(r'[.!?:]').hasMatch(partial)) {
            _prefetched = true;
            GeminiVoice.instance.prefetchFirstSentence(partial);
          }
        },
      );
      if (!mounted) return;
      if (result.isOk) {
        final text = result.text!;
        _sceneMemory.add(text);
        if (_sceneMemory.length > 3) {
          _sceneMemory.removeAt(0);
        }
        setState(() {
          _description = text;
          _busy = false;
        });

        final isLow = GeminiService.indicatesLowLight(text);
        final detectedHazard = (text.contains('SIMAMA!') || text.contains('STOP!'))
            ? 'Immediate Obstacle'
            : null;
        ContextualReasoningEngine.instance.updateFromVisualObservation(
          sceneSummary: text,
          isLowLight: isLow,
          detectedHazard: detectedHazard,
        );

        // Auto-turn on flashlight if the AI detects a dark room/path
        if (!_torch && isLow) {
          unawaited(_toggleTorch());
        }
        SpeechService.instance.isEyeTabActive = true;
        await Haptics.cue(NavCue.success);
        await SpeechService.instance.speak(text);
      } else {
        final message = s.aiError(result.errorCode);
        setState(() {
          _error = message;
          _busy = false;
        });
        SpeechService.instance.isEyeTabActive = true;
        await Haptics.cue(NavCue.error);
        await SpeechService.instance.speak(message);
      }
    } on CameraException {
      if (mounted) setState(() => _error = s.cameraPictureFailed);
    } catch (_) {
      if (mounted) setState(() => _error = s.cameraImageFailed);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _camera;
    if (controller == null) return;
    final s = S.of(context);
    try {
      await controller.setFlashMode(
        _torch ? FlashMode.off : FlashMode.torch,
      );
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {
      if (mounted) setState(() => _error = s.noFlash);
    }
  }

  void _setAuto(bool enabled) {
    final s = S.of(context);
    setState(() => _auto = enabled);
    _autoTimer?.cancel();
    if (enabled) {
      SpeechService.instance.speak(s.autoStarted);
      _autoTimer = Timer.periodic(
        const Duration(seconds: 3),
        (_) {
          if (!_busy && !SpeechService.instance.isSpeaking.value) {
            _describe();
          }
        },
      );
    } else {
      SpeechService.instance.speak(s.autoStopped);
    }
  }

  Future<void> _handleVoiceIntent(EyeVoiceIntent intent) async {
    final s = S.of(context);
    switch (intent.type) {
      case EyeVoiceIntentType.describe:
        await _describe();
        break;
      case EyeVoiceIntentType.repeat:
        if (_description != null) {
          await SpeechService.instance.speak(_description!, force: true);
        } else {
          await _describe();
        }
        break;
      case EyeVoiceIntentType.torchOn:
        if (!_torch) await _toggleTorch();
        await SpeechService.instance.speak(
          s.pick('Tochi imewashwa.', 'Flashlight is on.'),
          force: true,
        );
        break;
      case EyeVoiceIntentType.torchOff:
        if (_torch) await _toggleTorch();
        await SpeechService.instance.speak(
          s.pick('Tochi imezimwa.', 'Flashlight is off.'),
          force: true,
        );
        break;
      case EyeVoiceIntentType.torchToggle:
        await _toggleTorch();
        break;
      case EyeVoiceIntentType.autoOn:
        if (!_auto) _setAuto(true);
        break;
      case EyeVoiceIntentType.autoOff:
        if (_auto) _setAuto(false);
        break;
      case EyeVoiceIntentType.autoToggle:
        _setAuto(!_auto);
        break;
      case EyeVoiceIntentType.read:
        _autoTimer?.cancel();
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const ReadScreen(autoStart: true),
          ),
        );
        break;
      case EyeVoiceIntentType.ask:
        _autoTimer?.cancel();
        if (!mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AskScreen()),
        );
        break;
      case EyeVoiceIntentType.findObject:
        _autoTimer?.cancel();
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => DescribeScreen(
              autoStart: true,
              targetObject: intent.argument,
            ),
          ),
        );
        break;
      case EyeVoiceIntentType.goHome:
        _autoTimer?.cancel();
        if (mounted) Navigator.of(context).maybePop();
        break;
      case EyeVoiceIntentType.visualQuestion:
        final q = intent.argument?.trim() ?? '';
        if (q.isEmpty) {
          await _describe();
          return;
        }
        final controller = _camera;
        if (controller == null || !controller.value.isInitialized || _busy) {
          return;
        }
        setState(() => _busy = true);
        try {
          final picture = await controller.takePicture();
          final bytes = await picture.readAsBytes();
          final result = await GeminiService.askAboutImage(bytes, q);
          if (!mounted) return;
          if (result.isOk && result.text != null) {
            setState(() {
              _description = result.text;
              _busy = false;
            });
            await SpeechService.instance.speak(result.text!, force: true);
          } else {
            setState(() => _busy = false);
            await SpeechService.instance.speak(
              s.aiError(result.errorCode),
              force: true,
            );
          }
        } catch (_) {
          if (mounted) setState(() => _busy = false);
        }
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return AccessibleScaffold(
      title: s.describeTitle,
      child: CameraShell(
        builder: (context, controller) {
          _camera = controller;
          if (widget.autoStart && !_didAutoStart) {
            _didAutoStart = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              SpeechService.instance.isEyeTabActive = true;
              setState(() => _auto = true);
              _autoTimer?.cancel();
              _autoTimer = Timer.periodic(
                const Duration(seconds: 3),
                (_) {
                  if (!_busy && !SpeechService.instance.isSpeaking.value) {
                    _describe();
                  }
                },
              );
              Future<void>.delayed(const Duration(milliseconds: 350), () {
                if (mounted && !_busy) _describe();
              });
            });
          }
          final description = _description;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: [
              EyeCameraBox(
                controller: controller,
                hint: _busy ? s.describing : s.describeCameraHint,
                height: 360,
              ),
              const SizedBox(height: 14),
              if (_error != null)
                ResultCard(
                  label: s.problem,
                  live: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.settings_outlined, size: 20),
                        label: Text(
                          s.pick(
                            'Fungua Mipangilio / Weka Ufunguo',
                            'Open Settings / Enter Key',
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ResultCard(
                  label: s.describeResultLabel,
                  live: !AppSettings.instance.autoSpeak,
                  child: description == null
                      ? Text(
                          s.describeReadyHint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : SelectableText(
                          description,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 23,
                          ),
                        ),
                ),
              const SizedBox(height: 16),
              if (description != null) ...[
                FilledButton.icon(
                  onPressed: () => SpeechService.instance.speak(
                    description,
                    force: true,
                  ),
                  icon: const Icon(Icons.volume_up, size: 30),
                  label: Text(s.listenAgain),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _describe,
                  icon: const Icon(Icons.camera_alt, size: 28),
                  label: Text(s.describeAgain),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(68),
                  ),
                ),
              ] else
                FilledButton.icon(
                  onPressed: _busy ? null : _describe,
                  icon: _busy
                      ? const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : const Icon(Icons.volume_up, size: 30),
                  label: Text(_busy ? s.describing : s.describeAction),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(76),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: SemanticControl(
                      label: s.light,
                      toggled: _torch,
                      onTap: _toggleTorch,
                      child: OutlinedButton.icon(
                        onPressed: _toggleTorch,
                        icon: Icon(_torch ? Icons.flash_on : Icons.flash_off),
                        label: Text(_torch ? s.lightOn : s.light),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SemanticControl(
                      label: s.autoOn,
                      hint: s.autoHint,
                      toggled: _auto,
                      onTap: () => _setAuto(!_auto),
                      child: OutlinedButton.icon(
                        onPressed: () => _setAuto(!_auto),
                        icon: Icon(_auto ? Icons.videocam : Icons.videocam_off),
                        label: Text(s.autoOn),
                      ),
                    ),
                  ),
                ],
              ),
              EyeVoiceCommandBar(onIntent: _handleVoiceIntent),
            ],
          );
        },
      ),
    );
  }
}
