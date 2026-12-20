import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'config.dart';
import 'screens/consent_screen.dart';
import 'eye/services/app_settings.dart';
import 'eye/services/speech_service.dart';
import 'l10n.dart';
import 'screens/app_shell.dart';
import 'screens/welcome_screen.dart';
import 'services/auth_service.dart';
import 'services/chat_store.dart';
import 'services/local_notifications.dart';
import 'services/settings_controller.dart';
import 'services/telemetry_service.dart';
import 'theme.dart';
import 'widgets/ui.dart';
import 'widgets/update_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (AppConfig.firebaseConfigured) {
    try {
      await Firebase.initializeApp(options: AppConfig.firebaseOptions);
    } catch (error) {
      debugPrint('Firebase initialization failed: $error');
    }
  }
  AppConfig.logMode();

  // Initialize Eye 0.3.3 settings and voice engine.
  await AppSettings.instance.load();
  await SpeechService.instance.init();
  await SpeechService.instance.setRate(AppSettings.instance.speechRate);

  // Sets up real status-bar notifications (channel + Android 13 permission)
  // before the first frame so nothing posted later is silently dropped.
  await LocalNotifications.instance.init();

  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs);
  final auth = await createAuthService();
  final state = AppState(
    settings: settings,
    auth: auth,
    store: createChatStore(cloud: auth.isCloud),
  );
  state.restoreSession();

  // Crash reports (only sent when the user allowed them in consent).
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    TelemetryService.instance.recordCrash(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    TelemetryService.instance.recordCrash(error, stack);
    return false;
  };

  runApp(AskOptSamApp(state: state));

  // Ask for the Android 13+ notification permission only once the first
  // frame is up, so the system dialog never covers a blank window.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    LocalNotifications.instance.requestPermission();
  });
}

class AskOptSamApp extends StatelessWidget {
  const AskOptSamApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: AnimatedBuilder(
        animation: Listenable.merge([state, state.settings]),
        builder: (context, _) {
          return L10nScope(
            strings: Strings(state.settings.language),
            child: MaterialApp(
              title: 'AskOptSam',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: state.settings.themeMode,
              builder: (context, child) =>
                  UpdateGate(child: child ?? const SizedBox.shrink()),
              home: const RootGate(),
            ),
          );
        },
      ),
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.ready) return const SplashScreen();
    if (app.user == null) return const WelcomeScreen();
    if (!AppSettings.instance.consentDone) {
      return const ConsentScreen(firstRun: true);
    }
    return const AppShell();
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppColors.darkPage : AppColors.splash,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandLogo(size: 160),
            const SizedBox(height: 18),
            Text(
              'AskOptSam',
              style: AppType.heading(
                26,
                FontWeight.w800,
                isDark ? AppColors.darkText : AppColors.navy,
              ),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                valueColor: AlwaysStoppedAnimation(
                  isDark ? const Color(0xFF2E6BFF) : AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
