import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import '../theme.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  // The app ships no AI key and reads none from the build: every AI call goes
  // to the hosted AskOptSam brain (lib/services/hosted_brain.dart), whose key
  // lives in the website's server environment. A user may still paste their
  // own Gemini key in Settings; it is kept in the device keystore, never in
  // the app.

  static const String firebaseApiKey =
      'AIzaSyAqo0EzZdzY4loA3-HTyer7XFcXUfRbXQk';

  static const _apiKeyStore = 'gemini_api_key_v3';
  static const _modelKey = 'gemini_model_v3';
  static const _speechRateKey = 'speech_rate';
  static const _textScaleKey = 'text_scale';
  static const _themeKey = 'theme_mode';
  static const _languageKey = 'language';
  static const _onboardedKey = 'onboarded';
  static const _autoSpeakKey = 'auto_speak';
  static const _geminiVoiceKey = 'gemini_voice';
  static const _temperatureKey = 'ai_temperature';
  static const _memoryEnabledKey = 'ai_memory_enabled';
  static const _responseStyleKey = 'ai_response_style';
  static const _consentDoneKey = 'consent_done';
  static const _allowAnalyticsKey = 'allow_analytics';
  static const _allowCrashKey = 'allow_crash';
  static const _allowAiShareKey = 'allow_ai_share';

  /// Personalization presets: how the chat AI should answer. Each preset
  /// also sets the generation temperature.
  static const responseStyles = <String, double>{
    'brief': 0.3,
    'balanced': 0.4,
    'detailed': 0.65,
  };

  final FlutterSecureStorage _secure = const FlutterSecureStorage();
  SharedPreferences? _prefs;

  String _apiKey = '';
  String _model = 'gemini-3.5-flash-lite';
  double _speechRate = 0.5;
  double _textScale = 1.0;
  AppThemeMode _themeMode = AppThemeMode.daylight;
  AppLanguage _language = AppLanguage.sw;
  bool _hasOnboarded = false;
  bool _autoSpeak = true;
  String _geminiVoice = 'Charon';
  double _temperature = 0.4;
  String _responseStyle = 'balanced';
  bool _memoryEnabled = true;
  bool _consentDone = false;
  bool _allowAnalytics = true;
  bool _allowCrash = true;
  bool _allowAiShare = false;

  static bool _isKnownDeadKey(String key) {
    final k = key.trim();
    return k.isEmpty || k == firebaseApiKey;
  }

  String get apiKey => _isKnownDeadKey(_apiKey) ? '' : _apiKey.trim();
  String get model => _model;
  double get speechRate => _speechRate;
  double get textScale => _textScale;
  AppThemeMode get themeMode => _themeMode;
  AppLanguage get language => _language;
  S get strings => S(_language);
  bool get hasOnboarded => _hasOnboarded;
  bool get autoSpeak => _autoSpeak;
  String get geminiVoice => _geminiVoice;

  /// Chat AI response style: low = precise, high = creative.
  double get temperature => _temperature;

  /// Personalization preset chosen by the user in the chat AI settings:
  /// 'brief' | 'balanced' | 'detailed'. Drives both the temperature and
  /// the reply-style instruction sent to the model.
  String get responseStyle => _responseStyle;

  /// Whether the AI may remember facts from past chats and reuse them in
  /// new conversations. User-controlled from the chat AI settings.
  bool get memoryEnabled => _memoryEnabled;
  bool get consentDone => _consentDone;
  bool get allowAnalytics => _allowAnalytics;
  bool get allowCrash => _allowCrash;
  bool get allowAiShare => _allowAiShare;
  bool get isConfigured => apiKey.isNotEmpty;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final stored = await _secure.read(key: _apiKeyStore);
      _apiKey = (stored != null && !_isKnownDeadKey(stored))
          ? stored.trim()
          : '';
    } catch (_) {
      _apiKey = '';
    }
    final savedModel = _prefs!.getString(_modelKey);
    _model =
        (savedModel == null ||
            savedModel == 'gemini-2.5-flash' ||
            savedModel == 'gemini-3.8-flash')
        ? 'gemini-3.5-flash-lite'
        : savedModel;
    _speechRate = _prefs!.getDouble(_speechRateKey) ?? _speechRate;
    _textScale = _prefs!.getDouble(_textScaleKey) ?? _textScale;
    final themeName = _prefs!.getString(_themeKey);
    _themeMode = AppThemeMode.values.firstWhere(
      (mode) => mode.name == themeName,
      orElse: () => AppThemeMode.daylight,
    );
    final languageName = _prefs!.getString(_languageKey);
    _language = AppLanguage.values.firstWhere(
      (language) => language.name == languageName,
      orElse: () => AppLanguage.sw,
    );
    _hasOnboarded = _prefs!.getBool(_onboardedKey) ?? false;
    _autoSpeak = _prefs!.getBool(_autoSpeakKey) ?? true;
    _geminiVoice = _prefs!.getString(_geminiVoiceKey) ?? _geminiVoice;
    _temperature = (_prefs!.getDouble(_temperatureKey) ?? _temperature).clamp(
      0.0,
      1.0,
    );
    final savedStyle = _prefs!.getString(_responseStyleKey);
    if (savedStyle != null && responseStyles.containsKey(savedStyle)) {
      _responseStyle = savedStyle;
      _temperature = responseStyles[savedStyle]!;
    } else if (savedStyle == null && _prefs!.containsKey(_temperatureKey)) {
      // Migrate the old Precise/Balanced/Creative slider position.
      _responseStyle = _temperature <= 0.3
          ? 'brief'
          : _temperature >= 0.6
          ? 'detailed'
          : 'balanced';
      _temperature = responseStyles[_responseStyle]!;
    }
    _memoryEnabled = _prefs!.getBool(_memoryEnabledKey) ?? true;
    _consentDone = _prefs!.getBool(_consentDoneKey) ?? false;
    _allowAnalytics = _prefs!.getBool(_allowAnalyticsKey) ?? true;
    _allowCrash = _prefs!.getBool(_allowCrashKey) ?? true;
    _allowAiShare = _prefs!.getBool(_allowAiShareKey) ?? false;
    notifyListeners();
  }

  Future<void> setApiKey(String value) async {
    final trimmed = value.trim();
    _apiKey = trimmed;
    try {
      await _secure.write(key: _apiKeyStore, value: _apiKey);
    } catch (_) {
      // Secure storage is unavailable on some devices; keep the in-memory key.
    }
    notifyListeners();
  }

  Future<void> setModel(String value) async {
    _model = value;
    await _prefs?.setString(_modelKey, value);
    notifyListeners();
  }

  Future<void> setSpeechRate(double value) async {
    _speechRate = value.clamp(0.25, 2.0);
    await _prefs?.setDouble(_speechRateKey, _speechRate);
    notifyListeners();
  }

  Future<void> setTextScale(double value) async {
    _textScale = value.clamp(1.0, 2.0);
    await _prefs?.setDouble(_textScaleKey, _textScale);
    notifyListeners();
  }

  Future<void> setThemeMode(AppThemeMode value) async {
    _themeMode = value;
    await _prefs?.setString(_themeKey, value.name);
    notifyListeners();
  }

  Future<void> setLanguage(AppLanguage value) async {
    _language = value;
    await _prefs?.setString(_languageKey, value.name);
    notifyListeners();
  }

  Future<void> setAutoSpeak(bool value) async {
    _autoSpeak = value;
    await _prefs?.setBool(_autoSpeakKey, value);
    notifyListeners();
  }

  Future<void> setGeminiVoice(String value) async {
    _geminiVoice = value;
    await _prefs?.setString(_geminiVoiceKey, value);
    notifyListeners();
  }

  Future<void> setTemperature(double value) async {
    _temperature = value.clamp(0.0, 1.0);
    await _prefs?.setDouble(_temperatureKey, _temperature);
    notifyListeners();
  }

  Future<void> setResponseStyle(String value) async {
    if (!responseStyles.containsKey(value)) return;
    _responseStyle = value;
    _temperature = responseStyles[value]!;
    await _prefs?.setString(_responseStyleKey, value);
    await _prefs?.setDouble(_temperatureKey, _temperature);
    notifyListeners();
  }

  Future<void> setMemoryEnabled(bool value) async {
    _memoryEnabled = value;
    await _prefs?.setBool(_memoryEnabledKey, value);
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _hasOnboarded = true;
    await _prefs?.setBool(_onboardedKey, true);
    notifyListeners();
  }

  /// Saves the privacy consent choices. Each choice can be changed later in
  /// Settings; [allowAiShare] is off unless the user turns it on.
  Future<void> setConsent({
    required bool allowAnalytics,
    required bool allowCrash,
    required bool allowAiShare,
  }) async {
    _allowAnalytics = allowAnalytics;
    _allowCrash = allowCrash;
    _allowAiShare = allowAiShare;
    _consentDone = true;
    await _prefs?.setBool(_consentDoneKey, true);
    await _prefs?.setBool(_allowAnalyticsKey, allowAnalytics);
    await _prefs?.setBool(_allowCrashKey, allowCrash);
    await _prefs?.setBool(_allowAiShareKey, allowAiShare);
    notifyListeners();
  }
}
