import 'package:flutter/material.dart';

import '../config.dart';
import '../eye/services/speech_service.dart';
import '../l10n.dart';
import '../services/update_service.dart';
import '../services/voice_concierge_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'chat_screen.dart';
import 'eye_assistant_screen.dart';
import 'library_screen.dart';
import 'settings_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell>
    with WidgetsBindingObserver
    implements ConciergeNavigator {
  int _index = 0;
  final _libraryKey = GlobalKey<LibraryScreenState>();
  final _chatKey = GlobalKey<ChatScreenState>();
  final _eyeKey = GlobalKey<EyeAssistantScreenState>();

  @override
  String get currentLanguage {
    if (!mounted) return 'sw';
    return L10nScope.of(context).language;
  }

  @override
  Future<void> onOpenEyeNavigate({String? targetObject}) async {
    if (!mounted) return;
    setTab(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _eyeKey.currentState?.openCamera(
        EyeCameraAction.elezea,
        autoStart: true,
        targetObject: targetObject,
      );
    });
  }

  @override
  Future<void> onOpenEyeRead() async {
    if (!mounted) return;
    setTab(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _eyeKey.currentState?.openCamera(EyeCameraAction.soma, autoStart: true);
    });
  }

  @override
  Future<void> onOpenEyeAsk() async {
    if (!mounted) return;
    setTab(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _eyeKey.currentState?.openCamera(EyeCameraAction.uliza, autoStart: true);
    });
  }

  @override
  Future<void> onOpenSettings() async {
    if (!mounted) return;
    setTab(3);
  }

  @override
  Future<void> onOpenLibrary() async {
    if (!mounted) return;
    setTab(2);
  }

  @override
  Future<void> onOpenChat() async {
    if (!mounted) return;
    setTab(0);
  }

  @override
  Future<void> onAskQuestion(
    String question, {
    String? precomputedReply,
  }) async {
    if (!mounted) return;
    if (precomputedReply != null && precomputedReply.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _chatKey.currentState?.recordVoiceTurn(question, precomputedReply);
      });
      return;
    }
    setTab(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _chatKey.currentState?.askFromVoiceConcierge(question);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Eye speech stays strictly silent until the user specifically switches to the Eye tab
    SpeechService.instance.isEyeTabActive = false;
    SpeechService.instance.stop();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (AppConfig.selfUpdateEnabled) {
        UpdateService.instance.checkForUpdate();
      }
      VoiceConciergeService.instance.init(this);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SpeechService.instance.isEyeTabActive = false;
    SpeechService.instance.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      SpeechService.instance.stop();
    }
  }

  void setTab(int index) {
    final previous = _index;
    setState(() => _index = index);

    if (index == 1) {
      // User entered Eye tab: pause passive wake listener so aEye has
      // exclusive camera & mic control.
      VoiceConciergeService.instance.setPassiveWakeAllowed(false);
      SpeechService.instance.isEyeTabActive = true;
      if (previous != 1) {
        _eyeKey.currentState?.onTabActivated();
      }
    } else {
      // User is on another tab (Chat, Library, Settings)
      SpeechService.instance.isEyeTabActive = false;
      if (previous == 1) {
        _eyeKey.currentState?.onTabDeactivated();
        SpeechService.instance.stop();
      }
      VoiceConciergeService.instance.setPassiveWakeAllowed(true);
    }

    if (index == 2) _libraryKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _index,
            children: [
              ChatScreen(
                key: _chatKey,
                embedded: true,
                onOpenEye: () => setTab(1),
              ),
              EyeAssistantScreen(key: _eyeKey),
              LibraryScreen(key: _libraryKey),
              const SettingsScreen(),
            ],
          ),
          ListenableBuilder(
            listenable: VoiceConciergeService.instance,
            builder: (context, _) {
              if (!VoiceConciergeService.instance.isActive) {
                return const SizedBox.shrink();
              }
              return const _VoiceConciergeOverlay();
            },
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<AppRelease?>(
            valueListenable: UpdateService.instance.updateNotifier,
            builder: (context, release, _) {
              if (release == null) return const SizedBox.shrink();
              return _PersistentUpdateBottomBar(
                release: release,
                onDownload: () => UpdateService.instance.openDownload(release),
                onDismiss: () => UpdateService.instance.dismissUpdate(),
              );
            },
          ),
          AppBottomNav(index: _index, onSelect: setTab),
        ],
      ),
      backgroundColor: AppColors.page,
    );
  }
}

class _PersistentUpdateBottomBar extends StatelessWidget {
  const _PersistentUpdateBottomBar({
    required this.release,
    required this.onDownload,
    required this.onDismiss,
  });

