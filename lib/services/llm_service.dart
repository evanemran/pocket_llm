import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';

import '../data/model_catalog.dart';

/// Streaming output from a single generation turn.
sealed class GenerationEvent {
  const GenerationEvent();
}

class TokenEvent extends GenerationEvent {
  const TokenEvent(this.token);
  final String token;
}

class ThinkingEvent extends GenerationEvent {
  const ThinkingEvent(this.content);
  final String content;
}

class DoneEvent extends GenerationEvent {
  const DoneEvent(this.stats);
  final GenerationStats stats;
}

/// Timing for the last turn, surfaced in the debug readout.
@immutable
class GenerationStats {
  const GenerationStats({
    required this.firstTokenMs,
    required this.totalMs,
    required this.tokenCount,
  });

  final int firstTokenMs;
  final int totalMs;
  final int tokenCount;

  double get tokensPerSecond {
    final decodeMs = totalMs - firstTokenMs;
    if (decodeMs <= 0 || tokenCount <= 1) return 0;
    return (tokenCount - 1) / (decodeMs / 1000);
  }

  @override
  String toString() =>
      '${firstTokenMs}ms to first token • '
      '${tokensPerSecond.toStringAsFixed(1)} tok/s';
}

/// Runtime configuration for a loaded model.
@immutable
class LlmRuntimeConfig {
  const LlmRuntimeConfig({
    required this.maxTokens,
    required this.maxOutputTokens,
    required this.temperature,
    required this.topK,
    required this.topP,
    required this.thinking,
    required this.systemPrompt,
    required this.backend,
  });

  final int maxTokens;
  final int maxOutputTokens;
  final double temperature;
  final int topK;
  final double topP;
  final bool thinking;
  final String systemPrompt;

  /// Null means "let the engine decide" (tries GPU, falls back to CPU).
  final PreferredBackend? backend;

  /// Only these fields require tearing the model down and reloading it;
  /// the rest can be applied by rebuilding the chat session alone.
  bool requiresReload(LlmRuntimeConfig other) =>
      maxTokens != other.maxTokens || backend != other.backend;

  @override
  bool operator ==(Object other) =>
      other is LlmRuntimeConfig &&
      other.maxTokens == maxTokens &&
      other.maxOutputTokens == maxOutputTokens &&
      other.temperature == temperature &&
      other.topK == topK &&
      other.topP == topP &&
      other.thinking == thinking &&
      other.systemPrompt == systemPrompt &&
      other.backend == backend;

  @override
  int get hashCode => Object.hash(
    maxTokens,
    maxOutputTokens,
    temperature,
    topK,
    topP,
    thinking,
    systemPrompt,
    backend,
  );
}

class LlmException implements Exception {
  const LlmException(this.message, [this.cause]);
  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// The slice of [LlmService] the chat layer needs. Keeping it narrow lets tests
/// drive the chat state machine without a native engine.
abstract interface class ChatEngine {
  /// Runs one turn, emitting tokens and thinking content as they arrive.
  Stream<GenerationEvent> send(String prompt);

  /// Interrupts the current reply, keeping what has already streamed.
  Future<void> stop();

  /// Discards the session's context.
  Future<void> resetSession();

  /// Rebuilds the session around [history].
  Future<void> restoreHistory(List<Message> history);
}

/// Owns the flutter_gemma lifecycle: engine registration, model loading with a
/// GPU-then-CPU fallback, and one chat session at a time.
///
/// Only one generation may be in flight, enforced by [_generating]. The
/// underlying [InferenceChat] handles context-window trimming itself by
/// dropping the oldest turns once `maxTokens - tokenBuffer` is reached.
class LlmService implements ChatEngine {
  LlmService();

  static bool _engineRegistered = false;

  InferenceModel? _model;
  InferenceChat? _chat;
  CatalogModel? _loadedModel;
  LlmRuntimeConfig? _loadedConfig;
  PreferredBackend? _activeBackend;
  GenerationStats? _lastStats;

  bool _generating = false;
  bool _stopRequested = false;

  bool get isLoaded => _model != null && _chat != null;
  CatalogModel? get loadedModel => _loadedModel;
  LlmRuntimeConfig? get loadedConfig => _loadedConfig;
  PreferredBackend? get activeBackend => _activeBackend;
  GenerationStats? get lastStats => _lastStats;
  bool get isGenerating => _generating;
  int get currentTokens => _chat?.currentTokens ?? 0;

  /// Registers the LiteRT-LM engine. Safe to call repeatedly; only the first
  /// call does work.
  static Future<void> initializeEngine({String? huggingFaceToken}) async {
    if (_engineRegistered) return;
    await FlutterGemma.initialize(
      huggingFaceToken: huggingFaceToken,
      inferenceEngines: const [LiteRtLmEngine()],
    );
    FlutterGemma.logLevel = kDebugMode
        ? GemmaLogLevel.info
        : GemmaLogLevel.none;
    _engineRegistered = true;
  }

  /// Loads [model] and opens a chat session.
  ///
  /// When [config.backend] is null this tries GPU first and falls back to CPU,
  /// reporting whichever succeeded via [activeBackend] so the caller can
  /// remember it for next launch.
  Future<void> load({
    required CatalogModel model,
    required LlmRuntimeConfig config,
  }) async {
    if (_generating) {
      throw const LlmException('Cannot reload the model while it is replying.');
    }

    await _disposeModel();

    final attempts = config.backend != null
        ? <PreferredBackend>[config.backend!]
        : <PreferredBackend>[PreferredBackend.gpu, PreferredBackend.cpu];

    Object? lastError;
    for (final backend in attempts) {
      try {
        _model = await FlutterGemma.getActiveModel(
          maxTokens: config.maxTokens,
          preferredBackend: backend,
        );
        _activeBackend = backend;
        break;
      } catch (e) {
        lastError = e;
        await _disposeModel();
        debugPrint('LlmService: $backend load failed: $e');
      }
    }

    if (_model == null) {
      throw LlmException(
        'Could not load ${model.name}. The device may not have enough free '
        'memory, or the download may be incomplete.',
        lastError,
      );
    }

    _loadedModel = model;
    _loadedConfig = config;
    await _openChat(model, config);
  }

