import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../eye/services/app_settings.dart';
import '../eye/services/tts_audio.dart';
import 'contextual_reasoning_engine.dart';

enum GeminiLiveStatus {
  disconnected,
  connecting,
  connected,
  speaking,
  interrupted,
  error,
}

/// Advanced Gemini Multimodal Live API Service (BidiGenerateContent WebSocket).
/// Establishes a persistent bidirectional WebSocket directly to Google Gemini's
/// real-time audio pipeline, mirroring the official Gemini app's instant voice
/// response with sub-second turnaround (~350ms-500ms).
class GeminiLiveService extends ChangeNotifier {
  GeminiLiveService._();

  static final GeminiLiveService instance = GeminiLiveService._();

  static const String _liveHost = 'generativelanguage.googleapis.com';
  static const String _livePath =
      '/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent';
  static const String _liveModel = 'models/gemini-2.0-flash-exp';

  WebSocket? _socket;
  AudioPlayer? _playerInstance;
  AudioPlayer get _player => _playerInstance ??= AudioPlayer();

  GeminiLiveStatus _status = GeminiLiveStatus.disconnected;
  String _currentLanguage = 'sw';
  int _sessionToken = 0;
  bool _configured = false;
  final List<Uint8List> _audioPcmBuffer = [];
  bool _isPlayingPcm = false;

  final ValueNotifier<GeminiLiveStatus> statusNotifier =
      ValueNotifier<GeminiLiveStatus>(GeminiLiveStatus.disconnected);
  final ValueNotifier<bool> isSpeakingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<String> transcriptNotifier = ValueNotifier<String>('');

  GeminiLiveStatus get status => _status;
  bool get isConnected => _status == GeminiLiveStatus.connected;

  Future<void> _ensureAudioConfigured() async {
    if (_configured) return;
    await _player.setReleaseMode(ReleaseMode.stop);
    try {
      await _player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            stayAwake: true,
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.media,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
    } catch (_) {}
    _configured = true;
  }

  /// Connects to Google's Gemini Multimodal Live WebSocket API.
  Future<bool> connect({String lang = 'sw'}) async {
    final settings = AppSettings.instance;
    final apiKey = settings.apiKey;

    if (apiKey.trim().isEmpty) {
      _setStatus(GeminiLiveStatus.error);
      return false;
    }

    if (_socket != null && _status == GeminiLiveStatus.connected) {
      return true;
    }

    _setStatus(GeminiLiveStatus.connecting);
    _currentLanguage = lang;
    final session = ++_sessionToken;

    try {
      await _ensureAudioConfigured();
      final uri = Uri.parse('wss://$_liveHost$_livePath?key=${apiKey.trim()}');

      final socket = await WebSocket.connect(uri.toString())
          .timeout(const Duration(seconds: 8));

      if (session != _sessionToken) {
        socket.close();
        return false;
      }

      _socket = socket;
      socket.listen(
        _onMessageReceived,
        onError: (e) {
          debugPrint('GeminiLive WebSocket error: $e');
          disconnect();
        },
        onDone: () {
          debugPrint('GeminiLive WebSocket closed.');
          disconnect();
        },
      );

      // Send initial Bidi setup handshake frame
      await _sendSetupFrame(lang);
      _setStatus(GeminiLiveStatus.connected);
      return true;
    } catch (e) {
      debugPrint('GeminiLive connect failed: $e');
      _setStatus(GeminiLiveStatus.disconnected);
      return false;
    }
  }

