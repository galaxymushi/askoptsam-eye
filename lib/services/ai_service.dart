import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../config.dart';
import '../content/citations.dart';
import '../eye/services/app_settings.dart';
import '../eye/services/gemini_http.dart';
import '../eye/services/gemini_voice.dart';
import '../models.dart';
import 'contextual_reasoning_engine.dart';
import 'hosted_brain.dart';

class AiException implements Exception {
  const AiException(this.kind, [this.detail = '']);
  final String kind; // not-configured | offline | auth | rate | server
  final String detail;

  @override
  String toString() => 'AiException($kind) $detail';
}

class AiService {
  AiService._();

  static final AiService instance = AiService._();

  static const _timeout = Duration(seconds: 90);

  bool get configured => AppConfig.aiConfigured;

  /// Personalization instruction for the style preset chosen in the chat
  /// AI settings ('brief' / 'balanced' / 'detailed').
  static String _styleBlock(String lang) {
    final isEn = lang.toLowerCase().startsWith('en');
    switch (AppSettings.instance.responseStyle) {
      case 'brief':
        return isEn
            ? '\n[Reply style: brief and precise. Short direct answers, '
                  'only the key points, no long introductions.]'
            : '\n[Mtindo wa majibu: fupi na sahihi. Majibu mafupi ya moja '
                  'kwa moja, pointi muhimu tu, bila utangulizi mrefu.]';
      case 'detailed':
        return isEn
            ? '\n[Reply style: detailed. Give a structured explanation '
                  'with steps and useful detail, while staying accurate '
                  'and safe.]'
            : '\n[Mtindo wa majibu: ya kina. Toa maelezo yaliyopangwa '
                  'yaliyo na hatua na undani muhimu, ukiwa sahihi na salama.]';
      default:
        return '';
    }
  }

  String get _base => AppConfig.aiBaseUrl.replaceAll(RegExp(r'/+$'), '');