  Future<void> _openChat(CatalogModel model, LlmRuntimeConfig config) async {
    final m = _model;
    if (m == null) throw const LlmException('No model loaded.');

    // tokenBuffer reserves headroom for the reply inside the context window;
    // InferenceChat trims the oldest turns once the rest is consumed.
    final buffer = (config.maxOutputTokens + 128).clamp(
      256,
      (config.maxTokens ~/ 2).clamp(256, config.maxTokens),
    );

    // Always enable the thinking stream for models that can emit <think>
    // tags. flutter_gemma discards ThinkingResponse when isThinking is false,
    // which leaves an empty reply if Qwen3 spends the whole budget inside a
    // think block (common when /no_think is ignored). We still honour the
    // user's thinking toggle in [send] via /no_think.
    _chat = await m.createChat(
      temperature: config.temperature,
      topK: config.topK,
      topP: config.topP,
      tokenBuffer: buffer,
      maxOutputTokens: config.maxOutputTokens,
      isThinking: model.supportsThinking,
      modelType: model.modelType,
      systemInstruction: config.systemPrompt.trim().isEmpty
          ? null
          : config.systemPrompt.trim(),
    );
  }

  /// Applies a config change, reloading the engine only when required.
  Future<void> applyConfig(LlmRuntimeConfig config) async {
    final model = _loadedModel;
    final current = _loadedConfig;
    if (model == null || current == null) return;
    if (current == config) return;

    if (current.requiresReload(config)) {
      await load(model: model, config: config);
      return;
    }

    await _chat?.close();
    _chat = null;
    _loadedConfig = config;
    await _openChat(model, config);
  }

  /// Replays [history] into a fresh session so a past conversation continues
  /// with its context intact.
  @override
  Future<void> restoreHistory(List<Message> history) async {
    final chat = _chat;
    if (chat == null) return;
    await chat.clearHistory(replayHistory: history.isEmpty ? null : history);
  }

  @override
  Future<void> resetSession() async {
    final chat = _chat;
    if (chat == null) return;
    await chat.clearHistory();
  }

  /// Runs one turn. Emits [ThinkingEvent]s while the model reasons, then
  /// [TokenEvent]s for the answer, then a single [DoneEvent].
  @override
  Stream<GenerationEvent> send(String prompt) {
    final chat = _chat;
    if (chat == null) {
      return Stream.error(const LlmException('No model loaded.'));
    }
    if (_generating) {
      return Stream.error(
        const LlmException('Already generating a reply. Stop it first.'),
      );
    }
    return _send(chat, prompt);
  }

  Stream<GenerationEvent> _send(InferenceChat chat, String prompt) async* {
    _generating = true;
    _stopRequested = false;
    final watch = Stopwatch()..start();
    int firstTokenMs = 0;
    int tokenCount = 0;

    try {
      // createChat always sets isThinking for reasoning models so think-tag
      // tokens are not dropped. When the user has thinking off, ask the model
      // to skip reasoning the same way flutter_gemma would have.
      var text = prompt;
      final model = _loadedModel;
      final config = _loadedConfig;
      if (model != null &&
          config != null &&
          !config.thinking &&
          model.modelType == ModelType.qwen3) {
        text = '$prompt /no_think';
      }

      await chat.addQueryChunk(Message.text(text: text, isUser: true));

      await for (final response in chat.generateChatResponseAsync()) {
        if (_stopRequested) break;
        switch (response) {
          case TextResponse(:final token):
            if (token.isEmpty) continue;
            if (tokenCount == 0) firstTokenMs = watch.elapsedMilliseconds;
            tokenCount++;
            yield TokenEvent(token);
          case ThinkingResponse(:final content):
            if (content.isEmpty) continue;
            yield ThinkingEvent(content);
          case FunctionCallResponse():
          case ParallelFunctionCallResponse():
            // No tools are advertised, so a tool call here would be a model
            // hallucination; ignoring it keeps the reply as plain text.
            continue;
        }
      }

      watch.stop();
      _lastStats = GenerationStats(
        firstTokenMs: firstTokenMs,
        totalMs: watch.elapsedMilliseconds,
        tokenCount: tokenCount,
      );
      yield DoneEvent(_lastStats!);
    } finally {
      watch.stop();
      _generating = false;
      _stopRequested = false;
    }
  }

  /// Asks the engine to stop mid-reply. Whatever was already streamed is kept.
  @override
  Future<void> stop() async {
    if (!_generating) return;
    _stopRequested = true;
    try {
      await _chat?.stopGeneration();
    } catch (e) {
      debugPrint('LlmService: stopGeneration failed: $e');
    }
  }

  /// Frees native memory. Called when the app is detached or the OS reports
  /// memory pressure.
  Future<void> release() async {
    await stop();
    await _disposeModel();
    _loadedModel = null;
    _loadedConfig = null;
    _activeBackend = null;
  }

  Future<void> _disposeModel() async {
    try {
      await _chat?.close();
    } catch (_) {
      // Already closed or the session died with the model.
    }
    _chat = null;
    try {
      await _model?.close();
    } catch (_) {
      // Same.
    }
    _model = null;
  }
}
