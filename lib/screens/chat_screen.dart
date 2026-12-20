import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../content/citations.dart';
import '../eye/services/app_settings.dart';
import '../eye/services/speech_service.dart';
import '../l10n.dart';
import '../models.dart';
import '../services/ai_memory.dart';
import '../services/ai_service.dart';
import '../services/daily_intelligence_service.dart';
import '../services/notification_store.dart';
import '../services/settings_controller.dart';
import '../services/telemetry_service.dart';
import '../services/update_service.dart';
import '../services/voice_concierge_service.dart';
import '../theme.dart';
import '../widgets/sources_strip.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    this.session,
    this.embedded = false,
    this.initialPrompt,
    this.onOpenEye,
  });

  final ChatSession? session;
  final bool embedded;
  final String? initialPrompt;
  final VoidCallback? onOpenEye;

  @override
  State<ChatScreen> createState() => ChatScreenState();
}

class ChatScreenState extends State<ChatScreen> {
  late ChatSession _session;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  List<ChatSession> _sessions = [];
  bool _loadingSessions = false;
  String _memoryContext = '';
  int _memoryFactCount = 0;

  bool _sending = false;
  bool _typing = false;
  bool _offline = false;
  String? _errorCard; // localized copy shown under a failed send
  String? _pendingText; // last user text that needs retrying
  DailyBriefing _dailyBriefing = DailyIntelligenceService.seedForDay(
    DateTime.now(),
  );