  final AppRelease release;
  final VoidCallback onDownload;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isSw = t.language == 'sw';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0xFF0F172A), Color(0xFF1E3A8A)]
              : const [Color(0xFF0038A8), Color(0xFF0A5FF2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, -2),
          ),
        ],
        border: const Border(
          top: BorderSide(color: Color(0x33FFFFFF), width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.system_update_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        isSw
                            ? 'Toleo Jipya ${release.version}'
                            : 'New Version ${release.version}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00C853),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          isSw ? 'MPYA' : 'NEW',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    isSw
                        ? 'Bofya kupakua sasisho hili sasa'
                        : 'Tap to download this update now',
                    style: TextStyle(
                      color: Colors.white.withAlpha(210),
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            ElevatedButton.icon(
              onPressed: onDownload,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00C853),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 2,
              ),
              icon: const Icon(Icons.download_rounded, size: 15),
              label: Text(
                isSw ? 'PAKUA' : 'DOWNLOAD',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: Colors.white.withAlpha(180),
              ),
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              tooltip: isSw ? 'Funga' : 'Dismiss',
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceConciergeOverlay extends StatefulWidget {
  const _VoiceConciergeOverlay();

  @override
  State<_VoiceConciergeOverlay> createState() => _VoiceConciergeOverlayState();
}

class _VoiceConciergeOverlayState extends State<_VoiceConciergeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final concierge = VoiceConciergeService.instance;
    final t = L10nScope.of(context);
    final isSw = t.language == 'sw';

    return Material(
      color: Colors.black.withValues(alpha: 0.90),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.4),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'AskOptSam AI',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: isSw ? 'Funga' : 'Close',
                    onPressed: concierge.cancelSession,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              ValueListenableBuilder<ConciergeState>(
                valueListenable: concierge.state,
                builder: (context, mode, _) {
                  final isListening = mode == ConciergeState.listening;
                  final isSpeaking = mode == ConciergeState.speaking;

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (isSpeaking) {
                        concierge.bargeInAndListen();
                      } else if (isListening &&
                          concierge.lastHeard.value.trim().isNotEmpty) {
                        concierge.handleSpokenCommand(
                          concierge.lastHeard.value.trim(),
                        );
                      }
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedBuilder(
                          animation: _animController,
                          builder: (context, _) {
                            final pulse = _animController.value;
                            return Container(
                              height: 100,
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: List.generate(15, (index) {
                                  final offset = (index - 7).abs() / 7.0;
                                  final activeHeight = isListening
                                      ? (20 +
                                            (1.0 - offset) *
                                                55 *
                                                (0.6 + 0.4 * pulse))
                                      : (isSpeaking
                                            ? (16 +
                                                  (1.0 - offset) *
                                                      40 *
                                                      (0.5 + 0.5 * (1 - pulse)))
                                            : 12.0);
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2.5,
                                    ),
                                    width: 4.5,
                                    height: activeHeight,
                                    decoration: BoxDecoration(
                                      color: isListening
                                          ? const Color(0xFF69F0AE)
                                          : (isSpeaking
                                                ? const Color(0xFF90CAF9)
                                                : Colors.white38),
                                      borderRadius: BorderRadius.circular(999),
                                      boxShadow: isListening
                                          ? [
                                              BoxShadow(
                                                color: const Color(0xFF00C853)
                                                    .withValues(alpha: 0.5),
                                                blurRadius: 8,
                                              ),
                                            ]
                                          : null,
                                    ),
                                  );
                                }),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isSpeaking
                              ? (isSw
                                    ? 'Gusa popote kukatisha na kuongea'
                                    : 'Tap anywhere to interrupt and speak')
                              : (isSw
                                    ? 'Inasikiliza sauti yako...'
                                    : 'Listening to your voice...'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              ValueListenableBuilder<String>(
                valueListenable: concierge.statusMessage,
                builder: (context, msg, _) => Text(
                  msg,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: AppType.display,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              ValueListenableBuilder<String>(
                valueListenable: concierge.lastHeard,
                builder: (context, heard, _) {
                  if (heard.isEmpty) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF69F0AE),
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      '"$heard"',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF69F0AE),
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                },
              ),
              const Spacer(),
              SizedBox(
                height: 64,
                child: ElevatedButton.icon(
                  onPressed: () => concierge.handleSpokenCommand('aEye'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E88E5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  icon: const Icon(Icons.visibility_rounded, size: 28),
                  label: Text(
                    isSw
                        ? 'Nenda aEye (Kamera)'
                        : 'Go to aEye (Camera Navigation)',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 62,
                child: ElevatedButton.icon(
                  onPressed: () => concierge.handleSpokenCommand('uliza swali'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  icon: const Icon(Icons.question_answer_rounded, size: 26),
                  label: Text(
                    isSw ? 'Uliza AskOptSam Swali' : 'Ask AskOptSam a Question',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: concierge.cancelSession,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  icon: const Icon(Icons.stop_circle_outlined, size: 24),
                  label: Text(
                    isSw ? 'Simamisha' : 'Stop',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
