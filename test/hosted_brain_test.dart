import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:asksam/services/hosted_brain.dart';

/// Builds the server-sent-event body the AskOptSam website streams.
String _sse(List<(String, String)> frames) =>
    frames.map((f) => 'event: ${f.$1}\ndata: ${f.$2}\n').join('\n');

void main() {
  test('streams the tokens the website brain sends', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (request) async => http.Response(
          _sse([
            ('meta', '{"sources":[]}'),
            ('token', '{"delta":"Hab"}'),
            ('token', '{"delta":"ari"}'),
            ('done', '{"text":"Habari"}'),
          ]),
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
      ),
    );

    final chunks = await brain.stream(message: 'Habari', lang: 'sw').toList();

    expect(chunks, ['Hab', 'ari']);
  });

  test('falls back to the done payload when no token arrived', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (request) async =>
            http.Response(_sse([('done', '{"text":"Jibu kamili"}')]), 200),
      ),
    );

    expect(await brain.complete(message: 'Habari'), 'Jibu kamili');
  });

  test('sends message, history and language to /api/chat', () async {
    late http.Request captured;
    final brain = HostedBrain(
      baseUrl: 'https://example.test/',
      client: MockClient((request) async {
        captured = request;
        return http.Response(_sse([('done', '{"text":"ok"}')]), 200);
      }),
    );

    await brain.complete(
      message: 'Macho yanauma',
      prior: [
        {'role': 'user', 'content': 'Habari'},
        {'role': 'assistant', 'content': 'Habari yako'},
      ],
      lang: 'en',
    );

    expect(captured.url.toString(), 'https://example.test/api/chat');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['message'], 'Macho yanauma');
    expect(body['lang'], 'en');
    expect(body['history'], hasLength(2));
  });

  test('maps HTTP failures to the chat error kinds', () async {
    Future<HostedBrainException> failWith(int status) async {
      final brain = HostedBrain(
        baseUrl: 'https://example.test',
        client: MockClient((_) async => http.Response('nope', status)),
      );
      try {
        await brain.complete(message: 'Habari');
        fail('expected a HostedBrainException');
      } on HostedBrainException catch (error) {
        return error;
      }
    }

    expect((await failWith(401)).kind, 'auth');
    expect((await failWith(403)).kind, 'auth');
    expect((await failWith(429)).kind, 'rate');
    expect((await failWith(500)).kind, 'server');
  });

  test('a dropped connection reads as offline', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient((_) async => throw http.ClientException('no route')),
    );

    await expectLater(
      brain.complete(message: 'Habari'),
      throwsA(
        isA<HostedBrainException>().having((e) => e.kind, 'kind', 'offline'),
      ),
    );
  });

  test('an error event carries the server message', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          _sse([('error', '{"message":"model overloaded"}')]),
          200,
        ),
      ),
    );

    await expectLater(
      brain.complete(message: 'Habari'),
      throwsA(
        isA<HostedBrainException>()
            .having((e) => e.kind, 'kind', 'server')
            .having((e) => e.detail, 'detail', 'model overloaded'),
      ),
    );
  });

  test('source markers are removed even across token boundaries', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          _sse([
            ('token', '{"delta":"Afya ya macho ni muhimu."}'),
            ('token', '{"delta":" Uchunguzi [S"}'),
            ('token', '{"delta":"2] husaidia"}'),
            ('token', '{"delta":" kugundua [S1, S3] mapema."}'),
            ('done', '{"text":"ignored"}'),
          ]),
          200,
        ),
      ),
    );

    final answer = await brain.complete(message: 'Afya ya macho?');

    expect(
      answer,
      'Afya ya macho ni muhimu. Uchunguzi husaidia kugundua mapema.',
    );
    expect(answer, isNot(contains('[S')));
  });

  test('removing markers keeps navigation tags intact', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          _sse([
            ('token', '{"delta":"Sawa [S1], nafungua kamera."}'),
            ('token', '{"delta":" [ACTION:OPEN_EYE_NAVIGATE]"}'),
            ('done', '{"text":"x"}'),
          ]),
          200,
        ),
      ),
    );

    final answer = await brain.complete(message: 'fungua kamera');

    expect(answer, contains('[ACTION:OPEN_EYE_NAVIGATE]'));
    expect(answer, isNot(contains('[S1]')));
  });

  test('the done payload is cleaned when no token arrived', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          _sse([('done', '{"text":"Jibu kamili [S2]."}')]),
          200,
        ),
      ),
    );

    expect(await brain.complete(message: 'Habari'), 'Jibu kamili.');
  });

  test('a marker cut off at the end leaves no stray bracket', () async {
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient(
        (_) async => http.Response(
          _sse([
            ('token', '{"delta":"Uoni ni muhimu ["}'),
            ('done', '{"text":"Uoni ni muhimu ["}'),
          ]),
          200,
        ),
      ),
    );

    expect(await brain.complete(message: 'Habari'), 'Uoni ni muhimu');
  });

  test('an empty message is rejected before it leaves the phone', () async {
    var called = false;
    final brain = HostedBrain(
      baseUrl: 'https://example.test',
      client: MockClient((_) async {
        called = true;
        return http.Response('', 200);
      }),
    );

    await expectLater(
      brain.complete(message: '   '),
      throwsA(isA<HostedBrainException>()),
    );
    expect(called, isFalse);
  });

  test('production points at the AskOptSam website', () {
    expect(HostedBrain.instance.chatUri.path, '/api/chat');
    expect(HostedBrain.instance.chatUri.host, contains('askoptsam'));
  });
}
