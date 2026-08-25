import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import '../services/llm_service.dart';
import 'model_catalog.dart';

enum AppThemeMode { dark, light, system }

enum FontSizeOption { small, medium, large }

extension FontSizeOptionX on FontSizeOption {
  double get scale => switch (this) {
    FontSizeOption.small => 0.92,
    FontSizeOption.medium => 1.0,
    FontSizeOption.large => 1.12,
  };

  String get label => switch (this) {
    FontSizeOption.small => 'Small',
    FontSizeOption.medium => 'Medium',
    FontSizeOption.large => 'Large',
  };
}

extension AppThemeModeX on AppThemeMode {
  String get label => switch (this) {
    AppThemeMode.dark => 'Dark',
    AppThemeMode.light => 'Light',
    AppThemeMode.system => 'System',
  };

  ThemeMode get flutterMode => switch (this) {
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.system => ThemeMode.system,
  };
}

/// Compute backend choice offered in Settings. `auto` lets [LlmService] try GPU
/// and fall back to CPU.
enum BackendOption { auto, gpu, cpu }

extension BackendOptionX on BackendOption {
  String get label => switch (this) {
    BackendOption.auto => 'Auto',
    BackendOption.gpu => 'GPU',
    BackendOption.cpu => 'CPU',
  };

  PreferredBackend? get preferred => switch (this) {
    BackendOption.auto => null,
    BackendOption.gpu => PreferredBackend.gpu,
    BackendOption.cpu => PreferredBackend.cpu,
  };
}

@immutable
class AppSettings {
  const AppSettings({
    this.activeModelId = ModelCatalog.qwen3DefaultId,
    this.contextSize = 4096,
    this.temperature = 0.7,
    this.maxOutputTokens = 1024,
    this.topK = 40,
    this.topP = 0.95,
    // On for Qwen3: the LiteRT 0.6B bundle answers reliably in thinking mode.
    // The Settings toggle still controls whether the Thinking UI block is
    // emphasised; the engine always captures reasoning tokens.
    this.thinking = true,
    this.backend = BackendOption.auto,
    this.systemPrompt = defaultSystemPrompt,
    this.themeMode = AppThemeMode.dark,
    this.accentName = 'Green',
    this.fontSize = FontSizeOption.medium,
    this.keepScreenOn = true,
    this.autoSaveChats = true,
    this.vibration = false,
    this.speakReplies = false,
    this.speechRate = 0.5,
    this.huggingFaceToken = '',
    this.showDebugStats = false,
  });

  static const String defaultSystemPrompt =
      'You are Pocket LLM, a helpful assistant running entirely on the '
      'user\'s phone. Be accurate and concise. If you are unsure, say so.';

  static const List<int> contextSizeOptions = <int>[1024, 2048, 4096, 8192];
  static const List<int> maxOutputTokenOptions = <int>[256, 512, 1024, 2048];

  final String activeModelId;
  final int contextSize;
  final double temperature;
  final int maxOutputTokens;
  final int topK;
  final double topP;
  final bool thinking;
  final BackendOption backend;
  final String systemPrompt;

  final AppThemeMode themeMode;
  final String accentName;
  final FontSizeOption fontSize;

  final bool keepScreenOn;
  final bool autoSaveChats;
  final bool vibration;

  final bool speakReplies;
  final double speechRate;

  final String huggingFaceToken;
  final bool showDebugStats;

  LlmRuntimeConfig toRuntimeConfig() => LlmRuntimeConfig(
    maxTokens: contextSize,
    maxOutputTokens: maxOutputTokens,
    temperature: temperature,
    topK: topK,
    topP: topP,
    thinking: thinking,
    systemPrompt: systemPrompt,
    backend: backend.preferred,
  );

  AppSettings copyWith({
    String? activeModelId,
    int? contextSize,
    double? temperature,
    int? maxOutputTokens,
    int? topK,
    double? topP,
    bool? thinking,
    BackendOption? backend,
    String? systemPrompt,
    AppThemeMode? themeMode,
    String? accentName,
    FontSizeOption? fontSize,
    bool? keepScreenOn,
    bool? autoSaveChats,
    bool? vibration,
    bool? speakReplies,
    double? speechRate,
    String? huggingFaceToken,
    bool? showDebugStats,
  }) => AppSettings(
    activeModelId: activeModelId ?? this.activeModelId,
    contextSize: contextSize ?? this.contextSize,
    temperature: temperature ?? this.temperature,
    maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
    topK: topK ?? this.topK,
    topP: topP ?? this.topP,
    thinking: thinking ?? this.thinking,
    backend: backend ?? this.backend,
    systemPrompt: systemPrompt ?? this.systemPrompt,
    themeMode: themeMode ?? this.themeMode,
    accentName: accentName ?? this.accentName,
    fontSize: fontSize ?? this.fontSize,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
    autoSaveChats: autoSaveChats ?? this.autoSaveChats,
    vibration: vibration ?? this.vibration,
    speakReplies: speakReplies ?? this.speakReplies,
    speechRate: speechRate ?? this.speechRate,
    huggingFaceToken: huggingFaceToken ?? this.huggingFaceToken,
    showDebugStats: showDebugStats ?? this.showDebugStats,
  );
}
