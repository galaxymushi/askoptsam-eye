import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../config.dart';

import 'app_settings.dart';
import 'gemini_http.dart';
import 'tts_audio.dart';

class _PcmChunk {
  const _PcmChunk(this.pcm, this.sampleRate);
  final Uint8List pcm;
  final int sampleRate;
}

/// Speech through Google's Gemini text-to-speech models with sentence-level
/// parallel prefetching so speech begins in ~2.5-3s and plays continuously
/// to the end without cutting off mid-way.
class GeminiVoice {
  GeminiVoice._();

  static final GeminiVoice instance = GeminiVoice._();

  static const String model = 'gemini-3.8-flash-lite-tts';

  static const List<String> fallbackTtsModels = [
    'gemini-3.8-flash-lite-tts',
    'gemini-3.8-flash-tts',
    'gemini-3.1-flash-tts-preview',
    'gemini-2.5-flash-preview-tts',
  ];

  /// Prebuilt voices supported by the Gemini TTS models.
  static const List<String> voices = [
    'Charon',
    'Kore',
    'Puck',
    'Aoede',
    'Fenrir',
    'Zephyr',
    'Leda',
    'Orus',
  ];

  static const int _maxCachedClips = 16;

  AudioPlayer? _playerInstance;
  AudioPlayer get _player => _playerInstance ??= AudioPlayer();
  final Map<String, _PcmChunk> _pcmCache = {};
  final Map<String, Future<_PcmChunk?>> _inFlight = {};
  final StreamController<void> _completionController =
      StreamController<void>.broadcast();
  bool _configured = false;
  int _activeRunId = 0;
  double _playbackRate = 1.0;

  Stream<void> get onComplete => _completionController.stream;

  /// Pre-synthesizes a phrase (such as the voice concierge greeting or first
  /// sentence) in the background so it plays with zero network delay.
  void prefetchFirstSentence(String text) {
    final settings = AppSettings.instance;
    final cleaned = _cleanForTts(text);
    if (cleaned.isEmpty) return;
    final clipText = cleaned.length <= 420
        ? cleaned
        : (splitSentences(cleaned).isNotEmpty
              ? splitSentences(cleaned).first
              : cleaned);
    unawaited(
      _getOrSynthesizeChunk(settings.apiKey, clipText, settings.geminiVoice),
    );
  }

  static String _cleanForTts(String raw) {
    return raw
        .replaceAll(RegExp(r'\*\*|__|`+|#+\s*'), '')
        .replaceAll(RegExp(r'\r\n|\r'), '\n')
        .replaceAll(RegExp(r'\n+'), '. ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<void> _ensureConfigured() async {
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
      final rate = (0.5 + AppSettings.instance.speechRate).clamp(0.75, 2.5);
      _playbackRate = rate;
      if (rate != 1.0) {
        await setPlaybackRate(rate);
      }
    } catch (_) {}
    _configured = true;
  }

  /// Sets audio playback speed for natural, fast voice delivery without pitch distortion.
  Future<void> setPlaybackRate(double rate) async {
    _playbackRate = rate.clamp(0.75, 2.5);
    try {
      await _player.setPlaybackRate(_playbackRate);
    } catch (_) {}
  }

