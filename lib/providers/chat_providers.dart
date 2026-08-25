import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chat_repository.dart';
import '../data/models/chat_models.dart';
import '../services/llm_service.dart';
import '../services/think_tag_cleaner.dart';
import '../services/voice/native_speech_service.dart';
import 'core_providers.dart';
import 'model_providers.dart';

@immutable
class ChatState {
  const ChatState({
    this.conversation,
    this.messages = const <ChatMessage>[],
    this.isGenerating = false,
    this.error,
  });

  final Conversation? conversation;
  final List<ChatMessage> messages;
  final bool isGenerating;
  final String? error;

  bool get isEmpty => messages.isEmpty;

  ChatState copyWith({
    Conversation? conversation,
    List<ChatMessage>? messages,
    bool? isGenerating,
    String? error,
    bool clearError = false,
    bool clearConversation = false,
  }) => ChatState(
    conversation: clearConversation
        ? null
        : (conversation ?? this.conversation),
    messages: messages ?? this.messages,
    isGenerating: isGenerating ?? this.isGenerating,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Owns the active conversation: sending turns, streaming tokens into the last
/// message, persistence, and speaking replies.
class ChatController extends StateNotifier<ChatState> {
  ChatController(this._ref) : super(const ChatState());

  final Ref _ref;
  StreamSubscription<GenerationEvent>? _subscription;
  final SentenceChunker _chunker = SentenceChunker();

  ChatRepository get _repo => _ref.read(chatRepositoryProvider);
  ChatEngine get _llm => _ref.read(chatEngineProvider);

  /// Clears the board for a brand new conversation. The database row is created
  /// lazily on the first message so empty chats never pile up.
  Future<void> newConversation() async {
    await _cancelStream();
    await _llm.resetSession();
    _chunker.clear();
    state = const ChatState();
  }

  /// Loads a stored conversation and replays it into the engine so follow-up
  /// questions keep their context.
  Future<void> openConversation(Conversation conversation) async {
    await _cancelStream();
    _chunker.clear();

    final messages = await _repo.messagesFor(conversation.id);
    state = ChatState(conversation: conversation, messages: messages);

    final replay = messages
        .where((m) => !m.isError)
        .map(
          (m) => gemma.Message(text: m.content, isUser: m.isUser),
        )
        .toList();

    try {
      await _llm.restoreHistory(replay);
    } catch (e) {
      debugPrint('ChatController: could not replay history: $e');
    }
  }

  Future<void> send(String text) async {
    final prompt = text.trim();
    if (prompt.isEmpty || state.isGenerating) return;

    // Claim the turn before the first await, otherwise a double tap on send
    // slips two generations past the guard.
    state = state.copyWith(isGenerating: true, clearError: true);

    final autoSave = _ref.read(settingsProvider).autoSaveChats;

    var conversation = state.conversation;
    if (conversation == null && autoSave) {
      conversation = await _repo.createConversation(
        title: _titleFrom(prompt),
        modelId: _ref.read(modelControllerProvider).activeId,
      );
    }

    final userMessage = ChatMessage(
      role: ChatRole.user,
      content: prompt,
      createdAt: DateTime.now(),
    );

    int? userId;
    if (conversation != null && autoSave) {
      userId = await _repo.addMessage(conversation.id, userMessage);
    }

    state = state.copyWith(
      conversation: conversation,
      messages: [...state.messages, userMessage.copyWith(id: userId)],
      clearError: true,
    );

    await _streamReply(prompt);
  }

  /// Drops the last assistant reply and asks the same question again.
  Future<void> regenerate() async {
    if (state.isGenerating) return;
    final messages = state.messages;
    if (messages.isEmpty) return;

    final lastUserIndex = messages.lastIndexWhere((m) => m.isUser);
    if (lastUserIndex == -1) return;

    state = state.copyWith(isGenerating: true, clearError: true);

    final prompt = messages[lastUserIndex].content;
    final keep = messages.sublist(0, lastUserIndex + 1);

    final conversation = state.conversation;
    if (conversation != null) {
      for (final m in messages.sublist(lastUserIndex + 1)) {
        if (m.id != null) await _repo.deleteMessage(m.id!);
      }
    }

    state = state.copyWith(messages: keep, clearError: true);

    // _streamReply resets the native session and rebuilds clean context from
    // the UI transcript, so we do not replay into LiteRT here.
    await _streamReply(prompt);
  }

  Future<void> _streamReply(String prompt) async {
    final settings = _ref.read(settingsProvider);
    final placeholder = ChatMessage(
      role: ChatRole.assistant,
      content: '',
      createdAt: DateTime.now(),
      isStreaming: true,
    );

    state = state.copyWith(
      messages: [...state.messages, placeholder],
      isGenerating: true,
    );

    final answer = StringBuffer();
    final thinking = StringBuffer();
    var stopRequested = false;
    _chunker.clear();

    final synth = _ref.read(speechSynthesizerProvider);
    if (settings.speakReplies) {
      await synth.setRate(settings.speechRate);
      await synth.stop();
    }

    // LiteRT keeps raw assistant text (including <|endoftext|> / runaway
    // loops) in its KV cache. Replaying that poisons the next answer — so we
    // always start a fresh native session and, when needed, pass a short
    // *cleaned* transcript in the prompt text instead.
    try {
      await _llm.resetSession();
    } catch (e) {
      debugPrint('ChatController: resetSession failed: $e');
    }

    final stream = _llm.send(_promptWithCleanContext(prompt));

    final completer = Completer<void>();
    _subscription = stream.listen(
      (event) {
        switch (event) {
          case TokenEvent(:final token):
            answer.write(token);
            final raw = answer.toString();
            if (!stopRequested &&
                (ModelOutputCleaner.containsStopToken(raw) ||
                    ModelOutputCleaner.isRunawayRepetition(raw))) {
              stopRequested = true;
              unawaited(_llm.stop());
            }
            final visible = ModelOutputCleaner.clean(raw, streaming: true);
            _updateLast(
              (m) => m.copyWith(content: visible, isStreaming: true),
            );
            if (settings.speakReplies) {
              final sentence = _chunker.add(token);
              if (sentence != null) {
                final spoken = ModelOutputCleaner.clean(sentence);
                if (spoken.trim().isNotEmpty) synth.speak(spoken);
              }
            }
          case ThinkingEvent(:final content):
            thinking.write(content);
            final rawThought = thinking.toString();
            if (!stopRequested &&
                ModelOutputCleaner.isRunawayRepetition(rawThought)) {
              stopRequested = true;
              unawaited(_llm.stop());
            }
            _updateLast(
              (m) => m.copyWith(
                thinking: ModelOutputCleaner.clean(
                  rawThought,
                  streaming: true,
                ),
                isStreaming: true,
              ),
            );
          case DoneEvent(:final stats):
            _ref.read(modelControllerProvider.notifier).recordStats(stats);
        }
      },
      onError: (Object e) async {
        await _finishReply(
          answer.toString(),
          thinking.toString(),
          errorMessage: e is LlmException ? e.message : e.toString(),
        );
        if (!completer.isCompleted) completer.complete();
      },
      onDone: () async {
        if (settings.speakReplies) {
          final rest = _chunker.flush();
          if (rest != null) {
            final spoken = ModelOutputCleaner.clean(rest);
            if (spoken.trim().isNotEmpty) synth.speak(spoken);
          }
        }
        await _finishReply(answer.toString(), thinking.toString());
        if (!completer.isCompleted) completer.complete();
      },
      cancelOnError: true,
    );

    await completer.future;
  }

  /// Builds the string actually sent to the model: optional clean prior turns
  /// plus the new user prompt. Skips unusable assistant replies so filler /
  /// endoftext / zero-loops cannot steer generation.
  String _promptWithCleanContext(String prompt) {
    final prior = state.messages
        .where((m) => !m.isStreaming && !m.isError)
        .where((m) => m.content.trim().isNotEmpty)
        .where(
          (m) => m.isUser || !ModelOutputCleaner.isUnusableAssistantReply(m.content),
        )
        .toList();

    if (prior.isNotEmpty &&
        prior.last.isUser &&
        prior.last.content.trim() == prompt.trim()) {
      prior.removeLast();
    }

    if (prior.isEmpty) return prompt;

    final ctx =
        prior.length > 4 ? prior.sublist(prior.length - 4) : prior;
    final buf = StringBuffer();
    for (final m in ctx) {
      buf.writeln('${m.isUser ? 'User' : 'Assistant'}: ${m.content.trim()}');
    }
    buf.write('User: $prompt');
    return buf.toString();
  }

  Future<void> _finishReply(
    String content,
    String thinking, {
    String? errorMessage,
  }) async {
    var answer = ModelOutputCleaner.finalize(content);
    var thought = ModelOutputCleaner.finalize(thinking);
    final lookedBroken = ModelOutputCleaner.containsStopToken(content) ||
        ModelOutputCleaner.isRunawayRepetition(content) ||
        ModelOutputCleaner.isRunawayRepetition(thinking);

    // Qwen3 sometimes never leaves <think>…</think>. Promote that text so the
    // bubble is not left empty / replaced with a generic error.
    if (answer.isEmpty && thought.isNotEmpty) {
      answer = thought;
      thought = '';
    }

    final unusable =
        answer.isNotEmpty && ModelOutputCleaner.isUnusableAssistantReply(answer);
    final hasText = answer.isNotEmpty && !unusable;
    final stuckMessage =
        'The model got stuck generating nonsense. '
        'Tap Regenerate, or start a New Chat.';
    final finalContent = hasText
        ? answer
        : (errorMessage ??
              (lookedBroken || unusable
                  ? stuckMessage
                  : 'The model returned an empty reply.'));

    _updateLast(
      (m) => m.copyWith(
        content: finalContent,
        thinking: thought.isEmpty ? null : thought,
        clearThinking: thought.isEmpty,
        isStreaming: false,
        isError: !hasText,
      ),
    );

    state = state.copyWith(
      isGenerating: false,
      error: hasText ? null : (errorMessage ?? finalContent),
      clearError: hasText,
    );

    await _persistLast();

    // Never leave a polluted native session around for the next send.
    try {
      await _llm.resetSession();
    } catch (e) {
      debugPrint('ChatController: post-reply reset failed: $e');
    }
  }

  Future<void> _persistLast() async {
    final conversation = state.conversation;
    if (conversation == null) return;
    if (!_ref.read(settingsProvider).autoSaveChats) return;
    if (state.messages.isEmpty) return;

    final last = state.messages.last;
    if (last.isUser) return;

    if (last.id == null) {
      final id = await _repo.addMessage(conversation.id, last);
      _updateLast((m) => m.copyWith(id: id));
    } else {
      await _repo.updateMessage(last);
    }
  }

  void _updateLast(ChatMessage Function(ChatMessage) mutate) {
    if (!mounted || state.messages.isEmpty) return;
    final updated = [...state.messages];
    updated[updated.length - 1] = mutate(updated.last);
    state = state.copyWith(messages: updated);
  }

  /// Stops generation but keeps whatever has already streamed in.
  Future<void> stop() async {
    if (!state.isGenerating) return;
    await _ref.read(speechSynthesizerProvider).stop();
    await _llm.stop();
  }

  Future<void> _cancelStream() async {
    await _subscription?.cancel();
    _subscription = null;
    if (state.isGenerating) {
      await _llm.stop();
      state = state.copyWith(isGenerating: false);
    }
    await _ref.read(speechSynthesizerProvider).stop();
  }

  Future<void> renameConversation(String title) async {
    final conversation = state.conversation;
    if (conversation == null) return;
    await _repo.renameConversation(conversation.id, title);
    state = state.copyWith(conversation: conversation.copyWith(title: title));
  }

  static String _titleFrom(String prompt) {
    final oneLine = prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (oneLine.length <= 40) return oneLine;
    return '${oneLine.substring(0, 40).trimRight()}…';
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final chatControllerProvider = StateNotifierProvider<ChatController, ChatState>(
  (ref) => ChatController(ref),
);

/// Conversation list for the drawer. Invalidated whenever chats change.
final conversationsProvider = FutureProvider<List<Conversation>>((ref) async {
  // Re-read when the active conversation changes so the drawer stays current.
  ref.watch(chatControllerProvider.select((s) => s.conversation?.id));
  ref.watch(chatControllerProvider.select((s) => s.messages.length));
  return ref.watch(chatRepositoryProvider).listConversations();
});
