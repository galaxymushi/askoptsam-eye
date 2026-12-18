import 'package:flutter/material.dart';

import '../app_state.dart';
import '../content/eye_facts.dart';
import '../l10n.dart';
import '../services/daily_intelligence_service.dart';
import '../services/notification_store.dart';
import '../services/remote_facts_service.dart';
import '../services/update_service.dart';
import '../theme.dart';
import '../widgets/fact_art.dart';
import '../widgets/fact_slideshow.dart';
import '../widgets/sources_strip.dart';
import '../widgets/ui.dart';
import 'fact_screen.dart';
import 'notifications_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => LibraryScreenState();
}

class LibraryScreenState extends State<LibraryScreen> {
  final _notices = NotificationStore();
  List<EyeFact> _facts = EyeFacts.all;
  int _unread = 0;
  DailyBriefing _dailyBriefing = DailyIntelligenceService.seedForDay(
    DateTime.now(),
  );
  bool _generatingDaily = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload({bool forceRemote = false}) async {
    final app = AppScope.read(context);
    final uid = app.user?.uid;
    try {
      final merged = await RemoteFactsService.loadMerged(force: forceRemote);
      if (mounted) setState(() => _facts = merged);
    } catch (error) {
      debugPrint('Could not load remote facts: $error');
    }
    try {
      final cachedDaily = await DailyIntelligenceService.instance.loadToday();
      if (!mounted) return;
      setState(() => _dailyBriefing = cachedDaily);
    } catch (error) {
      debugPrint('Could not load daily briefing: $error');
    }
    if (uid == null) return;
    await _syncNotices(
      uid,
      app.settings.language,
      app.settings.notifyTips,
      app.settings.notifyUpdates,
    );
  }

  Future<void> _syncNotices(
    String uid,
    String language,
    bool includeDailyTip,
    bool includeUpdates,
  ) async {
    final s = Strings(language);
    await _notices.addOnce(
      uid,
      id: 'welcome',
      kind: NoticeKind.welcome,
      title: s.get('noticeWelcomeTitle'),
      body: s.get('noticeWelcomeBody'),
    );
    if (includeDailyTip) {
      final fact = EyeFacts.forDayIn(_facts, DateTime.now());
      final now = DateTime.now();
      await _notices.addOnce(
        uid,
        id: 'tip-${now.year}-${now.month}-${now.day}',
        kind: NoticeKind.tip,
        title: s.get('noticeTipTitle'),
        body: fact.title(language),
      );
    }
    final unread = await _notices.unread(uid);
    if (mounted) setState(() => _unread = unread);

    // Run autonomous daily AI synthesis and GitHub release check asynchronously
    // so the screen renders immediately and updates live when complete.
    _runAutonomousChecks(uid, language, includeDailyTip, includeUpdates);
  }

  Future<void> _runAutonomousChecks(
    String uid,
    String language,
    bool includeDailyTip,
    bool includeUpdates,
  ) async {
    try {
      final briefing = await DailyIntelligenceService.instance.syncDailyNotice(
        uid,
        language: language,
        includeDailyTip: includeDailyTip,
      );
      await UpdateService.instance.syncUpdateNotice(
        uid,
        language: language,
        notifyUpdates: includeUpdates,
      );
      final unread = await _notices.unread(uid);
      if (!mounted) return;
      setState(() {
        _dailyBriefing = briefing;
        _unread = unread;
      });
    } catch (_) {}
  }

  Future<void> _generateFreshDaily() async {
    if (_generatingDaily) return;
    setState(() => _generatingDaily = true);
    try {
      final fresh = await DailyIntelligenceService.instance.refreshWithAi(
        forceNew: true,
      );
      if (!mounted) return;
      setState(() {
        _dailyBriefing = fresh;
        _generatingDaily = false;
      });
    } catch (_) {
      if (mounted) setState(() => _generatingDaily = false);
    }
  }

  Future<void> _openFact(EyeFact fact) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => FactScreen(fact: fact)));
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    if (!mounted) return;
    final uid = AppScope.read(context).user?.uid;
    if (uid == null) return;
    final unread = await _notices.unread(uid);
    if (mounted) setState(() => _unread = unread);
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final today = EyeFacts.forDayIn(_facts, DateTime.now());

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.get('library'),
                          style: Theme.of(context).textTheme.displayLarge,
                        ),
                      ),
                      _BellButton(unread: _unread, onTap: _openNotifications),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.get('librarySubtitle'),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: isDark ? AppColors.darkMuted : AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SourcesStrip(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => reload(forceRemote: true),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
                  children: [
                    _FactHero(
                      fact: today,
                      lang: t.language,
                      onTap: () => _openFact(today),
                    ),
                    SectionLabel(t.get('eyeInfo')),
                    SizedBox(
                      height: 214,
                      child: FactSlideshow(
                        facts: _facts,
                        itemBuilder: (context, fact) => _FactCard(
                          fact: fact,
                          lang: t.language,
                          onTap: () => _openFact(fact),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _DailyIntelligenceCard(
                      briefing: _dailyBriefing,
                      lang: t.language,
                      generating: _generatingDaily,
                      onRefresh: _generateFreshDaily,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread, required this.onTap});

  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      onPressed: onTap,
      tooltip: L10nScope.of(context).get('notifications'),
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 28,
            color: isDark ? AppColors.darkText : AppColors.navy,
          ),
          if (unread > 0)
            Positioned(
              right: -3,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4.5,
                  vertical: 1,
                ),
                constraints: const BoxConstraints(minWidth: 17),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark ? AppColors.darkPage : Colors.white,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  unread > 9 ? '9+' : '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FactHero extends StatelessWidget {
  const _FactHero({
    required this.fact,
    required this.lang,
    required this.onTap,
  });

  final EyeFact fact;
  final String lang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? AppColors.darkSurface : Colors.white,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? AppColors.darkBorder : AppColors.border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.07),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  FactArtwork(
                    fact: fact,
                    height: 150,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        t.get('factOfDay'),
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fact.title(lang),
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      fact.body(lang),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.45,
                        color: isDark ? AppColors.darkMuted : AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          t.get('readMore'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FactCard extends StatelessWidget {
  const _FactCard({
    required this.fact,
    required this.lang,
    required this.onTap,
  });

  final EyeFact fact;
  final String lang;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: 172,
      child: Material(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FactArtwork(
                  fact: fact,
                  height: 96,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Text(
                    fact.title(lang),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyIntelligenceCard extends StatelessWidget {
  const _DailyIntelligenceCard({
    required this.briefing,
    required this.lang,
    required this.generating,
    required this.onRefresh,
  });

  final DailyBriefing briefing;
  final String lang;
  final bool generating;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : const Color(0xFFF6F9FF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? const Color(0xFF2E6BFF).withValues(alpha: 0.45)
              : const Color(0xFFCCE0FF),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 13.5,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      t.get('dailyAiBadge'),
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: generating ? null : onRefresh,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 15,
                        color: isDark ? AppColors.darkMuted : AppColors.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        generating
                            ? t.get('generatingAi')
                            : t.get('generateFreshAi'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? AppColors.darkMuted
                              : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            briefing.title(lang),
            style: const TextStyle(
              fontSize: 19.5,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              height: 1.22,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            briefing.body(lang),
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: isDark ? AppColors.darkText : AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSoft : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.bolt_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.get('dailyActionLabel'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        briefing.action(lang),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.38,
                          color: isDark ? AppColors.darkText : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
