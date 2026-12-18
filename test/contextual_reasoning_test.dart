import 'package:flutter_test/flutter_test.dart';
import 'package:asksam/services/contextual_reasoning_engine.dart';
import 'package:asksam/eye/services/camera_motion_tracker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ContextualReasoningEngine Tests', () {
    final engine = ContextualReasoningEngine.instance;

    setUp(() {
      engine.reset();
    });

    test('Infers clinical consultation goal from symptoms', () {
      engine.updateFromUserInput(
        'Macho yangu yanauma na kutoa machozi tangu asubuhi',
      );
      final model = engine.currentModel;
      expect(model.goal, equals(UserGoal.clinicalConsultation));
      expect(model.symptomsReported, contains('maumivu'));
      expect(model.symptomsReported, contains('kutoa machozi'));
    });

    test('Infers mobility navigation goal from walking intent', () {
      engine.updateFromUserInput('Nisaidie kutembea nifike sebuleni');
      expect(engine.currentModel.goal, equals(UserGoal.mobilityNavigation));
    });

    test('Infers document reading goal from reading intent', () {
      engine.updateFromUserInput(
        'Nisomee maandishi yaliyopo kwenye chupa hii ya dawa',
      );
      expect(engine.currentModel.goal, equals(UserGoal.documentReading));
    });

    test('Infers object search goal and target object', () {
      engine.updateFromUserInput('Wapi miwani yangu');
      expect(engine.currentModel.goal, equals(UserGoal.objectSearch));
      expect(engine.currentModel.targetObject, equals('miwani yangu'));
    });

    test('Generates proactive suggestion when hazard is detected', () {
      engine.updateFromVisualObservation(
        sceneSummary: 'Ngazi zipo mbele',
        detectedHazard: 'Ngazi za kushuka',
      );

      final suggestionSw = engine.generateProactiveSuggestion(lang: 'sw');
      expect(
        suggestionSw,
        contains('Tahadhari: Kuna kizuizi kimetambuliwa mbele yako'),
      );

      final suggestionEn = engine.generateProactiveSuggestion(lang: 'en');
      expect(suggestionEn, contains('Attention: Hazard detected nearby'));
    });

    test('Generates proactive coaching in dark conditions', () {
      engine.updateFromVisualObservation(
        sceneSummary: 'Chumba kina giza totoro',
        isLowLight: true,
      );

      final suggestionSw = engine.generateProactiveSuggestion(lang: 'sw');
      expect(suggestionSw, contains('Mazingira yana giza. Nimewasha tochi'));

      final suggestionEn = engine.generateProactiveSuggestion(lang: 'en');
      expect(
        suggestionEn,
        contains('The scene is quite dark. I have turned on the flashlight'),
      );
    });

    test(
      'Generates proactive suggestion when user reports pain and blurriness',
      () {
        engine.updateFromUserInput('Macho yana maumivu makali na naona ukungu');
        final suggestion = engine.generateProactiveSuggestion(lang: 'sw');
        expect(suggestion, contains('usisugue macho yako'));
        expect(suggestion, contains('Optsam Eye Care'));
      },
    );

    test('Produces rich JARVIS system context block with telemetry', () {
      engine.updateFromUserInput('Naelekea mlangoni');
      CameraMotionTracker.instance.simulateMovementForTesting(
        direction: CameraMoveDirection.left,
        hasSceneMotion: false,
      );

      final contextBlock = engine.getSystemContextBlock('en');
      expect(contextBlock, contains('JARVIS Real-Time Contextual Telemetry:'));
      expect(contextBlock, contains('The camera has moved towards the left'));
      expect(contextBlock, contains('mobilityNavigation'));
    });
  });
}
