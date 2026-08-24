import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';
import 'model_catalog.dart';

/// Reads and writes [AppSettings] to shared_preferences.
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsStore> open() async =>
      SettingsStore(await SharedPreferences.getInstance());

  static const _kActiveModel = 'activeModelId';
  static const _kContextSize = 'contextSize';
  static const _kTemperature = 'temperature';
  static const _kMaxOutputTokens = 'maxOutputTokens';
  static const _kTopK = 'topK';
  static const _kTopP = 'topP';
  static const _kThinking = 'thinking';
  static const _kBackend = 'backend';
  static const _kSystemPrompt = 'systemPrompt';
  static const _kThemeMode = 'themeMode';
  static const _kAccent = 'accentName';
  static const _kFontSize = 'fontSize';
  static const _kKeepScreenOn = 'keepScreenOn';
  static const _kAutoSave = 'autoSaveChats';
  static const _kVibration = 'vibration';
  static const _kSpeakReplies = 'speakReplies';
  static const _kSpeechRate = 'speechRate';
  static const _kHfToken = 'huggingFaceToken';
  static const _kDebugStats = 'showDebugStats';

  AppSettings load() {
    const fallback = AppSettings();
    return AppSettings(
      activeModelId:
          _prefs.getString(_kActiveModel) ?? ModelCatalog.qwen3DefaultId,
      contextSize: _prefs.getInt(_kContextSize) ?? fallback.contextSize,
      temperature: _prefs.getDouble(_kTemperature) ?? fallback.temperature,
      maxOutputTokens:
          _prefs.getInt(_kMaxOutputTokens) ?? fallback.maxOutputTokens,
      topK: _prefs.getInt(_kTopK) ?? fallback.topK,
      topP: _prefs.getDouble(_kTopP) ?? fallback.topP,
      thinking: _prefs.getBool(_kThinking) ?? fallback.thinking,
      backend: _enumByName(
        BackendOption.values,
        _prefs.getString(_kBackend),
        fallback.backend,
      ),
      systemPrompt: _prefs.getString(_kSystemPrompt) ?? fallback.systemPrompt,
      themeMode: _enumByName(
        AppThemeMode.values,
        _prefs.getString(_kThemeMode),
        fallback.themeMode,
      ),
      accentName: _prefs.getString(_kAccent) ?? fallback.accentName,
      fontSize: _enumByName(
        FontSizeOption.values,
        _prefs.getString(_kFontSize),
        fallback.fontSize,
      ),
      keepScreenOn: _prefs.getBool(_kKeepScreenOn) ?? fallback.keepScreenOn,
      autoSaveChats: _prefs.getBool(_kAutoSave) ?? fallback.autoSaveChats,
      vibration: _prefs.getBool(_kVibration) ?? fallback.vibration,
      speakReplies: _prefs.getBool(_kSpeakReplies) ?? fallback.speakReplies,
      speechRate: _prefs.getDouble(_kSpeechRate) ?? fallback.speechRate,
      huggingFaceToken:
          _prefs.getString(_kHfToken) ?? fallback.huggingFaceToken,
      showDebugStats: _prefs.getBool(_kDebugStats) ?? fallback.showDebugStats,
    );
  }

  Future<void> save(AppSettings s) async {
    await Future.wait<void>([
      _prefs.setString(_kActiveModel, s.activeModelId),
      _prefs.setInt(_kContextSize, s.contextSize),
      _prefs.setDouble(_kTemperature, s.temperature),
      _prefs.setInt(_kMaxOutputTokens, s.maxOutputTokens),
      _prefs.setInt(_kTopK, s.topK),
      _prefs.setDouble(_kTopP, s.topP),
      _prefs.setBool(_kThinking, s.thinking),
      _prefs.setString(_kBackend, s.backend.name),
      _prefs.setString(_kSystemPrompt, s.systemPrompt),
      _prefs.setString(_kThemeMode, s.themeMode.name),
      _prefs.setString(_kAccent, s.accentName),
      _prefs.setString(_kFontSize, s.fontSize.name),
      _prefs.setBool(_kKeepScreenOn, s.keepScreenOn),
      _prefs.setBool(_kAutoSave, s.autoSaveChats),
      _prefs.setBool(_kVibration, s.vibration),
      _prefs.setBool(_kSpeakReplies, s.speakReplies),
      _prefs.setDouble(_kSpeechRate, s.speechRate),
      _prefs.setString(_kHfToken, s.huggingFaceToken),
      _prefs.setBool(_kDebugStats, s.showDebugStats),
    ]);
  }

  static T _enumByName<T extends Enum>(
    List<T> values,
    String? name,
    T fallback,
  ) {
    if (name == null) return fallback;
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }
}
