import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:asksam/eye/services/gemini_service.dart';
import 'package:asksam/eye/widgets/eye_voice_bar.dart';
import 'package:asksam/services/voice_concierge_service.dart';

class _FakeNavigator implements ConciergeNavigator {
  String lang = 'sw';
  int eyeNavigateCalls = 0;
  int eyeReadCalls = 0;
  int eyeAskCalls = 0;
  int settingsCalls = 0;
  int libraryCalls = 0;
  int chatCalls = 0;
  String? lastTargetObject;
  final List<String> askedQuestions = [];

  @override
  String get currentLanguage => lang;

  @override
  Future<void> onOpenEyeNavigate({String? targetObject}) async {
    eyeNavigateCalls++;
    lastTargetObject = targetObject;
  }

  @override
  Future<void> onOpenEyeRead() async {
    eyeReadCalls++;
  }

  @override
  Future<void> onOpenEyeAsk() async {
    eyeAskCalls++;
  }

  @override
  Future<void> onOpenSettings() async {
    settingsCalls++;
  }

  @override
  Future<void> onOpenLibrary() async {
    libraryCalls++;
  }

  @override
  Future<void> onOpenChat() async {
    chatCalls++;
  }

  @override
  Future<void> onAskQuestion(
    String question, {
    String? precomputedReply,
  }) async {
    askedQuestions.add(question);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'detects Eye / aEye / AskOptSam wake phrases and rejects false triggers',
    () {
      expect(VoiceConciergeService.isWakePhrase('Eye'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('aEye'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('Hey Eye'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('Hey aEye'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('AskOptSam'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('Hey AskOptSam'), isTrue);
      expect(
        VoiceConciergeService.isWakePhrase('hey ask optsam nisaidie'),
        isTrue,
      );
      expect(VoiceConciergeService.isWakePhrase('ask of sam'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('ask option'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('asko sam'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('hey sam'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('Habari AskOptSam'), isTrue);
      expect(
        VoiceConciergeService.isWakePhrase('habari yako askoptsam'),
        isTrue,
      );
      expect(VoiceConciergeService.isWakePhrase('askop sam'), isTrue);
      expect(VoiceConciergeService.isWakePhrase('ayi'), isTrue);
      // Must NEVER false-trigger on normal Swahili words or background talk
      expect(VoiceConciergeService.isWakePhrase('habari za asubuhi'), isFalse);
      expect(
        VoiceConciergeService.isWakePhrase('habari samahani kaka'),
        isFalse,
      );
      expect(
        VoiceConciergeService.isWakePhrase('samaki ni watamu sana'),
        isFalse,
      );
      expect(
        VoiceConciergeService.isWakePhrase(
          'jana nilienda sokoni kununua matunda mengi sana na kurudi nyumbani',
        ),
        isFalse,
      );
    },
  );

  test('strips wake prefix when command is spoken in one sentence', () {
    expect(
      VoiceConciergeService.stripWakePrefix('Hey AskOptSam fungua aEye'),
      'fungua aEye',
    );
    expect(
      VoiceConciergeService.stripWakePrefix('AskOptSam, macho yangu yanawasha'),
      'macho yangu yanawasha',
    );
  });

  test('classifies navigation, reading, question, and stop commands', () {
    expect(
      VoiceConciergeService.classifyCommand('aEye').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('nipeleke aeye').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('fungua a eye').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('nataka kwenda aeye').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('Fungua kamera niongoze').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('Navigate with camera').action,
      ConciergeAction.openEyeNavigate,
    );
    expect(
      VoiceConciergeService.classifyCommand('Soma maandishi').action,
      ConciergeAction.openEyeRead,
    );
    expect(
      VoiceConciergeService.classifyCommand('Read text').action,
      ConciergeAction.openEyeRead,
    );
    expect(
      VoiceConciergeService.classifyCommand('Nina swali').action,
      ConciergeAction.promptForQuestion,
    );
    expect(
      VoiceConciergeService.classifyCommand('I have a question').action,
      ConciergeAction.promptForQuestion,
    );

    expect(
      VoiceConciergeService.classifyCommand('fungua mipangilio').action,
      ConciergeAction.openSettings,
    );
    expect(
      VoiceConciergeService.classifyCommand('fungua maktaba').action,
      ConciergeAction.openLibrary,
    );
    expect(
      VoiceConciergeService.classifyCommand('rudi mazungumzo').action,
      ConciergeAction.openChat,
    );

    final directSw = VoiceConciergeService.classifyCommand(
      'Macho yangu yanawasha sana nifanye nini?',
    );
    expect(directSw.action, ConciergeAction.askQuestion);
    expect(directSw.question, 'Macho yangu yanawasha sana nifanye nini?');

    final directEn = VoiceConciergeService.classifyCommand(
      'What causes blurry vision at night?',
    );
    expect(directEn.action, ConciergeAction.askQuestion);
    expect(directEn.question, 'What causes blurry vision at night?');

    expect(
      VoiceConciergeService.classifyCommand('Simama').action,
      ConciergeAction.stop,
    );
    expect(
      VoiceConciergeService.classifyCommand('Stop').action,
      ConciergeAction.stop,
    );
  });

  test(
    'VoiceConciergeService routes spoken commands to ConciergeNavigator',
    () async {
      final nav = _FakeNavigator();
      final service = VoiceConciergeService.instance;
      await service.init(nav);

      await service.handleSpokenCommand('aEye');
      expect(nav.eyeNavigateCalls, 1);
      expect(nav.lastTargetObject, isNull);

      await service.handleSpokenCommand('Tafuta mlango');
      expect(nav.eyeNavigateCalls, 2);
      expect(nav.lastTargetObject, 'mlango');

      await service.handleSpokenCommand('Soma maandishi');
      expect(nav.eyeReadCalls, 1);

      await service.handleSpokenCommand('Dalili za mtoto wa jicho ni zipi?');
      expect(nav.askedQuestions, ['Dalili za mtoto wa jicho ni zipi?']);
    },
  );

  test(
    'GeminiService.indicatesLowLight detects darkness in Swahili and English',
    () {
      expect(
        GeminiService.indicatesLowLight('Kuna giza sana chumbani.'),
        isTrue,
      );
      expect(
        GeminiService.indicatesLowLight('The room is too dark to see.'),
        isTrue,
      );
      expect(
        GeminiService.indicatesLowLight('Njia mbele yako iko wazi.'),
        isFalse,
      );
    },
  );

  test('extractActionFromReply parses and strips [ACTION:...] tags', () {
    final nav = VoiceConciergeService.extractActionFromReply(
      'Sawa, nafungua kamera ya aEye sasa. [ACTION:OPEN_EYE_NAVIGATE]',
    );
    expect(nav.spokenText, 'Sawa, nafungua kamera ya aEye sasa.');
    expect(nav.action?.action, ConciergeAction.openEyeNavigate);

    final find = VoiceConciergeService.extractActionFromReply(
      'Natafuta mlango sasa hivi. [ACTION:FIND:mlango]',
    );
    expect(find.spokenText, 'Natafuta mlango sasa hivi.');
    expect(find.action?.action, ConciergeAction.openEyeNavigate);
    expect(find.action?.targetObject, 'mlango');

    final plain = VoiceConciergeService.extractActionFromReply(
      'Macho yanawasha mara nyingi kwa sababu ya ukavu. Je, yanatoka machozi?',
    );
    expect(plain.action, isNull);
  });

  test('parseEyeVoiceCommand handles hands-free blind commands', () {
    expect(
      parseEyeVoiceCommand('washa tochi').type,
      EyeVoiceIntentType.torchOn,
    );
    expect(
      parseEyeVoiceCommand('zima tochi').type,
      EyeVoiceIntentType.torchOff,
    );
    expect(parseEyeVoiceCommand('ongeza kasi').type, EyeVoiceIntentType.faster);
    expect(
      parseEyeVoiceCommand('punguza kasi').type,
      EyeVoiceIntentType.slower,
    );
    expect(
      parseEyeVoiceCommand('elezea tena').type,
      EyeVoiceIntentType.describe,
    );
    expect(parseEyeVoiceCommand('rudia').type, EyeVoiceIntentType.repeat);
    expect(
      parseEyeVoiceCommand('rudi nyumbani').type,
      EyeVoiceIntentType.goHome,
    );
    final find = parseEyeVoiceCommand('tafuta ufunguo');
    expect(find.type, EyeVoiceIntentType.findObject);
    expect(find.argument, 'ufunguo');
    final q = parseEyeVoiceCommand('hii dawa inaisha lini');
    expect(q.type, EyeVoiceIntentType.visualQuestion);
    expect(q.argument, 'hii dawa inaisha lini');
  });
}
