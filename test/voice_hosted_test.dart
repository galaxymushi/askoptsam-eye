import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asksam/eye/services/app_settings.dart';
import 'package:asksam/services/voice_concierge_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
  });

  test('voice replies use the hosted brain when the phone has no key', () async {
    final service = VoiceConciergeService.instance;
    expect(AppSettings.instance.isConfigured, isFalse);

    var called = false;
    service.hostedClient = MockClient((request) async {
      called = true;
      expect(request.url.path, '/api/chat');
      expect(request.body, contains('fungua kamera'));
      return http.Response(
        'event: token\ndata: {"delta":"Sawa, "}\n\n'
        'event: token\ndata: {"delta":"nafungua kamera."}\n\n'
        'event: token\ndata: {"delta":" [ACTION:OPEN_EYE_NAVIGATE]"}\n\n'
        'event: done\ndata: {"text":"Sawa, nafungua kamera. '
        '[ACTION:OPEN_EYE_NAVIGATE]"}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });

    final reply = await service.generateVoiceReply('fungua kamera', 'sw');

    expect(called, isTrue);
    expect(reply, isNotNull);
    expect(reply, contains('nafungua kamera'));

    // The action tag still drives navigation, so hands-free mode keeps working
    // without a key.
    final parsed = VoiceConciergeService.extractActionFromReply(reply!);
    expect(parsed.action?.action, ConciergeAction.openEyeNavigate);
  });

  test(
    'a hosted failure leaves voice mode silent instead of crashing',
    () async {
      final service = VoiceConciergeService.instance;
      service.hostedClient = MockClient(
        (_) async => throw http.ClientException('offline'),
      );

      expect(await service.generateVoiceReply('Habari', 'sw'), isNull);
    },
  );
}