  Future<void> _sendSetupFrame(String lang) async {
    final isEn = lang.toLowerCase().startsWith('en');
    final voiceName = AppSettings.instance.geminiVoice;
    final contextBlock = ContextualReasoningEngine.instance
        .getSystemContextBlock(lang);

    final systemInstruction = isEn
        ? 'You are AskOptSam in Live Voice Mode, an expert, caring optometry assistant for Optsam Eye Care in Dar es Salaam, Tanzania (founded by J.M. Samwel and J.M. Emanueli). You are communicating via live real-time audio with a blind or low-vision person. Rules:\n'
              '1. Speak naturally, warmly, and concisely in 2 to 3 short sentences.\n'
              '2. Never use bullet points, markdown, or lists.\n'
              '3. Always ask one direct, caring follow-up question to help the user.\n'
              '$contextBlock'
        : 'Wewe ni AskOptSam kwenye Hali ya Mazungumzo ya Moja kwa Moja ya Sauti (Live Voice Mode), daktari na msaidizi bingwa wa macho wa Optsam Eye Care, Dar es Salaam (iliyoanzishwa na J.M. Samwel na J.M. Emanueli). Unaongea kwa sauti na mtu mwenye uoni hafifu. Kanuni:\n'
              '1. Ongea kwa lugha ya asili ya Kiswahili fasaha, sentensi 2 hadi 3 fupi tu.\n'
              '2. Usitumie alama za reli, nyota, wala orodha.\n'
              '3. Kila mara malizia kwa kuuliza swali moja la moja kwa moja la kusaidia dalili za macho au kamera ya aEye.\n'
              '$contextBlock';

    final setupFrame = {
      'setup': {
        'model': _liveModel,
        'generationConfig': {
          'responseModalities': ['AUDIO'],
          'speechConfig': {
            'voiceConfig': {
              'prebuiltVoiceConfig': {'voiceName': voiceName},
            },
          },
        },
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction},
          ],
        },
      },
    };

    _socket?.add(jsonEncode(setupFrame));
  }

  /// Sends a spoken user turn to the live Gemini WebSocket.
  Future<bool> sendUserTurn(String text) async {
    if (_socket == null || _status != GeminiLiveStatus.connected) {
      final ok = await connect(lang: _currentLanguage);
      if (!ok) return false;
    }

    final cleaned = text.trim();
    if (cleaned.isEmpty) return false;

    ContextualReasoningEngine.instance.updateFromUserInput(cleaned);

    final turnFrame = {
      'clientContent': {
        'turns': [
          {
            'role': 'user',
            'parts': [
              {'text': cleaned},
            ],
          },
        ],
        'turnComplete': true,
      },
    };

    try {
      _socket?.add(jsonEncode(turnFrame));
      return true;
    } catch (e) {
      debugPrint('GeminiLive sendUserTurn failed: $e');
      return false;
    }
  }

  /// Sends real-time raw PCM 16kHz audio chunk from microphone directly to Gemini.
  void sendAudioChunk(Uint8List pcmBytes) {
    if (_socket == null || _status != GeminiLiveStatus.connected) return;

    final base64Pcm = base64Encode(pcmBytes);
    final audioFrame = {
      'realtimeInput': {
        'mediaChunks': [
          {'mimeType': 'audio/pcm;rate=16000', 'data': base64Pcm},
        ],
      },
    };

    try {
      _socket?.add(jsonEncode(audioFrame));
    } catch (_) {}
  }

  void _onMessageReceived(dynamic message) {
    if (message is! String) return;

    try {
      final data = jsonDecode(message) as Map<String, dynamic>;

      // Check for serverContent
      final serverContent = data['serverContent'];
      if (serverContent is Map) {
        final modelTurn = serverContent['modelTurn'];
        if (modelTurn is Map) {
          final parts = modelTurn['parts'];
          if (parts is List) {
            for (final part in parts) {
              if (part is Map) {
                // If model sent inline PCM audio
                final inlineData = part['inlineData'];
                if (inlineData is Map) {
                  final base64Audio = inlineData['data'];
                  if (base64Audio is String && base64Audio.isNotEmpty) {
                    final rawPcm = base64Decode(base64Audio);
                    _enqueueAudioPcm(rawPcm);
                  }
                }
                // If model sent transcript text
                final text = part['text'];
                if (text is String && text.isNotEmpty) {
                  transcriptNotifier.value = text;
                }
              }
            }
          }
        }

        final bool turnComplete = serverContent['turnComplete'] == true;
        if (turnComplete) {
          _triggerPlaybackIfIdle();
        }

        final bool interrupted = serverContent['interrupted'] == true;
        if (interrupted) {
          interrupt();
        }
      }
    } catch (e) {
      debugPrint('GeminiLive parse message error: $e');
    }
  }

  void _enqueueAudioPcm(Uint8List pcmBytes) {
    _audioPcmBuffer.add(pcmBytes);
    _triggerPlaybackIfIdle();
  }

  void _triggerPlaybackIfIdle() {
    if (_isPlayingPcm || _audioPcmBuffer.isEmpty) return;
    unawaited(_drainAudioQueue());
  }

  Future<void> _drainAudioQueue() async {
    if (_isPlayingPcm) return;
    _isPlayingPcm = true;
    _setStatus(GeminiLiveStatus.speaking);
    isSpeakingNotifier.value = true;

    while (_audioPcmBuffer.isNotEmpty) {
      final pcm = _audioPcmBuffer.removeAt(0);
      try {
        final wav = wavFromPcm16(pcm, sampleRate: 24000);
        final tmp = await getTemporaryDirectory();
        final file = File(
          '${tmp.path}/gemini_live_${DateTime.now().microsecondsSinceEpoch}.wav',
        );
        await file.writeAsBytes(wav, flush: true);

        final compCompleter = Completer<void>();
        final sub = _player.onPlayerComplete.listen((_) {
          if (!compCompleter.isCompleted) compCompleter.complete();
        });

        await _player.play(DeviceFileSource(file.path));
        await compCompleter.future.timeout(
          const Duration(seconds: 15),
          onTimeout: () {},
        );
        await sub.cancel();
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      } catch (e) {
        debugPrint('GeminiLive play error: $e');
      }
    }

    _isPlayingPcm = false;
    isSpeakingNotifier.value = false;
    _setStatus(GeminiLiveStatus.connected);
  }

  /// Immediately interrupts AI speech (Barge-In) when the user talks.
  void interrupt() {
    _audioPcmBuffer.clear();
    _isPlayingPcm = false;
    isSpeakingNotifier.value = false;
    _playerInstance?.stop();
    _setStatus(GeminiLiveStatus.connected);
  }

  void _setStatus(GeminiLiveStatus newStatus) {
    if (_status != newStatus) {
      _status = newStatus;
      statusNotifier.value = newStatus;
      notifyListeners();
    }
  }

  /// Closes the live WebSocket connection and stops audio.
  void disconnect() {
    _sessionToken++;
    interrupt();
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    _setStatus(GeminiLiveStatus.disconnected);
  }

  /// Helper to test live frame creation without an active socket.
  @visibleForTesting
  Map<String, dynamic> buildTurnFrameForTesting(String text) {
    return {
      'clientContent': {
        'turns': [
          {
            'role': 'user',
            'parts': [
              {'text': text.trim()},
            ],
          },
        ],
        'turnComplete': true,
      },
    };
  }
}
