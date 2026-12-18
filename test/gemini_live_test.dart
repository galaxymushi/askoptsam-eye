import 'package:flutter_test/flutter_test.dart';
import 'package:asksam/services/gemini_live_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GeminiLiveService Tests', () {
    final live = GeminiLiveService.instance;

    setUp(() {
      live.disconnect();
    });

    test('Initial status is disconnected', () {
      expect(live.status, equals(GeminiLiveStatus.disconnected));
      expect(live.isConnected, isFalse);
    });

    test(
      'Builds clientContent turn frame with user turn and turnComplete true',
      () {
        final frame = live.buildTurnFrameForTesting('Macho yangu yanauma sana');
        expect(frame, contains('clientContent'));
        final clientContent = frame['clientContent'] as Map<String, dynamic>;
        expect(clientContent['turnComplete'], isTrue);

        final turns = clientContent['turns'] as List;
        expect(turns.length, equals(1));
        final firstTurn = turns.first as Map<String, dynamic>;
        expect(firstTurn['role'], equals('user'));
        final parts = firstTurn['parts'] as List;
        expect(parts.first['text'], equals('Macho yangu yanauma sana'));
      },
    );

    test('Interrupt resets speaking state and clears playback queue', () {
      live.interrupt();
      expect(live.isSpeakingNotifier.value, isFalse);
    });
  });
}
