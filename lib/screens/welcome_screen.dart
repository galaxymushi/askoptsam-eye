import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';
import '../widgets/ask_app_bar.dart';
import '../widgets/auth_dashboard.dart';
import '../widgets/ui.dart';
import 'privacy_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

/// Login dashboard: navy brand hero, the account journey card and the two
/// entry actions (sign in / create account).
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L10nScope.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppColors.darkMuted : AppColors.muted;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkPage : Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            _DashboardHero(t: t),
            Transform.translate(
              offset: const Offset(0, -40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const AuthJourneyCard(),
                        const SizedBox(height: 22),
                        PrimaryButton(
                          label: t.get('signIn'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SignInScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinePillButton(
                          label: t.get('createAccount'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SignUpScreen(),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const PrivacyScreen(),
                              ),
                            ),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Text(
                                t.get('privacyTerms'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: muted,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashboardHero extends StatelessWidget {
  const _DashboardHero({required this.t});

  final Strings t;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1229), Color(0xFF143A82), Color(0xFF0A5FF2)],
          stops: [0.0, 0.72, 1.0],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 68),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const BrandLogo(size: 44),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AskOptSam',
                              style: AppType.heading(
                                22,
                                FontWeight.w800,
                                Colors.white,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              t.get('authTagline'),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFB9CEF8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  Text(
                    t.get('welcomeTitle'),
                    style: AppType.heading(
                      30,
                      FontWeight.w800,
                      Colors.white,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t.get('authDashboardSub'),
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFFC7D8FA),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared scaffold for the auth screens: back chevron and a padded body.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: const AskAppBar(),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(26, 4, 26, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 24,
              ),
              child: IntrinsicHeight(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

String authErrorKey(String code, Strings t) {
  switch (code) {
    case 'email-already-in-use':
    case 'email-in-use':
      return t.get('errorEmailInUse');
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
      return t.get('errorWrongPassword');
    case 'user-not-found':
      return t.get('errorUserNotFound');
    case 'weak-password':
      return t.get('errorWeakPassword');
    case 'invalid-email':
      return t.get('errorInvalidEmail');
    case 'network-request-failed':
      return t.get('errorNetwork');
    default:
      return t.get('errorGeneric');
  }
}
