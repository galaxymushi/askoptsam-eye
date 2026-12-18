import 'package:flutter_test/flutter_test.dart';
import 'package:asksam/eye/services/camera_motion_tracker.dart';
import 'package:asksam/eye/services/gemini_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CameraMotionTracker Tests', () {
    final tracker = CameraMotionTracker.instance;

    test('Initial state is stationary with no movement', () {
      final state = tracker.currentState;
      expect(state.direction, equals(CameraMoveDirection.none));
      expect(state.source, equals(MotionSource.stationary));
      expect(state.hasSceneMotion, isFalse);
    });

    test('Detects Camera Move Left with English and Swahili output', () {
      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.left,
        hasSceneMotion: false,
      );

      final state = tracker.currentState;
      expect(state.direction, equals(CameraMoveDirection.left));
      expect(state.source, equals(MotionSource.cameraMovement));
      expect(
        state.describe(lang: 'en'),
        equals('The camera has moved towards the left.'),
      );
      expect(
        state.describe(lang: 'sw'),
        equals('Kamera imegeukia upande wa kushoto.'),
      );
    });

    test('Detects Camera Move Right with scene motion simultaneously', () {
      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.right,
        hasSceneMotion: true,
      );

      final state = tracker.currentState;
      expect(state.direction, equals(CameraMoveDirection.right));
      expect(state.source, equals(MotionSource.both));
      expect(
        state.describe(lang: 'en'),
        equals(
          'The camera has moved towards the right. I can also detect movement within the current field of view.',
        ),
      );
      expect(
        state.describe(lang: 'sw'),
        equals(
          'Kamera imegeukia upande wa kulia. Pia ninatambua mwendo ndani ya uwanja wa sasa wa maono.',
        ),
      );
    });

    test('Detects Camera Move Left with scene motion matching user requirement example', () {
      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.left,
        hasSceneMotion: true,
      );

      final state = tracker.currentState;
      expect(state.direction, equals(CameraMoveDirection.left));
      expect(state.source, equals(MotionSource.both));
      expect(
        state.describe(lang: 'en'),
        equals(
          'The camera has moved towards the left. I can also detect movement within the current field of view.',
        ),
      );
    });

    test('Detects Camera Tilting Upward and Downward', () {
      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.upward,
        hasSceneMotion: false,
      );
      expect(
        tracker.currentState.describe(lang: 'en'),
        equals('The camera has tilted upward.'),
      );
      expect(
        tracker.currentState.describe(lang: 'sw'),
        equals('Kamera imeinuliwa juu.'),
      );

      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.downward,
        hasSceneMotion: false,
      );
      expect(
        tracker.currentState.describe(lang: 'en'),
        equals('The camera has tilted downward.'),
      );
      expect(
        tracker.currentState.describe(lang: 'sw'),
        equals('Kamera imeelekezwa chini.'),
      );
    });

    test('Detects Scene Motion alone while camera is steady', () {
      tracker.simulateMovementForTesting(
        direction: CameraMoveDirection.none,
        hasSceneMotion: true,
      );

      final state = tracker.currentState;
      expect(state.direction, equals(CameraMoveDirection.none));
      expect(state.source, equals(MotionSource.sceneMovement));
      expect(
        state.describe(lang: 'en'),
        equals(
          'The camera is steady, but I detect movement within the field of view.',
        ),
      );
      expect(
        state.describe(lang: 'sw'),
        equals(
          'Kamera imetulia, lakini ninatambua mwendo ndani ya uwanja wa maono.',
        ),
      );
    });

    test(
      'Correctly identifies camera movement queries in English and Swahili',
      () {
        expect(
          GeminiService.isCameraMovementQuery(
            'What is happening with the camera?',
          ),
          isTrue,
        );
        expect(
          GeminiService.isCameraMovementQuery('Where did the camera move?'),
          isTrue,
        );
        expect(
          GeminiService.isCameraMovementQuery('Kamera inaenda wapi?'),
          isTrue,
        );
        expect(
          GeminiService.isCameraMovementQuery('Mwelekeo wa kamera ni upi?'),
          isTrue,
        );
        expect(
          GeminiService.isCameraMovementQuery('Je kamera inamove?'),
          isTrue,
        );
        expect(
          GeminiService.isCameraMovementQuery('How many steps to the door?'),
          isFalse,
        );
      },
    );
  });
}
