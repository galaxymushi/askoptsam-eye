import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Failure from the hosted image endpoint, using kinds the Eye UI can map to a
/// spoken message.
class HostedVisionException implements Exception {
  const HostedVisionException(this.kind, [this.detail = '']);

  /// unavailable | auth | rate | server | offline
  final String kind;
  final String detail;

  @override
  String toString() => 'HostedVisionException($kind) $detail';
}

/// Sends a camera frame to the AskOptSam website for image understanding, so
/// aEye can describe, read and answer about pictures without a Gemini key in
/// the app.
///
/// Server contract for `POST {AI_BASE_URL}/api/image`:
///
/// - `Content-Type: image/jpeg`, body = the raw JPEG bytes (no base64).
/// - `X-Question`: the prompt, percent-encoded (headers must stay ASCII).
/// - `X-Lang`: `sw` or `en`.
/// - `200`: `{"text": "<answer>"}`.
/// - Errors: `{"error": {"code": "...", "message": "..."}}` with an HTTP
///   status (401 auth, 429 rate limit, 5xx server).
///
/// A deployment that has no image pipeline (the current website answers
/// 402/404/405/503) is reported as [unavailable], so the Eye screens keep
/// their clear "not switched on" message instead of a network error.
class HostedVision {
  HostedVision({http.Client? client, String? baseUrl})
    // ignore: prefer_initializing_formals
    : _client = client,
      _baseUrl = (baseUrl ?? AppConfig.aiBaseUrl).replaceAll(
        RegExp(r'/+$'),
        '',
      );

  static final HostedVision instance = HostedVision();

  static const _timeout = Duration(seconds: 45);

  final http.Client? _client;
  final String _baseUrl;

  Uri get imageUri => Uri.parse('$_baseUrl/api/image');

  Future<String> describe({
    required Uint8List jpegBytes,
    required String question,
    String lang = 'sw',
    http.Client? client,
  }) async {
    if (jpegBytes.isEmpty) {
      throw const HostedVisionException('unavailable', 'empty image');
    }

    final httpClient = client ?? _client ?? http.Client();
    final ownsClient = client == null && _client == null;
    try {
      final request = http.Request('POST', imageUri)
        ..headers.addAll({
          'Content-Type': 'image/jpeg',
          'Accept': 'application/json',
          'X-Question': Uri.encodeComponent(question),
          'X-Lang': lang == 'en' ? 'en' : 'sw',
        })
        ..bodyBytes = jpegBytes;

      final response = await httpClient.send(request).timeout(_timeout);
      final body = await response.stream.bytesToString().timeout(_timeout);
      final status = response.statusCode;

      if (status == 402 ||
          status == 404 ||
          status == 405 ||
          status == 501 ||
          status == 503) {
        throw HostedVisionException('unavailable', '$status $body');
      }
      if (status == 401 || status == 403) {
        throw const HostedVisionException('auth');
      }
      if (status == 429) {
        throw const HostedVisionException('rate');
      }
      if (status >= 400) {
        throw HostedVisionException('server', '$status $body');
      }

      final text = _text(body);
      if (text == null || text.trim().isEmpty) {
        throw const HostedVisionException('server', 'empty response');
      }
      return text.trim();
    } on HostedVisionException {
      rethrow;
    } on SocketException {
      throw const HostedVisionException('offline');
    } on http.ClientException {
      throw const HostedVisionException('offline');
    } on TimeoutException {
      throw const HostedVisionException('offline');
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  static String? _text(String body) {
    try {
      final json = jsonDecode(body);
      if (json is Map && json['text'] is String) return json['text'] as String;
    } catch (_) {
      // Not JSON: treated as an empty answer by the caller.
    }
    return null;
  }
}
