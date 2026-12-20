import 'package:flutter/material.dart';

import '../eye/services/app_settings.dart';
import '../l10n.dart';
import '../theme.dart';
import '../widgets/ask_app_bar.dart';
import '../widgets/ui.dart';
import 'privacy_screen.dart';

/// Privacy and consent screen. Shown once after the first sign-in, and again
/// from Settings whenever the user wants to change the choices.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key, this.firstRun = false});

  final bool firstRun;

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _analytics = true;
  bool _crash = true;
  bool _aiShare = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = AppSettings.instance;
    if (s.consentDone) {
      _analytics = s.allowAnalytics;
      _crash = s.allowCrash;
      _aiShare = s.allowAiShare;
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await AppSettings.instance.setConsent(
      allowAnalytics: _analytics,
      allowCrash: _crash,
      allowAiShare: _aiShare,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    final t = L10nScope.of(context);
    if (widget.firstRun) {
      // RootGate listens to AppSettings and moves on automatically.
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t.get('consentSaved')), duration: const Duration(seconds: 2)),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;

    Widget option({
      required IconData icon,
      required String title,
      required String body,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 22, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: muted),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primary,
            onChanged: onChanged,
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: widget.firstRun
          ? null
          : AskAppBar(title: t.get('consentTitle')),
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      body: SafeArea(
        top: widget.firstRun,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          children: [
            if (widget.firstRun) ...[
              const Center(child: BrandLogo(size: 76)),
              const SizedBox(height: 14),
            ],
            Text(
              t.get('consentTitle'),
              style: Theme.of(context).textTheme.displayLarge,
            ),
            const SizedBox(height: 8),
            Text(
              t.get('consentIntro'),
              style: TextStyle(fontSize: 15, height: 1.5, color: muted),
            ),
            const SizedBox(height: 20),
            option(
              icon: Icons.bar_chart_rounded,
              title: t.get('consentAnalytics'),
              body: t.get('consentAnalyticsBody'),
              value: _analytics,
              onChanged: (v) => setState(() => _analytics = v),
            ),
            option(
              icon: Icons.bug_report_outlined,
              title: t.get('consentCrash'),
              body: t.get('consentCrashBody'),
              value: _crash,
              onChanged: (v) => setState(() => _crash = v),
            ),
            option(
              icon: Icons.psychology_outlined,
              title: t.get('consentAiShare'),
              body: t.get('consentAiShareBody'),
              value: _aiShare,
              onChanged: (v) => setState(() => _aiShare = v),
            ),
            const SizedBox(height: 4),
            Text(
              t.get('consentNote'),
              style: TextStyle(fontSize: 13, height: 1.45, color: muted),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PrivacyScreen()),
              ),
              icon: const Icon(Icons.shield_outlined, size: 19),
              label: Text(t.get('privacyTerms')),
            ),
            const SizedBox(height: 8),
            PrimaryButton(
              label: widget.firstRun
                  ? t.get('consentContinue')
                  : t.get('consentSave'),
              busy: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