  /// Splits [raw] into sentence chunks so the first sentence is synthesized
  /// and spoken immediately (~2.5s) while remaining sentences are synthesized
  /// sequentially while the first sentence plays.
  static List<String> splitSentences(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'\*\*|__|`+'), '')
        .replaceAll(RegExp(r'\r\n|\r'), '\n')
        .replaceAll(RegExp(r'\n+'), '. ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return const [];
    if (cleaned.length <= 95) return [cleaned];

    final parts = cleaned
        .split(RegExp(r'(?<=[.!?।:;])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    if (parts.length <= 1) {
      final words = cleaned.split(' ');
      final chunks = <String>[];
      final buf = StringBuffer();
      var limit = 85;
      for (final w in words) {
        if (buf.isNotEmpty && buf.length + 1 + w.length > limit) {
          chunks.add(buf.toString());
          buf.clear();
          limit = 220;
        }
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(w);
      }
      if (buf.isNotEmpty) chunks.add(buf.toString());
      return chunks;
    }

    final chunks = <String>[];
    // Keep chunk 0 short (first sentence) for fast time-to-first-audio.
    chunks.add(parts.first);

    // Group remaining sentences up to ~240 chars per request.
    final buf = StringBuffer();
    for (var i = 1; i < parts.length; i++) {
      final sentence = parts[i];
      if (buf.isNotEmpty && buf.length + 1 + sentence.length > 240) {
        chunks.add(buf.toString());
        buf.clear();
      }
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(sentence);
    }
    if (buf.isNotEmpty) {
      chunks.add(buf.toString());
    }
    return chunks;
  }

  Future<bool> speak(String text) async {
    final settings = AppSettings.instance;
    final cleaned = _cleanForTts(text);
    if (cleaned.isEmpty) return false;

    final runId = ++_activeRunId;
    try {
      await _ensureConfigured();
      await _player.stop();
      if (runId != _activeRunId) return false;

      final voice = settings.geminiVoice;
      final apiKey = settings.apiKey;

      // For normal 1-4 sentence responses (<= 420 chars), synthesize as ONE
      // single continuous audio clip! This prevents chunk #2 from hitting
      // free-tier HTTP 429 rate limits and cutting off after the first sentence.
      final chunks = cleaned.length <= 420
          ? <String>[cleaned]
          : splitSentences(cleaned);
      if (chunks.isEmpty) return false;

      final firstChunk = await _getOrSynthesizeChunk(
        apiKey,
        chunks.first,
        voice,
      );
      if (runId != _activeRunId) return false;
      if (firstChunk == null) return false;

      final firstWav = wavFromPcm16(
        firstChunk.pcm,
        sampleRate: firstChunk.sampleRate,
      );
      final playedFirst = await _playWavBytes(firstWav, '${runId}_0');
      if (!playedFirst || runId != _activeRunId) return false;

      // Wait for the full audio clip (and any remaining chunks for >420 char text)
      // to finish playing before emitting onComplete.
      unawaited(
        _finishPlaybackQueue(
          runId,
          apiKey,
          voice,
          chunks.sublist(1),
          firstChunk.sampleRate,
        ),
      );
      return true;
    } catch (error) {
      debugPrint('Gemini voice failed: $error');
      return false;
    }
  }

  Future<void> _finishPlaybackQueue(
    int runId,
    String apiKey,
    String voice,
    List<String> remainingTexts,
    int defaultSampleRate,
  ) async {
    try {
      if (remainingTexts.isNotEmpty) {
        // Synthesize remaining chunks sequentially while chunk 0 is playing.
        final synthesizedFuture = () async {
          final list = <_PcmChunk>[];
          for (final chunkText in remainingTexts) {
            if (runId != _activeRunId) break;
            final c = await _getOrSynthesizeChunk(apiKey, chunkText, voice);
            if (c != null && c.pcm.isNotEmpty) {
              list.add(c);
            }
          }
          return list;
        }();

        await _waitForClipEnd(runId);
        if (runId != _activeRunId) return;

        final remainingChunks = await synthesizedFuture;
        if (runId != _activeRunId) return;

        final combinedPcm = BytesBuilder(copy: false);
        var sampleRate = defaultSampleRate;
        for (final c in remainingChunks) {
          combinedPcm.add(c.pcm);
          sampleRate = c.sampleRate;
        }

        if (combinedPcm.isNotEmpty && runId == _activeRunId) {
          final restWav = wavFromPcm16(
            combinedPcm.takeBytes(),
            sampleRate: sampleRate,
          );
          final playedRest = await _playWavBytes(restWav, '${runId}_rest');
          if (playedRest && runId == _activeRunId) {
            await _waitForClipEnd(runId);
          }
        }
      } else {
        await _waitForClipEnd(runId);
      }
    } catch (e) {
      debugPrint('GeminiVoice queue completion error: $e');
    } finally {
      if (runId == _activeRunId) {
        _completionController.add(null);
      }
    }
  }

  Future<void> _waitForClipEnd(int runId) async {
    try {
      await _player.onPlayerComplete.first.timeout(const Duration(seconds: 90));
    } catch (_) {}
  }

  Future<bool> _playWavBytes(Uint8List wav, String tag) async {
    await _player.stop();
    if (!kIsWeb) {
      try {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/eye_voice_$tag.wav');
        await file.writeAsBytes(wav, flush: true);
        debugPrint(
          'GeminiVoice: playing ${wav.length} bytes from ${file.path}',
        );
        await _player.play(DeviceFileSource(file.path));
        if (_playbackRate != 1.0) {
          await _player.setPlaybackRate(_playbackRate);
        }
        return true;
      } catch (fileErr) {
        debugPrint(
          'GeminiVoice: file playback fallback to BytesSource: $fileErr',
        );
      }
    }
    await _player.play(BytesSource(wav));
    if (_playbackRate != 1.0) {
      await _player.setPlaybackRate(_playbackRate);
    }
    return true;
  }

  Future<void> stop() async {
    _activeRunId++;
    final player = _playerInstance;
    if (player == null) return;
    try {
      await player.stop();
    } catch (error) {
      debugPrint('Gemini voice could not stop: $error');
    }
  }

  Future<_PcmChunk?> _getOrSynthesizeChunk(
    String apiKey,
    String text,
    String voice,
  ) async {
    final cacheKey = '$voice:$text';
    final cached = _pcmCache[cacheKey];
    if (cached != null) return cached;

    final existing = _inFlight[cacheKey];
    if (existing != null) return existing;

    final future = _synthesizePcm(apiKey, text, voice);
    _inFlight[cacheKey] = future;
    try {
      final synthesized = await future;
      if (synthesized != null) {
        if (_pcmCache.length >= _maxCachedClips) {
          _pcmCache.remove(_pcmCache.keys.first);
        }
        _pcmCache[cacheKey] = synthesized;
      }
      return synthesized;
    } finally {
      _inFlight.remove(cacheKey);
    }
  }

  Future<_PcmChunk?> _synthesizePcm(
    String apiKey,
    String text,
    String voice,
  ) async {
    if (apiKey.trim().isNotEmpty) {
      final direct = await _synthesizeDirectPcm(apiKey, text, voice);
      if (direct != null) return direct;
    }
    return _synthesizeHostedPcm(text, voice);
  }

  /// Uses the hosted AskOptSam server (`POST /api/tts`) so the real Gemini
  /// voice works on every install, even with no Gemini key on the phone.
  Future<_PcmChunk?> _synthesizeHostedPcm(String text, String voice) async {
    final base = AppConfig.aiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return null;
    try {
      final sw = Stopwatch()..start();
      final response = await GeminiHttp.client
          .post(
            Uri.parse('$base/api/tts'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': text,
              'voice': voice,
              'lang': AppSettings.instance.language.name,
            }),
          )
          .timeout(const Duration(seconds: 25));
      sw.stop();
      debugPrint(
        'GeminiVoice hosted TTS: HTTP ${response.statusCode} in ${sw.elapsedMilliseconds}ms (${response.bodyBytes.length} bytes)',
      );
      if (response.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map || data['audio'] is! String) return null;
      final bytes = base64Decode(data['audio'] as String);
      final mime = data['mimeType'] is String
          ? data['mimeType'] as String
          : null;
      final parsed = pcmFromAudioBytes(bytes, mimeType: mime);
      if (parsed == null || parsed.pcm.isEmpty) return null;
      return _PcmChunk(parsed.pcm, parsed.sampleRate);
    } catch (e) {
      debugPrint('GeminiVoice hosted TTS error: $e');
      return null;
    }
  }

  Future<_PcmChunk?> _synthesizeDirectPcm(
    String apiKey,
    String text,
    String voice,
  ) async {
    final keysToTry = <String>{apiKey};

    // Up to 2 full passes across the Gemini TTS models so temporary rate
    // limits or network jitter never cause GeminiVoice to buckle or drop out.
    for (var pass = 0; pass < 2; pass++) {
      if (pass > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1100));
      }
      for (final ttsModel in fallbackTtsModels) {
        for (final key in keysToTry) {
          if (key.trim().isEmpty) continue;
          try {
            final uri = Uri.https(
              'generativelanguage.googleapis.com',
              '/v1beta/models/$ttsModel:generateContent',
            );
            final body = jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': text},
                  ],
                },
              ],
              'generationConfig': {
                'responseModalities': ['AUDIO'],
                'speechConfig': {
                  'voiceConfig': {
                    'prebuiltVoiceConfig': {'voiceName': voice},
                  },
                },
              },
            });

            final sw = Stopwatch()..start();
            final response = await GeminiHttp.client
                .post(
                  uri,
                  headers: {
                    'Content-Type': 'application/json',
                    'x-goog-api-key': key,
                  },
                  body: body,
                )
                .timeout(const Duration(seconds: 15));
            sw.stop();
            debugPrint(
              'GeminiVoice ($ttsModel, voice=$voice, len=${text.length}, pass=$pass): HTTP ${response.statusCode} in ${sw.elapsedMilliseconds}ms (${response.bodyBytes.length} bytes)',
            );

            if (response.statusCode != 200) {
              continue;
            }

            final data = jsonDecode(utf8.decode(response.bodyBytes));
            if (data is! Map<String, dynamic>) continue;
            final pcm = ttsExtractAllPcm(data);
            if (pcm == null || pcm.isEmpty) continue;
            final sampleRate = sampleRateFromMime(ttsMimeType(data));
            return _PcmChunk(pcm, sampleRate);
          } catch (e) {
            debugPrint('Gemini voice ($ttsModel) error: $e');
          }
        }
      }
    }
    return null;
  }
}