  Future<bool> hasConnection() async {
    // dart:io is unavailable on the web; the request surfaces failures itself.
    if (kIsWeb) return true;
    for (final host in <String>[
      Uri.parse(_base).host,
      'generativelanguage.googleapis.com',
    ]) {
      try {
        final result = await InternetAddress.lookup(host)
            .timeout(const Duration(seconds: 4));
        if (result.isNotEmpty && result.first.rawAddress.isNotEmpty) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  /// Streams the assistant reply token by token.
  ///
  /// [memoryContext] is the long-term AI memory block built by the chat
  /// screen (see AiMemoryStore); callers that do not have memory (daily
  /// briefing generation) simply omit it.
  Stream<String> streamReply(
    List<ChatMessage> history, {
    String lang = 'sw',
    String memoryContext = '',
  }) async* {
    if (!configured) {
      throw const AiException('not-configured');
    }
    if (!await hasConnection()) {
      throw const AiException('offline');
    }

    final userTurns = history
        .where((m) => m.isUser && m.text.trim().isNotEmpty)
        .toList();
    if (userTurns.isNotEmpty) {
      ContextualReasoningEngine.instance.updateFromUserInput(
        userTurns.last.text,
      );
    }

    if (AppConfig.aiProtocol == 'askoptsam') {
      // Primary ultra-fast path: stream directly from Google Gemini 3.5 Flash-Lite
      // with thinkingLevel: MINIMAL (~0.35s time-to-first-token).
      if (AppSettings.instance.isConfigured) {
        try {
          yield* _streamGeminiDirect(history, lang, memoryContext);
          return;
        } catch (_) {
          // Fall back to hosted AskOptSam endpoint if direct Gemini fails.
        }
      }
      yield* _streamAskOptsam(history, lang, memoryContext);
    } else {
      yield* _streamOpenAi(history, lang, memoryContext);
    }
  }

  Stream<String> _streamGeminiDirect(
    List<ChatMessage> history,
    String lang,
    String memoryContext,
  ) async* {
    final turns = history.where((m) => m.text.trim().isNotEmpty).toList();
    if (turns.isEmpty) throw const AiException('server', 'no user message');
    final contents = <Map<String, dynamic>>[];
    for (final m in turns) {
      contents.add({
        'role': m.isUser ? 'user' : 'model',
        'parts': [
          {'text': m.text.trim()},
        ],
      });
    }
    final contextBlock = ContextualReasoningEngine.instance
        .getSystemContextBlock(lang);
    final basePrompt = lang == 'en'
        ? 'You are AskOptSam, the friendly expert optometry and eye-health AI assistant for Optsam Eye Care in Dar es Salaam, Tanzania (founded by J.M. Samwel and J.M. Emanueli). Give clear, accurate, well-structured clinical eye-care guidance in English.'
        : 'Wewe ni AskOptSam, msaidizi mahiri na rafiki wa afya ya macho wa kliniki ya Optsam Eye Care, Dar es Salaam, Tanzania (iliyoanzishwa na J.M. Samwel na J.M. Emanueli). Jibu kwa ufasaha, kwa mpangilio mzuri na kwa Kiswahili sanifu.';
    final systemPrompt =
        '$basePrompt$contextBlock$memoryContext${_styleBlock(lang)}';

    // The model chosen in the chat AI settings goes first; the rest stay
    // as fallbacks so a rejected model never blocks the reply.
    final models = <String>{
      AppSettings.instance.model,
      'gemini-3.5-flash-lite',
      'gemini-3.1-flash-lite',
      'gemini-3.5-flash',
    }.where((m) => m.trim().isNotEmpty).toList();

    for (final model in models) {
      for (final apiKey in <String>{AppSettings.instance.apiKey}) {
        if (apiKey.trim().isEmpty) continue;
        try {
          final uri = Uri.https(
            'generativelanguage.googleapis.com',
            '/v1beta/models/$model:streamGenerateContent',
            {'alt': 'sse'},
          );
          final genConfig = <String, dynamic>{
            'temperature': AppSettings.instance.temperature,
            'maxOutputTokens': 1024,
            'thinkingConfig': model.startsWith('gemini-2.5')
                ? const {'thinkingBudget': 0}
                : const {'thinkingLevel': 'MINIMAL'},
          };

          final request = http.Request('POST', uri)
            ..headers.addAll({
              'Content-Type': 'application/json',
              'Accept': 'text/event-stream',
              'x-goog-api-key': apiKey,
            })
            ..body = jsonEncode({
              'systemInstruction': {
                'parts': [
                  {'text': systemPrompt},
                ],
              },
              'contents': contents,
              'generationConfig': genConfig,
            });

          final response = await GeminiHttp.client
              .send(request)
              .timeout(const Duration(seconds: 12));

          if (response.statusCode != 200) {
            continue;
          }

          var emitted = 0;
          var prefetchedVoice = false;
          final accumulated = StringBuffer();
          final lines = response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(const Duration(seconds: 30));

          await for (final line in lines) {
            if (!line.startsWith('data:')) continue;
            final payload = line.substring(5).trim();
            if (payload.isEmpty || payload == '[DONE]') continue;
            try {
              final data = jsonDecode(payload) as Map<String, dynamic>;
              final candidates = data['candidates'];
              if (candidates is List && candidates.isNotEmpty) {
                final parts = (candidates.first as Map?)?['content']?['parts'];
                if (parts is List) {
                  for (final part in parts) {
                    if (part is Map &&
                        part['thought'] != true &&
                        part['text'] is String) {
                      final chunk = part['text'] as String;
                      if (chunk.isNotEmpty) {
                        emitted += chunk.length;
                        accumulated.write(chunk);
                        yield chunk;
                        if (!prefetchedVoice &&
                            accumulated.length >= 25 &&
                            (RegExp(r'[.!?]\s')
                                    .hasMatch(accumulated.toString()) ||
                                accumulated.length >= 45)) {
                          prefetchedVoice = true;
                          GeminiVoice.instance.prefetchFirstSentence(
                            accumulated.toString(),
                          );
                        }
                      }
                    }
                  }
                }
              }
            } catch (_) {}
          }

          if (emitted > 0) {
            if (!prefetchedVoice) {
              GeminiVoice.instance.prefetchFirstSentence(
                accumulated.toString(),
              );
            }
            return;
          }
        } catch (_) {}
      }
    }
    throw const AiException('server', 'gemini direct stream failed');
  }

  /// Collects a complete single-turn response from AskOptSam's AI brain.
  Future<String> completePrompt(String prompt, {String lang = 'sw'}) async {
    final buffer = StringBuffer();
    final turn = ChatMessage(
      id: 'daily-${DateTime.now().microsecondsSinceEpoch}',
      role: 'user',
      text: prompt,
      createdAt: DateTime.now(),
    );
    await for (final chunk in streamReply([turn], lang: lang)) {
      buffer.write(chunk);
    }
    // Source markers (`[S1]`) are stripped so the daily briefing never shows
    // them either — the JSON parser would otherwise keep them in a value.
    return stripCitations(buffer.toString()).trim();
  }

  /// Hosted AskOptsam assistant (same persona, sources and guardrails as the
  /// web app). Server-sent events: meta, token, done, error.
  Stream<String> _streamAskOptsam(
    List<ChatMessage> history,
    String lang,
    String memoryContext,
  ) async* {
    final turns = history.where((m) => m.text.trim().isNotEmpty).toList();
    final cut = turns.lastIndexWhere((m) => m.isUser);
    if (cut < 0) throw const AiException('server', 'no user message');

    final prior = turns
        .sublist(0, cut)
        .map(
          (m) => {
            'role': m.isUser ? 'user' : 'assistant',
            'content': m.text.trim(),
          },
        )
        .toList();

    // The one brain that already powers the AskOptSam website. Keeping the
    // call here means no Gemini key ships in the APK.
    try {
      yield* HostedBrain.instance.stream(
        message: '${turns[cut].text.trim()}$memoryContext${_styleBlock(lang)}',
        prior: prior.cast<Map<String, String>>(),
        lang: lang,
      );
    } on HostedBrainException catch (error) {
      throw AiException(error.kind, error.detail);
    }
  }

  Stream<String> _streamOpenAi(
    List<ChatMessage> history,
    String lang,
    String memoryContext,
  ) async* {
    final client = http.Client();
    try {
      final request = http.Request('POST', Uri.parse('$_base/chat/completions'))
        ..headers.addAll({
          'Content-Type': 'application/json',
          'Accept': 'text/event-stream',
          'Authorization': 'Bearer ${AppConfig.aiApiKey}',
        })
        ..body = jsonEncode({
          'model': AppConfig.aiModel,
          'stream': true,
          'temperature': AppSettings.instance.temperature,
          'messages': [
            {
              'role': 'system',
              'content':
                  '${AppConfig.aiSystemPrompt}$memoryContext${_styleBlock(lang)}',
            },
            ...history.map(
              (m) => {
                'role': m.isUser ? 'user' : 'assistant',
                'content': m.text,
              },
            ),
          ],
        });

      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AiException('auth');
      }
      if (response.statusCode == 429) {
        throw const AiException('rate');
      }
      if (response.statusCode >= 400) {
        final body = await response.stream.bytesToString();
        throw AiException('server', '${response.statusCode} $body');
      }

      final buffer = StringBuffer();
      await for (final chunk
          in response.stream
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(_timeout)) {
        if (!chunk.startsWith('data:')) continue;
        final payload = chunk.substring(5).trim();
        if (payload.isEmpty) continue;
        if (payload == '[DONE]') break;
        try {
          final json = jsonDecode(payload) as Map<String, dynamic>;
          final choices = json['choices'] as List?;
          if (choices == null || choices.isEmpty) continue;
          final delta = choices.first['delta'] as Map<String, dynamic>?;
          final content = delta?['content'];
          if (content is String && content.isNotEmpty) {
            buffer.write(content);
            yield content;
          }
        } catch (_) {
          // Ignore keep-alive or malformed frames.
        }
      }

      if (buffer.isEmpty) {
        throw const AiException('server', 'empty response');
      }
    } on SocketException {
      throw const AiException('offline');
    } on http.ClientException {
      throw const AiException('offline');
    } on TimeoutException {
      throw const AiException('offline');
    } finally {
      client.close();
    }
  }
}
