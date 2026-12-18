import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';
import '../utils/validators.dart';

/// One requirement in the account-setup checklist.
class SetupStep {
  const SetupStep(this.label, this.done);

  final String label;
  final bool done;
}

/// Live four-segment password strength meter with its rule checklist.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;
    final rules = PasswordRules(password);
    final filled = password.isEmpty ? 0 : rules.score;

    final Color activeColor = switch (filled) {
      0 || 1 => AppColors.danger,
      2 => const Color(0xFFE69A17),
      3 => isDark ? const Color(0xFF2E6BFF) : AppColors.primary,
      _ => AppColors.success,
    };
    final String status = switch (filled) {
      0 => '',
      1 => t.get('strengthWeak'),
      2 => t.get('strengthFair'),
      3 => t.get('strengthGood'),
      _ => t.get('strengthStrong'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              t.get('passwordStrength'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: muted,
              ),
            ),
            const Spacer(),
            Text(
              status,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: filled == 0 ? muted : activeColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: List.generate(4, (i) {
            return Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 7,
                margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
                decoration: BoxDecoration(
                  color: i < filled
                      ? activeColor
                      : (isDark
                            ? AppColors.darkBorder
                            : const Color(0xFFE3EAF6)),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            _RuleChip(label: t.get('ruleLength'), met: rules.length),
            _RuleChip(label: t.get('ruleCase'), met: rules.mixedCase),
            _RuleChip(label: t.get('ruleNumber'), met: rules.number),
            _RuleChip(label: t.get('ruleSymbol'), met: rules.symbol),
          ],
        ),
      ],
    );
  }
}

class _RuleChip extends StatelessWidget {
  const _RuleChip({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          size: 15,
          color: met ? AppColors.success : (isDark ? AppColors.darkMuted : AppColors.hint),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: met ? FontWeight.w600 : FontWeight.w500,
            color: met ? (isDark ? AppColors.darkText : AppColors.ink) : muted,
          ),
        ),
      ],
    );
  }
}

/// Live account-setup progress card: percentage, bar and a checklist that
/// fills in as the user types on the sign-up and reset-password screens.
class AccountSetupPanel extends StatelessWidget {
  const AccountSetupPanel({super.key, required this.steps});

  final List<SetupStep> steps;

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;
    final textColor = isDark ? AppColors.darkText : AppColors.navy;
    final primaryColor = isDark ? const Color(0xFF2E6BFF) : AppColors.primary;

    final doneCount = steps.where((step) => step.done).length;
    final fraction = steps.isEmpty ? 0.0 : doneCount / steps.length;
    final percent = (fraction * 100).round();
    final complete = steps.isNotEmpty && doneCount == steps.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.border,
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x140A2A6B),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSoft
                      : const Color(0xFFE9F1FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.fact_check_rounded,
                  size: 20,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.get('accountSetup'),
                      style: AppType.heading(15.5, FontWeight.w700, textColor),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      t.format('percentComplete', {'percent': '$percent'}),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '$percent%',
                style: AppType.heading(
                  21,
                  FontWeight.w800,
                  complete ? AppColors.success : primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: isDark
                  ? AppColors.darkBorder
                  : const Color(0xFFE9F0FB),
              valueColor: AlwaysStoppedAnimation(
                complete ? AppColors.success : primaryColor,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ...steps.map((step) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(
                    step.done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: step.done
                        ? AppColors.success
                        : (isDark ? AppColors.darkMuted : AppColors.hint),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      step.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: step.done
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: step.done ? textColor : muted,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Dark navy journey card shown on the login dashboard: the three account
/// steps with the current one highlighted.
class AuthJourneyCard extends StatelessWidget {
  const AuthJourneyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;
    final textColor = isDark ? AppColors.darkText : AppColors.navy;
    final primaryColor = isDark ? const Color(0xFF2E6BFF) : AppColors.primary;

    final steps = [
      (t.get('setupStep1'), t.get('setupStep1Sub')),
      (t.get('setupStep2'), t.get('setupStep2Sub')),
      (t.get('setupStep3'), t.get('setupStep3Sub')),
    ];
    const current = 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.border,
        ),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x1F0A2A6B),
                  blurRadius: 24,
                  offset: Offset(0, 12),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSoft
                      : const Color(0xFFE9F1FE),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.alt_route_rounded,
                  size: 21,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  t.get('getStarted'),
                  style: AppType.heading(17, FontWeight.w700, textColor),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSoft
                      : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  t.format('stepOf', {
                    'current': '${current + 1}',
                    'total': '${steps.length}',
                  }),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (current + 1) / steps.length,
              minHeight: 8,
              backgroundColor: isDark
                  ? AppColors.darkBorder
                  : const Color(0xFFE9F0FB),
              valueColor: AlwaysStoppedAnimation(primaryColor),
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < steps.length; i++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == current
                        ? primaryColor
                        : (isDark
                              ? AppColors.darkSoft
                              : const Color(0xFFEFF4FF)),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: AppType.heading(
                      14,
                      FontWeight.w700,
                      i == current
                          ? Colors.white
                          : (isDark ? AppColors.darkMuted : AppColors.muted),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        steps[i].$1,
                        style: AppType.heading(
                          15.5,
                          FontWeight.w700,
                          i == current ? textColor : muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        steps[i].$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (i != steps.length - 1)
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 4, bottom: 4),
                child: Container(
                  width: 2,
                  height: 14,
                  color: isDark ? AppColors.darkBorder : const Color(0xFFDCE7FA),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