  @override
  void initState() {
    super.initState();
    _session =
        widget.session ??
        ChatSession(
          id: _newId(),
          title: '',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          messages: [],
        );
    _initIntelligenceAndUpdates();
    _loadSessions();
    _loadMemory();
    final prompt = widget.initialPrompt;
    if (prompt != null && prompt.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _send(prompt);
      });
    }
  }

  Future<void> _initIntelligenceAndUpdates() async {
    final cachedDaily = await DailyIntelligenceService.instance.loadToday();
    if (!mounted) return;
    setState(() {
      _dailyBriefing = cachedDaily;
    });
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    if (uid == null) return;
    final briefing = await DailyIntelligenceService.instance.syncDailyNotice(
      uid,
      language: app.settings.language,
      includeDailyTip: app.settings.notifyTips,
    );
    await UpdateService.instance.syncUpdateNotice(
      uid,
      language: app.settings.language,
      notifyUpdates: app.settings.notifyUpdates,
    );
    if (!mounted) return;
    setState(() {
      _dailyBriefing = briefing;
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(99999)}';

  String get _uid => AppScope.read(context).user?.uid ?? 'guest';

  bool get _empty => _session.messages.isEmpty;

  /// Conversation history lives here now (drawer), not in the Library.
  Future<void> _loadSessions() async {
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    if (uid == null) return;
    if (mounted) setState(() => _loadingSessions = true);
    try {
      final sessions = await app.store.load(uid);
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _loadingSessions = false;
      });
    } catch (error) {
      debugPrint('Could not load chats: $error');
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _loadMemory() async {
    try {
      final facts = await AiMemoryStore.instance.loadFacts(_uid);
      if (!mounted) return;
      final lang = AppScope.read(context).settings.language;
      setState(() {
        _memoryFactCount = facts.length;
        _memoryContext = AppSettings.instance.memoryEnabled
            ? AiMemoryStore.contextBlock(facts, lang)
            : '';
      });
    } catch (error) {
      debugPrint('Could not load AI memory: $error');
    }
  }

  void _openSession(ChatSession session) {
    if (_sending) return;
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      Navigator.of(context).pop();
    }
    setState(() {
      _session = session;
      _offline = false;
      _errorCard = null;
      _pendingText = null;
      _typing = false;
    });
    _input.clear();
    _scrollToEnd(animate: false);
  }

  Future<void> _renameSession(ChatSession session) async {
    final t = L10nScope.of(context);
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    if (uid == null) return;
    final controller = TextEditingController(text: session.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(t.get('renameChat')),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.get('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(t.get('rename')),
          ),
        ],
      ),
    );
    if (title != null && title.isNotEmpty) {
      await app.store.rename(uid, session.id, title);
      session.title = title;
      await _loadSessions();
    }
  }

  Future<void> _deleteSession(ChatSession session) async {
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    if (uid == null) return;
    await app.store.delete(uid, session.id);
    if (session.id == _session.id) startNewChat();
    await _loadSessions();
  }

  Future<void> _openAiSettings() async {
    // Capture eagerly: the sheet builder must not look ancestors up through
    // this screen's context when it rebuilds later.
    final settings = AppScope.read(context).settings;
    final uid = _uid;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AiSettingsSheet(
        memoryFactCount: _memoryFactCount,
        onMemoryChanged: _loadMemory,
        settings: settings,
        uid: uid,
      ),
    );
    await _loadMemory();
    if (mounted) setState(() {});
  }

  void _scrollToEnd({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      if (animate) {
        _scroll.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _scroll.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    if (_session.title.isEmpty) {
      final userMessages = _session.messages.where((m) => m.isUser).toList();
      final firstUser = userMessages.isEmpty ? '' : userMessages.first.text;
      _session.title = firstUser.trim().replaceAll('\n', ' ');
      if (_session.title.length > 44) {
        _session.title = '${_session.title.substring(0, 44)}…';
      }
    }
    _session.updatedAt = DateTime.now();
    if (uid != null) {
      try {
        await app.store.save(uid, _session);
      } catch (error) {
        debugPrint('Could not save chat: $error');
      }
    }
    // The AI keeps its own long-term memory of this conversation (facts
    // only), so new chats remember what matters. Off via AI settings.
    if (AppSettings.instance.memoryEnabled) {
      try {
        await AiMemoryStore.instance.record(_uid, _session.messages);
        await _loadMemory();
      } catch (error) {
        debugPrint('Could not update AI memory: $error');
      }
    }
    await _loadSessions();
  }

  Future<void> _notifyReply(Strings t) async {
    if (!mounted) return;
    final app = AppScope.read(context);
    if (!app.settings.notifyReplies) return;
    final uid = app.user?.uid;
    if (uid == null || _session.messages.isEmpty) return;
    final last = _session.messages.last;
    if (last.isUser) return;
    final flat = last.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (flat.isEmpty) return;
    await NotificationStore().addOnce(
      uid,
      id: 'reply-${_session.id}-${last.id}',
      kind: NoticeKind.reply,
      title: t.get('noticeReplyTitle'),
      body: flat.length > 110 ? '${flat.substring(0, 110)}…' : flat,
    );
  }

  Future<void> _send([String? preset]) async {
    final t = L10nScope.of(context);
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    if (!AiService.instance.configured) {
      return;
    }

    _input.clear();
    _focus.unfocus();
    setState(() {
      _offline = false;
      _errorCard = null;
      _pendingText = null;
      _typing = true;
      _sending = true;
      _session.messages.add(
        ChatMessage(
          id: _newId(),
          role: 'user',
          text: text,
          createdAt: DateTime.now(),
        ),
      );
    });
    _scrollToEnd();
    unawaited(TelemetryService.instance.logEvent('chat_question'));
    await _streamReply(t);
  }

  Future<void> _retry() async {
    final t = L10nScope.of(context);
    if (_pendingText == null) return;
    setState(() {
      _offline = false;
      _errorCard = null;
      _typing = true;
      _sending = true;
    });
    await _streamReply(t);
  }

  Future<void> _streamReply(Strings t) async {
    final history = List<ChatMessage>.from(_session.messages);
    ChatMessage? reply;
    final buffer = StringBuffer();

    try {
      await for (final chunk in AiService.instance.streamReply(
        history,
        lang: t.language,
        memoryContext: AppSettings.instance.memoryEnabled ? _memoryContext : '',
      )) {
        buffer.write(chunk);
        if (!mounted) return;
        setState(() {
          // Source markers (`[S1]`, `[S2]`, …) are stripped while streaming so
          // they never reach the bubble, even mid-sentence.
          final visible = stripCitations(buffer.toString());
          if (reply == null) {
            reply = ChatMessage(
              id: _newId(),
              role: 'assistant',
              text: visible,
              createdAt: DateTime.now(),
            );
            _session.messages.add(reply!);
            _typing = false;
          } else {
            reply!.text = visible;
          }
        });
        _scrollToEnd();
      }
      if (!mounted) return;
      setState(() {
        _typing = false;
        _sending = false;
      });
      await _save();
      await _notifyReply(t);
    } on AiException catch (e) {
      if (!mounted) return;
      final lastUser = _session.messages.lastWhere(
        (m) => m.isUser,
        orElse: () => ChatMessage(
          id: '',
          role: 'user',
          text: '',
          createdAt: DateTime.now(),
        ),
      );
      setState(() {
        _typing = false;
        _sending = false;
        if (e.kind == 'offline') {
          _offline = true;
          _errorCard = t.get('couldntSend');
          _pendingText = lastUser.text;
        } else if (e.kind == 'auth') {
          _errorCard = t.get('errorChatAuth');
        } else if (e.kind == 'rate') {
          _errorCard = t.get('errorChatRate');
        } else {
          _errorCard = t.get('errorChatServer');
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _typing = false;
        _sending = false;
        _errorCard = t.get('errorGeneric');
      });
    }
  }

  Future<void> _copyMessage(ChatMessage message) async {
    final t = L10nScope.of(context);
    await Clipboard.setData(ClipboardData(text: message.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t.get('copied')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<String?> _askDownReason() async {
    final t = L10nScope.of(context);
    final controller = TextEditingController();
    String? reason;
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final choices = [
            t.get('feedbackReason1'),
            t.get('feedbackReason2'),
            t.get('feedbackReason3'),
            t.get('feedbackReason4'),
          ];
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text(t.get('feedbackReasonTitle')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.get('feedbackReasonHint'),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final choice in choices)
                      ChoiceChip(
                        label: Text(choice),
                        selected: reason == choice,
                        onSelected: (_) =>
                            setDialogState(() => reason = choice),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: InputDecoration(
                    hintText: t.get('feedbackReasonOther'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(null),
                child: Text(t.get('cancel')),
              ),
              TextButton(
                onPressed: () {
                  final extra = controller.text.trim();
                  final parts = [
                    if (reason != null) reason!,
                    if (extra.isNotEmpty) extra,
                  ];
                  Navigator.of(dialogContext).pop(parts.join(': '));
                },
                child: Text(t.get('feedbackSend')),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _rate(ChatMessage message, String value) async {
    final t = L10nScope.of(context);
    if (message.feedback == value) {
      setState(() => message.feedback = null);
      await _save();
      return;
    }
    String? reason;
    if (value == 'down') {
      reason = await _askDownReason();
      // Cancelled the dialog: leave the rating unchanged.
      if (reason == null || !mounted) return;
    }
    setState(() {
      message.feedback = value;
    });
    await _save();
    if (!mounted) return;
    final index = _session.messages.indexOf(message);
    String question = '';
    for (var i = index - 1; i >= 0; i--) {
      if (_session.messages[i].isUser) {
        question = _session.messages[i].text;
        break;
      }
    }
    unawaited(
      TelemetryService.instance.sendFeedback(
        value: value,
        reason: reason,
        sessionId: _session.id,
        messageId: message.id,
        question: question,
        answer: message.text,
        lang: t.language,
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t.get('feedbackThanks')),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _resend(ChatMessage message) async {
    if (_sending) return;
    await _send(message.text);
  }

  /// Triggered by Hands-Free Voice Concierge when a blind user asks a question
  /// by voice. Submits the question, speaks the AI answer aloud, and then
  /// offers a follow-up prompt hands-free.
  Future<void> askFromVoiceConcierge(String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty) return;
    await _send(trimmed);
    if (!mounted) return;

    final lastMsg = _session.messages.isNotEmpty
        ? _session.messages.last
        : null;
    final spokenReply = (lastMsg != null && !lastMsg.isUser)
        ? lastMsg.text.trim()
        : (_errorCard ?? '');
    if (spokenReply.isEmpty) return;

    await SpeechService.instance.speak(spokenReply, force: true);
    final sw = Stopwatch()..start();
    while (SpeechService.instance.isSpeaking.value &&
        sw.elapsedMilliseconds < 45000 &&
        mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (!mounted) return;
    await VoiceConciergeService.instance.offerFollowUp();
  }

  /// Records a completed spoken Q&A turn from Live Voice Mode directly into
  /// the chat session history without interrupting the voice overlay.
  Future<void> recordVoiceTurn(String question, String reply) async {
    if (!mounted) return;
    setState(() {
      _session.messages.add(
        ChatMessage(
          id: _newId(),
          role: 'user',
          text: question.trim(),
          createdAt: DateTime.now(),
        ),
      );
      _session.messages.add(
        ChatMessage(
          id: _newId(),
          role: 'assistant',
          text: reply.trim(),
          createdAt: DateTime.now(),
        ),
      );
    });
    _scrollToEnd();
    await _save();
  }

  void startNewChat() {
    setState(() {
      _session = ChatSession(
        id: _newId(),
        title: '',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        messages: [],
      );
      _offline = false;
      _errorCard = null;
      _pendingText = null;
      _sending = false;
      _typing = false;
    });
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final configured = AiService.instance.configured;
    final firstName = (AppScope.read(context).user?.name.trim() ?? '')
        .split(RegExp(r'\s+'))
        .first;
    final greetingTitle = firstName.isEmpty
        ? t.get('hiImSam')
        : t.format('welcomeBackName', {'name': firstName});

    return Scaffold(
      key: _scaffoldKey,
      drawer: _ChatHistoryDrawer(
        sessions: _sessions,
        loading: _loadingSessions,
        currentId: _session.id,
        onNewChat: () {
          if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
            Navigator.of(context).pop();
          }
          startNewChat();
        },
        onSelect: _openSession,
        onRename: _renameSession,
        onDelete: _deleteSession,
      ),
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      body: SafeArea(
        bottom: !widget.embedded,
        child: Column(
          children: [
            _ChatTopBar(
              title: _session.title.isEmpty ? 'AskOptSam' : _session.title,
              onOpenHistory: () => _scaffoldKey.currentState?.openDrawer(),
              onAiSettings: _openAiSettings,
              onNewChat: _sending
                  ? null
                  : () {
                      if (widget.embedded) {
                        startNewChat();
                      } else {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(builder: (_) => const ChatScreen()),
                        );
                      }
                    },
            ),
            if (_offline) _OfflineBanner(text: t.get('offline')),
            Expanded(
              child: _empty
                  ? ListView(
                      padding: const EdgeInsets.only(bottom: 12),
                      children: [
                        _ChatGreeting(
                          title: greetingTitle,
                          subtitle: configured
                              ? null
                              : t.get('chatNotConnected'),
                          hint: configured
                              ? null
                              : t.get('chatNotConnectedHint'),
                        ),
                        const SourcesStrip(
                          boxed: false,
                          margin: EdgeInsets.fromLTRB(22, 14, 22, 0),
                        ),
                        _SuggestionChips(
                          onPick: _send,
                          dailyQuestions: _dailyBriefing.questions(t.language),
                        ),
                        const SizedBox(height: 12),
                      ],
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
                      itemCount:
                          _session.messages.length +
                          (_typing ? 1 : 0) +
                          (_errorCard != null ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index < _session.messages.length) {
                          final message = _session.messages[index];
                          final streaming =
                              _sending &&
                              index == _session.messages.length - 1 &&
                              !message.isUser;
                          return _Bubble(
                            message: message,
                            interactive: !streaming,
                            onCopy: () => _copyMessage(message),
                            onSpeak: message.isUser
                                ? null
                                : () => SpeechService.instance.speak(
                                    message.text,
                                    force: true,
                                  ),
                            onResend: message.isUser && !_sending
                                ? () => _resend(message)
                                : null,
                            onFeedback: message.isUser
                                ? null
                                : (value) => _rate(message, value),
                          );
                        }
                        if (_typing && index == _session.messages.length) {
                          return const _TypingBubble();
                        }
                        return _ErrorCard(
                          message: _errorCard!,
                          onRetry: _pendingText != null ? _retry : null,
                          retryLabel: t.get('tryAgain'),
                        );
                      },
                    ),
            ),
            _Composer(
              controller: _input,
              focusNode: _focus,
              enabled: configured && !_sending,
              hint: configured
                  ? t.get('askAnything')
                  : t.get('chatNotConnected'),
              onSend: _sending ? null : () => _send(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
              child: Text(
                t.get('aiDisclaimer'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? AppColors.darkMuted : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ChatGPT-style top bar: history (drawer) on the left, current chat title
/// and active model in the middle, AI settings and new chat on the right.
class _ChatTopBar extends StatelessWidget {
  const _ChatTopBar({
    required this.title,
    required this.onOpenHistory,
    required this.onAiSettings,
    required this.onNewChat,
  });

  final String title;
  final VoidCallback onOpenHistory;
  final VoidCallback onAiSettings;
  final VoidCallback? onNewChat;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? AppColors.darkText : AppColors.navy;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkBorder : const Color(0xFFEFF3FB),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: t.get('chatHistory'),
            onPressed: onOpenHistory,
            icon: Icon(Icons.menu_rounded, color: color),
          ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          IconButton(
            tooltip: t.get('aiSettings'),
            onPressed: onAiSettings,
            icon: Icon(Icons.tune_rounded, color: color),
          ),
          IconButton(
            tooltip: t.get('newChat'),
            onPressed: onNewChat,
            icon: Icon(Icons.add_comment_outlined, color: color),
          ),
        ],
      ),
    );
  }
}

/// ChatGPT-style conversation history: search, new chat, then past chats
/// newest first (flat list), with rename and delete.
class _ChatHistoryDrawer extends StatefulWidget {
  const _ChatHistoryDrawer({
    required this.sessions,
    required this.loading,
    required this.currentId,
    required this.onNewChat,
    required this.onSelect,
    required this.onRename,
    required this.onDelete,
  });

  final List<ChatSession> sessions;
  final bool loading;
  final String currentId;
  final VoidCallback onNewChat;
  final ValueChanged<ChatSession> onSelect;
  final ValueChanged<ChatSession> onRename;
  final ValueChanged<ChatSession> onDelete;

  @override
  State<_ChatHistoryDrawer> createState() => _ChatHistoryDrawerState();
}

class _ChatHistoryDrawerState extends State<_ChatHistoryDrawer> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<ChatSession> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.sessions;
    return widget.sessions
        .where((s) => s.title.toLowerCase().contains(q))
        .toList();
  }

  String _stamp(DateTime d) =>
      '${d.day}/${d.month} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _openActions(ChatSession session) async {
    final t = L10nScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline_rounded),
              title: Text(t.get('rename')),
              onTap: () {
                Navigator.of(context).pop();
                widget.onRename(session);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.danger,
              ),
              title: Text(
                t.get('delete'),
                style: const TextStyle(color: AppColors.danger),
              ),
              onTap: () {
                Navigator.of(context).pop();
                widget.onDelete(session);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(ChatSession session, bool isDark) {
    final selected = session.id == widget.currentId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? (isDark ? AppColors.darkSoft : AppColors.soft)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => widget.onSelect(session),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.title.isEmpty ? 'AskOptSam' : session.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isDark ? AppColors.darkText : AppColors.navy,
                        ),
                      ),
                      Text(
                        _stamp(session.updatedAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.darkMuted : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => _openActions(session),
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: isDark ? AppColors.darkMuted : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visible = _visible;

    return Drawer(
      width: 320,
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.get('chatHistory'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? AppColors.darkText : AppColors.navy,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t.get('cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: OutlinedButton.icon(
                onPressed: widget.onNewChat,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Text(t.get('newChat')),
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? AppColors.darkBorder : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: isDark ? AppColors.darkMuted : AppColors.muted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _search,
                        onChanged: (v) => setState(() => _query = v),
                        style: const TextStyle(fontSize: 15),
                        decoration: InputDecoration(
                          hintText: t.get('searchChats'),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: widget.loading && visible.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : visible.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 40,
                            color: isDark
                                ? AppColors.darkMuted
                                : AppColors.muted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _query.trim().isEmpty
                                ? t.get('noChatsYet')
                                : t.get('noResults'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.darkText
                                  : AppColors.navy,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t.get('savedHere'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? AppColors.darkMuted
                                  : AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                      children: [for (final s in visible) _tile(s, isDark)],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// AI settings, reached from the tune icon on the chat screen:
/// personalization only — how AI answers you, long-term memory, and
/// chat language. (Model and API key are not user-facing here.)
/// Everything here is backed by AppSettings / SettingsController, so it
/// takes effect on the next reply without rebuilding the app.
class _AiSettingsSheet extends StatefulWidget {
  const _AiSettingsSheet({
    required this.memoryFactCount,
    required this.onMemoryChanged,
    required this.settings,
    required this.uid,
  });

  final int memoryFactCount;
  final VoidCallback onMemoryChanged;

  /// Passed in from the chat screen (whose context sits under AppScope):
  /// a bottom-sheet route's own context cannot rely on finding AppScope.
  final SettingsController settings;
  final String uid;

  @override
  State<_AiSettingsSheet> createState() => _AiSettingsSheetState();
}

class _AiSettingsSheetState extends State<_AiSettingsSheet> {
  Widget _styleOption(String value, String title, String body) {
    return RadioListTile<String>(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(body),
      value: value,
    );
  }

  Future<void> _clearMemory(Strings t) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(t.get('clearMemory')),
        content: Text(t.get('clearMemoryBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.get('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(t.get('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await AiMemoryStore.instance.clear(widget.uid);
    widget.onMemoryChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t.get('memoryCleared'))));
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final appSettings = widget.settings;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final ai = AppSettings.instance;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t.get('aiSettings'),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: isDark ? AppColors.darkText : AppColors.navy,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  t.get('aiReplyStyle'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: isDark ? AppColors.darkMuted : AppColors.muted,
                  ),
                ),
                const SizedBox(height: 6),
                RadioGroup<String>(
                  groupValue: ai.responseStyle,
                  onChanged: (v) {
                    if (v != null) ai.setResponseStyle(v);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _styleOption(
                        'brief',
                        t.get('styleBrief'),
                        t.get('styleBriefBody'),
                      ),
                      _styleOption(
                        'balanced',
                        t.get('styleBalanced'),
                        t.get('styleBalancedBody'),
                      ),
                      _styleOption(
                        'detailed',
                        t.get('styleDetailed'),
                        t.get('styleDetailedBody'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    t.get('aiMemory'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    ai.memoryEnabled
                        ? (widget.memoryFactCount > 0
                              ? t.format('factsRemembered', {
                                  'count': '${widget.memoryFactCount}',
                                })
                              : t.get('noFactsYet'))
                        : t.get('aiMemoryBody'),
                  ),
                  value: ai.memoryEnabled,
                  onChanged: (v) async {
                    await ai.setMemoryEnabled(v);
                    widget.onMemoryChanged();
                  },
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: widget.memoryFactCount == 0
                        ? null
                        : () => _clearMemory(t),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(t.get('clearMemory')),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.danger,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t.get('chatLanguage'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: isDark ? AppColors.darkMuted : AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'sw', label: Text('Kiswahili')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {appSettings.language},
                  onSelectionChanged: (v) => appSettings.setLanguage(v.first),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      color: isDark ? const Color(0xFF101F4E) : const Color(0xFFEFF5FF),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 22,
            color: isDark ? Colors.white : AppColors.navy,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : AppColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatGreeting extends StatelessWidget {
  const _ChatGreeting({required this.title, this.subtitle, this.hint});

  final String title;
  final String? subtitle;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 26, 22, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            textAlign: TextAlign.start,
            style: TextStyle(
              fontFamily: AppType.display,
              fontSize: 26,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: isDark ? AppColors.darkText : AppColors.navy,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 10),
            Text(
              subtitle!,
              textAlign: TextAlign.start,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: isDark ? AppColors.darkText : AppColors.ink,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(height: 4),
              Text(
                hint!,
                textAlign: TextAlign.start,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: isDark ? AppColors.darkMuted : AppColors.muted,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SuggestionChips extends StatelessWidget {
  const _SuggestionChips({
    required this.onPick,
    this.dailyQuestions = const [],
  });

  final ValueChanged<String> onPick;
  final List<String> dailyQuestions;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // One daily briefing question when available, plus three common eye
    // questions that rotate by day so the suggestions stay on topic.
    final eyeQuestions = List.generate(
      8,
      (i) => t.get('sugEye${(DateTime.now().day + i) % 8 + 1}'),
    );
    final chips = [
      if (dailyQuestions.isNotEmpty) dailyQuestions.first,
      ...eyeQuestions.take(3),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: chips
                .map(
                  (label) => InkWell(
                    onTap: () => onPick(label),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.darkSurface : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBorder
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.hint,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final String hint;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: isDark ? AppColors.darkBorder : AppColors.border,
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 12,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Live Voice Mode (ChatGPT Voice)',
              onPressed: () => VoiceConciergeService.instance.triggerWake(),
              icon: Icon(
                Icons.graphic_eq_rounded,
                color: isDark ? Colors.white : AppColors.navy,
              ),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend?.call(),
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  hintText: hint,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 13,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final canSend =
                    enabled && onSend != null && value.text.trim().isNotEmpty;
                return Material(
                  color: canSend
                      ? AppColors.primary
                      : (isDark ? AppColors.darkSoft : const Color(0xFFE9EDF3)),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: canSend ? onSend : null,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        color: canSend
                            ? Colors.white
                            : (isDark ? AppColors.darkMuted : AppColors.muted),
                        size: 20,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.onCopy,
    this.onSpeak,
    this.onResend,
    this.onFeedback,
    this.interactive = true,
  });

  final ChatMessage message;
  final VoidCallback onCopy;
  final VoidCallback? onSpeak;
  final VoidCallback? onResend;
  final ValueChanged<String>? onFeedback;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isUser = message.isUser;

    final actions = <Widget>[];
    if (interactive) {
      if (isUser) {
        actions.add(
          _ActionIcon(
            icon: Icons.copy_rounded,
            tooltip: t.get('copy'),
            onTap: onCopy,
          ),
        );
        if (onResend != null) {
          actions.add(
            _ActionIcon(
              icon: Icons.refresh_rounded,
              tooltip: t.get('resend'),
              onTap: onResend!,
            ),
          );
        }
      } else {
        if (onSpeak != null) {
          actions.add(
            _ActionIcon(
              icon: Icons.volume_up_rounded,
              tooltip: t.language == 'sw' ? 'Sikiliza' : 'Listen',
              onTap: onSpeak!,
            ),
          );
        }
        actions.add(
          _ActionIcon(
            icon: message.feedback == 'up'
                ? Icons.thumb_up_alt_rounded
                : Icons.thumb_up_off_alt_rounded,
            tooltip: t.get('feedbackUp'),
            active: message.feedback == 'up',
            onTap: () => onFeedback?.call('up'),
          ),
        );
        actions.add(
          _ActionIcon(
            icon: message.feedback == 'down'
                ? Icons.thumb_down_alt_rounded
                : Icons.thumb_down_off_alt_rounded,
            tooltip: t.get('feedbackDown'),
            active: message.feedback == 'down',
            onTap: () => onFeedback?.call('down'),
          ),
        );
        actions.add(
          _ActionIcon(
            icon: Icons.copy_rounded,
            tooltip: t.get('copy'),
            onTap: onCopy,
          ),
        );
      }
    }

    // ChatGPT-style: the user's words sit in a soft pill on the right,
    // assistant answers are plain full-width text with actions underneath.
    final content = isUser
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSoft : const Color(0xFFF0F0F0),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              message.text,
              style: TextStyle(
                fontSize: 16,
                height: 1.42,
                color: isDark ? AppColors.darkText : AppColors.navy,
              ),
            ),
          )
        : _MarkdownText(
            text: message.text,
            color: isDark ? AppColors.darkText : AppColors.navy,
          );

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: isUser ? 14 : 8, top: isUser ? 4 : 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * (isUser ? 0.78 : 0.94),
        ),
        child: Column(
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            content,
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(mainAxisSize: MainAxisSize.min, children: actions),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active
        ? AppColors.primary
        : (isDark ? AppColors.darkMuted : AppColors.muted);
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 18,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: Icon(icon, size: 18, color: color),
        ),
      ),
    );
  }
}

/// Lightweight renderer for the assistant's markdown-ish replies: headings,
/// bullets, numbered steps and **bold**. Keeps long answers readable.
class _MarkdownText extends StatelessWidget {
  const _MarkdownText({required this.text, required this.color});

  final String text;
  final Color color;

  static final _heading = RegExp(r'^#{1,6}\s+(.*)$');
  static final _bullet = RegExp(r'^[-*•]\s+(.*)$');
  static final _numbered = RegExp(r'^(\d+)[.)]\s+(.*)$');
  static final _rule = RegExp(r'^-{3,}$');
  static final _bold = RegExp(r'\*\*(.+?)\*\*');

  List<InlineSpan> _inline(String source, TextStyle base) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _bold.allMatches(source)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: source.substring(cursor, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      cursor = match.end;
    }
    if (cursor < source.length) {
      spans.add(TextSpan(text: source.substring(cursor)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: 16, height: 1.42, color: color);
    final blocks = <Widget>[];

    void add(Widget child) {
      blocks.add(
        Padding(
          padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : 9),
          child: child,
        ),
      );
    }

    for (final raw in text.replaceAll('\r\n', '\n').split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;

      if (_rule.hasMatch(line)) {
        add(Divider(height: 1, color: color.withValues(alpha: 0.12)));
        continue;
      }

      final heading = _heading.firstMatch(line);
      if (heading != null) {
        add(
          Text.rich(
            TextSpan(
              children: _inline(heading.group(1)!, base),
              style: base.copyWith(fontSize: 17.5, fontWeight: FontWeight.w800),
            ),
          ),
        );
        continue;
      }

      final bullet = _bullet.firstMatch(line);
      if (bullet != null) {
        add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 9),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(children: _inline(bullet.group(1)!, base)),
                  style: base,
                ),
              ),
            ],
          ),
        );
        continue;
      }

      final numbered = _numbered.firstMatch(line);
      if (numbered != null) {
        add(
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${numbered.group(1)}.',
                  style: base.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(children: _inline(numbered.group(2)!, base)),
                  style: base,
                ),
              ),
            ],
          ),
        );
        continue;
      }

      add(Text.rich(TextSpan(children: _inline(line, base)), style: base));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dotColor = isDark ? const Color(0xFF7D8DB4) : const Color(0xFF7D8DB4);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14, top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...List.generate(3, (i) {
                final phase = ((_controller.value + i * 0.18) % 1.0);
                final opacity =
                    0.35 + 0.65 * (1 - (phase - 0.5).abs() * 2).clamp(0.0, 1.0);
                return Padding(
                  padding: EdgeInsets.only(right: i == 2 ? 0 : 7),
                  child: Opacity(
                    opacity: opacity,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    this.onRetry,
    required this.retryLabel,
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF12224F) : const Color(0xFFF0F5FF),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: const TextStyle(fontSize: 16, height: 1.4)),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0A5FF2),
                  side: BorderSide(
                    color: isDark ? AppColors.darkBorder : Colors.white,
                  ),
                  backgroundColor: isDark
                      ? AppColors.darkSurface
                      : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  retryLabel,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
