import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the Play Store requirements that live in the repo rather than in
/// application code. If one of these regresses, the app can be rejected
/// (or suspended) on upload, so the test should fail loudly first.
void main() {
  test('manifest declares no Play-restricted permissions', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    for (final permission in [
      'android.permission.SYSTEM_ALERT_WINDOW',
      'android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS',
      'android.permission.USE_FULL_SCREEN_INTENT',
      'android.permission.REQUEST_INSTALL_PACKAGES',
    ]) {
      expect(
        manifest.contains(permission),
        isFalse,
        reason:
            '$permission is restricted by Play and is not needed by the app.',
      );
    }
  });

  test('health data is excluded from cloud backup', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest.contains('android:allowBackup="false"'), isTrue);
    expect(
      File('android/app/src/main/res/xml/data_extraction_rules.xml')
          .existsSync(),
      isTrue,
    );
  });

  test('release builds shrink, shrink resources and keep proguard rules', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle.contains('isMinifyEnabled = true'), isTrue);
    expect(gradle.contains('isShrinkResources = true'), isTrue);
    expect(File('android/app/proguard-rules.pro').existsSync(), isTrue);
  });

  test('the Play build disables the in-app self updater', () {
    final script = File('tool/build_play.ps1').readAsStringSync();
    expect(script.contains('UPDATE_CHANNEL=play'), isTrue);
    expect(script.contains('--obfuscate'), isTrue);
    expect(script.contains('--split-debug-info'), isTrue);
  });

  test('settings exposes account deletion', () {
    final settings = File('lib/screens/settings_screen.dart')
        .readAsStringSync();
    expect(settings.contains("t.get('deleteAccount')"), isTrue);
    expect(settings.contains('deleteAccount('), isTrue);
  });

  test('no AI API key is compiled into the app', () {
    // A key shipped in the APK can be extracted and billed to the owner.
    final patterns = <RegExp>[
      RegExp('QVEuQWI4'), // base64 of the old "AQ.Ab8RN..." Gemini key
      RegExp(r'''['"]AQ\.[A-Za-z0-9_-]{10,}'''),
      RegExp('_encodedOriginalKey'),
      RegExp('builtInApiKey'),
      RegExp('buildTimeApiKey'),
      // No key may be injected at build time either: the app reads none.
      RegExp('GEMINI_API_KEY'),
    ];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final pattern in patterns) {
        expect(
          pattern.hasMatch(source),
          isFalse,
          reason: '${file.path} looks like it embeds an API key.',
        );
      }
    }
  });

  test('chat history and AI memory are encrypted at rest', () {
    final chat = File('lib/services/chat_store.dart').readAsStringSync();
    expect(chat.contains('_cipher.encrypt'), isTrue);
    expect(chat.contains('_cipher.tryDecrypt'), isTrue);

    final memory = File('lib/services/ai_memory.dart').readAsStringSync();
    expect(memory.contains('_cipher.encrypt'), isTrue);
    expect(memory.contains('LocalCipher'), isTrue);

    expect(File('lib/services/local_cipher.dart').existsSync(), isTrue);
  });
}
