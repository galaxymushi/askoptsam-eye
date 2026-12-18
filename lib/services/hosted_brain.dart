import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../content/citations.dart';

/// Failure from the hosted AskOptSam brain, using the same kinds the chat UI
/// already maps to messages.
class HostedBrainException implements Exception {
  const HostedBrainException(this.kind, [this.detail = '']);

  /// not-configured | offline | auth | rate | server
  final String kind;
  final String detail;

  @override
  String toString() => 'HostedBrainException($kind) $detail';
}

/// The brain that already powers the AskOptSam website
/// (`AppConfig.aiBaseUrl`), reached over `POST /api/chat`.
///
/// Every AI call goes here so the app never carries a Gemini key: the key
/// stays in the website's server environment, where it can be rotated,
/// rate-limited and revoked without shipping a new build.
///
/// The endpoint answers with server-sent events:
/// `event: meta`, repeated `event: token` with `{"delta": "..."}`, and
/// `event: done` with `{"text": "<whole answer>"}`.
class HostedBrain {
  HostedBrain({http.Client? client, String? baseUrl})
    // `this._client` is not allowed as a named parameter (private named
    // parameters do not exist), so the injected client is assigned here.
    // ignore: prefer_initializing_formals
    : _client = client,
      _baseUrl = (baseUrl ?? AppConfig.aiBaseUrl).replaceAll(
        RegExp(r'/+$'),
        '',
      );

  static final HostedBrain instance = HostedBrain();

  static const _connectTimeout = Duration(seconds: 12);
  static const _streamTimeout = Duration(seconds: 90);

  final http.Client? _client;
  final String _baseUrl;

  Uri get chatUri => Uri.parse('$_baseUrl/api/chat');

  /// Streams the answer token by token.
  ///
  /// [message] carries the user turn; on the website's protocol the system
  /// instructions ride along at the start of that message. [prior] is the
  /// earlier conversation in `{role, content}` pairs.
  Stream<String> stream({
    required String message,
    List<Map<String, String>> prior = const [],
    String lang = 'sw',
    http.Client? client,
  }) async* {
    final text = message.trim();
    if (text.isEmpty) {
      throw const HostedBrainException('server', 'empty message');
    }

    final httpClient = client ?? _client ?? http.Client();
    final ownsClient = client == null && _client == null;
    try {
      final request = http.Request('POST', chatUri)
        ..headers.addAll({
          'Content-Type': 'application/json',
          'Accept': 'text/event-stream',
          'Cache-Control': 'no-cache',
        })
        ..body = jsonEncode({
          'message': text,
          'history': prior,
          'lang': lang == 'en' ? 'en' : 'sw',
        });

      final response = await httpClient.send(request).timeout(_connectTimeout);

      final status = response.statusCode;
      if (status == 401 || status == 403) {
        throw const HostedBrainException('auth');
      }
      if (status == 429) {
        throw const HostedBrainException('rate');
      }
      if (status >= 400) {
        final body = await response.stream.bytesToString();
        throw HostedBrainException('server', '$status $body');
      }

      var emitted = 0;
      final full = StringBuffer();
      var shown = '';
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(_streamTimeout);

      await for (final (event, payload) in _sseFrames(lines)) {
        if (event == 'token') {
          final delta = _field(payload, 'delta');
          if (delta == null || delta.isEmpty) continue;
          full.write(delta);
          // The website cites sources inline as `[S1]`, `[S2]`… The markers
          // are meaningless in the app (and are read aloud by voice mode), so
          // they are removed here, at the one place every consumer reads.
          final cleaned = stripCitations(full.toString());
          // A lone trailing `[` may be the start of a marker split across
          // tokens (`[` then `S2]`); keep it back so no stray bracket is shown.
          final cut = cleaned.endsWith('[')
              ? cleaned.length - 1
              : cleaned.length;
          if (cut > shown.length) {
            final next = cleaned.substring(shown.length, cut);
            shown = cleaned.substring(0, cut);
            emitted += next.length;
            yield next;
          }
        } else if (event == 'done') {
          final fullText = _field(payload, 'text');
          final text = fullText == null
              ? ''
              : stripCitations(fullText)
                    .replaceAll(RegExp(r'\[\s*S?[\d,\s]*$'), '')
                    .trimRight();
          if (emitted == 0 && text.isNotEmpty) {
            emitted += text.length;
            shown = text;
            yield text;
          }
        } else if (event == 'error') {
          throw HostedBrainException(
            'server',
            _field(payload, 'message') ?? 'stream error',
          );
        }
      }

      if (emitted == 0) {
        throw const HostedBrainException('server', 'empty response');
      }
    } on HostedBrainException {
      rethrow;
    } on SocketException {
      throw const HostedBrainException('offline');
    } on http.ClientException {
      throw const HostedBrainException('offline');
    } on TimeoutException {
      throw const HostedBrainException('offline');
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Collects a whole answer. Used by voice mode, which speaks one reply.
  Future<String> complete({
    required String message,
    List<Map<String, String>> prior = const [],
    String lang = 'sw',
    http.Client? client,
  }) async {
    final buffer = StringBuffer();
    await for (final delta in stream(
      message: message,
      prior: prior,
      lang: lang,
      client: client,
    )) {
      buffer.write(delta);
    }
    return buffer.toString().trim();
  }

  static Stream<(String, String)> _sseFrames(Stream<String> lines) async* {
    var event = 'message';
    var data = StringBuffer();
    await for (final line in lines) {
      if (line.isEmpty) {
        if (data.isNotEmpty) yield (event, data.toString());
        event = 'message';
        data = StringBuffer();
        continue;
      }
      if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        data.write(line.substring(5).trim());
      }
    }
    if (data.isNotEmpty) yield (event, data.toString());
  }

  static String? _field(String payload, String key) {
    try {
      final json = jsonDecode(payload);
      final value = json is Map ? json[key] : null;
      return value is String ? value : null;
    } catch (_) {
      return null;
    }
  }
}
