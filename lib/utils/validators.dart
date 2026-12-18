// Shared credential validation for sign-up, sign-in, password reset and
// password change. Email and password rules must stay identical on every
// screen so a typo like `.cok` or a weak password cannot slip through.

// Generic (gTLD) endings accepted by isValidEmail. Two-letter endings are
// accepted separately as country codes (`.tz`, `.ke`, `.uk`, ...).
const Set<String> _validGenericTlds = {
  'com',
  'net',
  'org',
  'edu',
  'gov',
  'mil',
  'int',
  'info',
  'biz',
  'name',
  'pro',
  'mobi',
  'asia',
  'tel',
  'travel',
  'jobs',
  'cat',
  'coop',
  'aero',
  'museum',
  'post',
  'app',
  'dev',
  'cloud',
  'tech',
  'online',
  'site',
  'store',
  'shop',
  'blog',
  'health',
  'care',
  'clinic',
  'doctor',
  'medical',
  'life',
  'world',
  'today',
  'email',
  'digital',
  'agency',
  'solutions',
  'services',
  'live',
  'link',
  'xyz',
  'work',
  'art',
  'design',
  'media',
  'news',
  'social',
  'africa',
  'academy',
  'foundation',
  'institute',
};

final RegExp _emailLocal = RegExp(
  r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+$",
);
final RegExp _domainLabel = RegExp(
  r'^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$',
);
final RegExp _tldLetters = RegExp(r'^[A-Za-z]{2,}$');

/// True when [raw] is a syntactically valid email with a real-looking TLD.
/// Rejects typos such as `name@example.cok` and missing/multiple `@`.
bool isValidEmail(String raw) {
  final email = raw.trim();
  if (email.isEmpty || email.length > 254) return false;
  final parts = email.split('@');
  if (parts.length != 2) return false;

  final local = parts[0];
  final domain = parts[1];
  if (local.isEmpty || local.length > 64) return false;
  if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
    return false;
  }
  if (!_emailLocal.hasMatch(local)) return false;

  final labels = domain.split('.');
  if (labels.length < 2) return false;
  for (final label in labels) {
    if (label.isEmpty || label.length > 63) return false;
    if (!_domainLabel.hasMatch(label)) return false;
  }

  final tld = labels.last.toLowerCase();
  if (!_tldLetters.hasMatch(tld)) return false;
  if (tld.length == 2) return true; // Country-code TLD (tz, ke, uk, ...).
  return _validGenericTlds.contains(tld);
}

/// One password requirement, used by the strength meter and setup checklist.
class PasswordRules {
  PasswordRules(String value)
    : length = value.length >= 8,
      mixedCase =
          RegExp(r'[a-z]').hasMatch(value) &&
          RegExp(r'[A-Z]').hasMatch(value),
      number = RegExp(r'[0-9]').hasMatch(value),
      symbol = RegExp(r'[^A-Za-z0-9\s]').hasMatch(value);

  final bool length;
  final bool mixedCase;
  final bool number;
  final bool symbol;

  int get score => [length, mixedCase, number, symbol].where((met) => met).length;

  /// All four requirements must be met before an account can be created or a
  /// password changed.
  bool get isStrong => length && mixedCase && number && symbol;
}

bool isStrongPassword(String value) => PasswordRules(value).isStrong;
