import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:asksam/l10n.dart';
import 'package:asksam/theme.dart';
import 'package:asksam/widgets/ask_app_bar.dart';
import 'package:asksam/widgets/auth_dashboard.dart';
import 'package:asksam/widgets/ui.dart';
import 'privacy_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

/// Login dashboard: navy brand hero, the account journey card and the two
/// entry actions (sign in / create account).
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  double _progress = 0.0;
  User? _user;
  late StreamSubscription<User?> _authSubscription;

  @override
  void initState() {
    super.initState();
    _user = FirebaseAuth.instance.currentUser;
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((User? user) {
      setState(() {
        _user = user;
        _progress = user != null ? 1.0 : 0.0;
      });
    });
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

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
            _DashboardHero(t: t, progress: _progress, user: _user),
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

/// Animated brand hero with progress bar and optional user avatar.
class _DashboardHero extends StatelessWidget {
  const _DashboardHero({
    required this.t,
    required this.progress,
    required this.user,
  });

  final Strings t;
  final double progress;
  final User? user;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Fade‑in animation for the brand area
    return AnimatedOpacity(
      opacity: 1.0,
      duration: const Duration(milliseconds: 600),
      child: Column(
        children: [
          // Brand area with gradient background
          Container(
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Brand logo badge (replaces the old "U" placeholder).
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.18),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/branding/eye-mark.png',
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              semanticLabel: 'AskOptSam',
                            ),
                          ),
                          if (user != null) ...[
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                user!.displayName?.isNotEmpty == true
                                    ? user!.displayName!
                                    : (user!.email ?? ''),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Progress bar for sign‑in flow
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: isDark ? AppColors.darkSoft : const Color(0xFFE9F1FE),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t.get('signInProgress'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white70,
                      ),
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
          const SizedBox(height: 40),
          // Official source logos (WHO, NHEE, International Eye Optometry Council)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset(
                'assets/branding/sources/who.svg',
                width: 40,
                height: 40,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(width: 12),
              Image.asset(
                'assets/branding/sources/nhee.svg',
                width: 40,
                height: 40,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(width: 12),
              Image.asset(
                'assets/branding/sources/international-eye-optometry-council.svg',
                width: 40,
                height: 40,
                filterQuality: FilterQuality.high,
              ),
            ],
          ),
        ],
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
