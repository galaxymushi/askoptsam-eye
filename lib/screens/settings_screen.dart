import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n.dart';
import '../services/ai_memory.dart';
import '../services/auth_service.dart';
import '../services/telemetry_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'about_screen.dart';
import 'consent_screen.dart';

import 'package:url_launcher/url_launcher.dart';

import 'language_screen.dart';
import 'notifications_screen.dart';
import 'privacy_screen.dart';
import 'profile_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _openSurvey(BuildContext context) async {
    final t = L10nScope.of(context);
    final controller = TextEditingController();
    int? rating;
    final sent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(t.get('surveyQuestion')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 1; i <= 5; i++)
                    ChoiceChip(
                      label: Text('$i'),
                      selected: rating == i,
                      onSelected: (_) => setDialogState(() => rating = i),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                t.get('surveyScale'),
                style: const TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: t.get('surveyCommentHint'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(t.get('cancel')),
            ),
            TextButton(
              onPressed: rating == null
                  ? null
                  : () => Navigator.of(dialogContext).pop(true),
              child: Text(t.get('surveySend')),
            ),
          ],
        ),
      ),
    );
    final comment = controller.text;
    controller.dispose();
    final value = rating;
    if (sent != true || value == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = AppScope.read(context).settings.language;
    final ok = await TelemetryService.instance.sendSurvey(
      rating: value,
      comment: comment,
      lang: lang,
    );
    messenger.showSnackBar(
      SnackBar(content: Text(t.get(ok ? 'surveyThanks' : 'surveyFailed'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final app = AppScope.of(context);
    final settings = app.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    void open(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    Future<void> confirmDeleteAccount() async {
      final controller = TextEditingController();
      final needsPassword = app.isCloud;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(t.get('deleteAccountTitle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.get('deleteAccountBody')),
              if (needsPassword) ...[
                const SizedBox(height: 14),
                Text(
                  t.get('deleteAccountConfirmPassword'),
                  style: const TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: controller,
                  obscureText: true,
                  decoration: InputDecoration(hintText: t.get('passwordHint')),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(t.get('cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                t.get('deleteAccountAction'),
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          ],
        ),
      );
      final password = controller.text;
      controller.dispose();
      if (confirmed != true || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      try {
        await AppScope.read(context)
            .deleteAccount(password: needsPassword ? password : null);
        navigator.popUntil((route) => route.isFirst);
        messenger.showSnackBar(
          SnackBar(content: Text(t.get('accountDeleted'))),
        );
      } on AuthException catch (error) {
        final key = switch (error.code) {
          'wrong-password' => 'errorWrongPassword',
          'requires-recent-login' => 'errorRecentLogin',
          _ => 'errorGeneric',
        };
        messenger.showSnackBar(SnackBar(content: Text(t.get(key))));
      } catch (_) {
        messenger.showSnackBar(SnackBar(content: Text(t.get('errorGeneric'))));
      }
    }

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          children: [
            Text(
              t.get('settings'),
              style: Theme.of(context).textTheme.displayLarge,
            ),
            SectionLabel(t.get('account')),
            SettingsTile(
              icon: Icons.person_outline_rounded,
              title: t.get('profile'),
              subtitle: app.user?.email,
              onTap: () => open(const ProfileScreen()),
            ),
            SettingsTile(
              icon: Icons.notifications_none_rounded,
              title: t.get('notifications'),
              onTap: () => open(const NotificationsScreen()),
            ),
            SettingsTile(
              icon: Icons.delete_sweep_rounded,
              iconColor: AppColors.danger,
              title: t.get('clearHistory'),
              titleColor: AppColors.danger,
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                    title: Text(t.get('clearHistoryTitle')),
                    content: Text(t.get('clearHistoryBody')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(t.get('cancel')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: Text(
                          t.get('delete'),
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
                final app = AppScope.read(context);
                final uid = app.user?.uid;
                if (uid != null) {
                  await app.store.deleteAll(uid);
                  await AiMemoryStore.instance.clear(uid);
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(t.get('historyClearedToast'))),
                  );
                }
              },
            ),
            SettingsTile(
              icon: Icons.person_remove_rounded,
              iconColor: AppColors.danger,
              title: t.get('deleteAccount'),
              titleColor: AppColors.danger,
              subtitle: t.get('deleteAccountSubtitle'),
              onTap: confirmDeleteAccount,
            ),
            SectionLabel(t.get('preferences')),
            SettingsTile(
              icon: Icons.nightlight_round,
              title: t.get('darkMode'),
              onTap: () => settings.setDark(!settings.isDark),
              trailing: Switch(
                value: settings.isDark,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.primary,
                onChanged: settings.setDark,
              ),
            ),
            SettingsTile(
              icon: Icons.public_rounded,
              title: t.get('language'),
              subtitle: Strings.supported[settings.language],
              onTap: () => open(const LanguageScreen()),
            ),
            SectionLabel(t.get('aboutSection')),
            SettingsTile(
              icon: Icons.shield_outlined,
              title: t.get('privacyTerms'),
              onTap: () => open(const PrivacyScreen()),
            ),
            SettingsTile(
              icon: Icons.privacy_tip_outlined,
              title: t.get('consentTitle'),
              subtitle: t.get('consentSettingsSubtitle'),
              onTap: () => open(const ConsentScreen()),
            ),
            SettingsTile(
              icon: Icons.rate_review_outlined,
              title: t.get('surveyTitle'),
              subtitle: t.get('surveySubtitle'),
              onTap: () => _openSurvey(context),
            ),
            SettingsTile(
              icon: Icons.help_outline_rounded,
              title: t.get('helpFeedback'),
              onTap: () => open(const HelpScreen()),
            ),
            SettingsTile(
              icon: Icons.info_outline_rounded,
              title: t.get('about'),
              onTap: () => open(const AboutScreen()),
            ),
            SettingsTile(
              icon: Icons.email_rounded,
              iconColor: AppColors.primary,
              title: t.get('donation'),
              subtitle: 'optsamtz@gmail.com',
              onTap: () async {
                final target = Uri(
                  scheme: 'mailto',
                  path: 'optsamtz@gmail.com',
                  query:
                      'subject=${Uri.encodeComponent('Support / Donation - AskOptSam')}',
                );
                await launchUrl(target, mode: LaunchMode.externalApplication);
              },
            ),
            const SizedBox(height: 18),
            OutlinePillButton(
              label: t.get('logOut'),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                    title: Text(t.get('confirmLogout')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(t.get('cancel')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: Text(
                          t.get('logOut'),
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirmed == true && context.mounted) {
                  await AppScope.read(context).signOut();
                  if (context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                }
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
