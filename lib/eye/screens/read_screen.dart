import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../services/app_settings.dart';
import '../services/gemini_service.dart';
import '../services/haptics.dart';
import '../services/speech_service.dart';
import '../widgets/accessible_scaffold.dart';
import '../widgets/camera_shell.dart';
import '../widgets/eye_camera.dart';
import '../widgets/eye_ui.dart';
import '../widgets/eye_voice_bar.dart';
import '../widgets/semantic_control.dart';
import 'ask_screen.dart';
import 'describe_screen.dart';
import 'settings_screen.dart';

class ReadScreen extends StatefulWidget {
  const ReadScreen({super.key, this.autoStart = false});

  final bool autoStart;

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  CameraController? _camera;
  bool _busy = false;
  bool _torch = false;
  bool _didAutoStart = false;
  String? _text;
  String? _error;

  Future<void> _read() async {
    final controller = _camera;
    if (controller == null ||
        !controller.value.isInitialized ||
        _busy ||
        controller.value.isTakingPicture) {
      return;
    }
    final s = S.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picture = await controller.takePicture();
      final bytes = await picture.readAsBytes();
      final result = await GeminiService.readText(
        bytes,
        onPartialText: (partial) {
          if (mounted && !partial.toLowerCase().contains('no text found')) {
            setState(() => _text = partial);
          }
        },
      );
      if (!mounted) return;
      if (result.isOk) {
        final raw = result.text!;
        final none = raw.toLowerCase().contains('no text found');
        final text = none ? s.noTextFound : raw;
        setState(() {
          _text = text;
          _busy = false;
        });
        SpeechService.instance.isEyeTabActive = true;
        await Haptics.cue(none ? NavCue.error : NavCue.success);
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
      await controller.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {
      if (mounted) setState(() => _error = s.noFlash);
    }
  }

  Future<void> _handleVoiceIntent(EyeVoiceIntent intent) async {
    final s = S.of(context);
    switch (intent.type) {
      case EyeVoiceIntentType.read:
        await _read();
        break;
      case EyeVoiceIntentType.repeat:
        if (_text != null) {
          await SpeechService.instance.speak(_text!, force: true);
        } else {
          await _read();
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
      case EyeVoiceIntentType.describe:
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const DescribeScreen(autoStart: true),
          ),
        );
        break;
      case EyeVoiceIntentType.findObject:
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) =>
                DescribeScreen(autoStart: true, targetObject: intent.argument),
          ),
        );
        break;
      case EyeVoiceIntentType.ask:
        if (!mounted) return;
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const AskScreen()));
        break;
      case EyeVoiceIntentType.goHome:
        if (mounted) Navigator.of(context).maybePop();
        break;
      case EyeVoiceIntentType.visualQuestion:
        final q = intent.argument?.trim() ?? '';
        if (q.isEmpty) {
          await _read();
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
              _text = result.text;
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
      title: s.readTitle,
      child: CameraShell(
        builder: (context, controller) {
          _camera = controller;
          if (widget.autoStart && !_didAutoStart) {
            _didAutoStart = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              SpeechService.instance.isEyeTabActive = true;
              Future<void>.delayed(const Duration(milliseconds: 500), () {
                if (mounted && !_busy) _read();
              });
            });
          }
          final text = _text;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            children: [
              EyeCameraBox(
                controller: controller,
                hint: _busy ? s.reading : s.readCameraHint,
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
                  label: s.readResultLabel,
                  live: !AppSettings.instance.autoSpeak,
                  child: text == null
                      ? Text(
                          s.readReadyHint,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : SelectableText(
                          text,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 24,
                          ),
                        ),
                ),
              const SizedBox(height: 16),
              if (text != null) ...[
                FilledButton.icon(
                  onPressed: () =>
                      SpeechService.instance.speak(text, force: true),
                  icon: const Icon(Icons.volume_up, size: 30),
                  label: Text(s.listenAgain),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(72),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _read,
                  icon: const Icon(Icons.camera_alt, size: 28),
                  label: Text(s.readAnother),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(68),
                  ),
                ),
              ] else
                FilledButton.icon(
                  onPressed: _busy ? null : _read,
                  icon: _busy
                      ? const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : const Icon(Icons.subject, size: 30),
                  label: Text(_busy ? s.reading : s.readAction),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(76),
                  ),
                ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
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
              EyeVoiceCommandBar(onIntent: _handleVoiceIntent),
            ],
          );
        },
      ),
    );
  }
}
