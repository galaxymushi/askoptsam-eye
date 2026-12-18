import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:asksam/services/hosted_vision.dart';

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

HostedVision _brain(MockClient client) =>
    HostedVision(baseUrl: 'https://example.test/', client: client);

void main() {
  test(
    'posts the raw JPEG with the question and language in headers',
    () async {
      late http.Request captured;
      final vision = _brain(
        MockClient((request) async {
          captured = request;
          return http.Response('{"text":"Kiti kimoja mbele yako."}', 200);
        }),
      );

      final answer = await vision.describe(
        jpegBytes: _jpeg,
        question: 'Nini kiko mbele? / what is ahead',
        lang: 'sw',
      );

      expect(answer, 'Kiti kimoja mbele yako.');
      expect(captured.url.toString(), 'https://example.test/api/image');
      expect(captured.method, 'POST');
      expect(captured.headers['Content-Type'], startsWith('image/jpeg'));
      expect(captured.headers['X-Lang'], 'sw');
      // ASCII-safe header, decoded back to the original question.
      expect(
        Uri.decodeComponent(captured.headers['X-Question']!),
        'Nini kiko mbele? / what is ahead',
      );
      // Raw bytes, not base64.
      expect(captured.bodyBytes, _jpeg);
    },
  );

  test('a deployment without image support reads as unavailable', () async {
    for (final status in [402, 404, 405, 501, 503]) {
      final vision = _brain(
        MockClient((_) async => http.Response('{"error":{}}', status)),
      );
      await expectLater(
        vision.describe(jpegBytes: _jpeg, question: 'Nini?'),
        throwsA(
          isA<HostedVisionException>().having(
            (e) => e.kind,
            'kind',
            'unavailable',
          ),
        ),
        reason: 'HTTP $status must not surface as a network error',
      );
    }
  });

  test('maps the remaining HTTP failures to UI-friendly kinds', () async {
    Future<HostedVisionException> failWith(int status) async {
      final vision = _brain(
        MockClient((_) async => http.Response('nope', status)),
      );
      try {
        await vision.describe(jpegBytes: _jpeg, question: 'Nini?');
        fail('expected an exception');
      } on HostedVisionException catch (error) {
        return error;
      }
    }

    expect((await failWith(401)).kind, 'auth');
    expect((await failWith(403)).kind, 'auth');
    expect((await failWith(429)).kind, 'rate');
    expect((await failWith(500)).kind, 'server');
  });

  test('a dropped connection reads as offline', () async {
    final vision = _brain(
      MockClient((_) async => throw http.ClientException('no route')),
    );

    await expectLater(
      vision.describe(jpegBytes: _jpeg, question: 'Nini?'),
      throwsA(
        isA<HostedVisionException>().having((e) => e.kind, 'kind', 'offline'),
      ),
    );
  });

  test('a 200 without text is a server error, not an empty answer', () async {
    final vision = _brain(
      MockClient((_) async => http.Response('{"ok":true}', 200)),
    );

    await expectLater(
      vision.describe(jpegBytes: _jpeg, question: 'Nini?'),
      throwsA(
        isA<HostedVisionException>().having((e) => e.kind, 'kind', 'server'),
      ),
    );
  });

  test('an empty frame is rejected before it leaves the phone', () async {
    var called = false;
    final vision = _brain(
      MockClient((_) async {
        called = true;
        return http.Response('{"text":"x"}', 200);
      }),
    );

    await expectLater(
      vision.describe(jpegBytes: Uint8List(0), question: 'Nini?'),
      throwsA(isA<HostedVisionException>()),
    );
    expect(called, isFalse);
  });

  test('the endpoint sits next to the chat endpoint', () {
    expect(HostedVision.instance.imageUri.path, '/api/image');
    expect(HostedVision.instance.imageUri.host, contains('askoptsam'));
  });
}
