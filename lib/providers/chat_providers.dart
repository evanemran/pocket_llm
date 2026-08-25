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

    // Rebuild the session from everything *before* the prompt; _streamReply
    // feeds the prompt itself, so replaying it here would duplicate the turn.
    try {
      await _llm.restoreHistory(
        messages
            .sublist(0, lastUserIndex)
            .where((m) => !m.isError)
            .map((m) => gemma.Message(text: m.content, isUser: m.isUser))
            .toList(),
      );
    } catch (e) {
      debugPrint('ChatController: regenerate replay failed: $e');
    }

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

    // Rebuild the native session from cleaned UI history so a prior turn that
    // leaked <|endoftext|> / </think> cannot steer this answer.
    await _resyncEngineHistory(includeLastUser: false);

    final stream = _llm.send(prompt);

    final completer = Completer<void>();
    _subscription = stream.listen(
      (event) {
        switch (event) {
          case TokenEvent(:final token):
            answer.write(token);
            final raw = answer.toString();
            if (!stopRequested && ModelOutputCleaner.containsStopToken(raw)) {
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
            _updateLast(
              (m) => m.copyWith(
                thinking: ModelOutputCleaner.clean(
                  thinking.toString(),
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

  Future<void> _finishReply(
    String content,
    String thinking, {
    String? errorMessage,
  }) async {
    var answer = ModelOutputCleaner.finalize(content);
    var thought = ModelOutputCleaner.finalize(thinking);

    // Qwen3 sometimes never leaves <think>…</think>. Promote that text so the
    // bubble is not left empty / replaced with a generic error.
    if (answer.isEmpty && thought.isNotEmpty) {
      answer = thought;
      thought = '';
    }

    final hasText = answer.isNotEmpty;
    final finalContent = hasText
        ? answer
        : (errorMessage ?? 'The model returned an empty reply.');

    _updateLast(
      (m) => m.copyWith(
        content: finalContent,
        thinking: thought.isEmpty ? null : thought,
        clearThinking: thought.isEmpty,
        isStreaming: false,
        isError: !hasText && errorMessage != null,
      ),
    );

    state = state.copyWith(
      isGenerating: false,
      error: hasText ? null : errorMessage,
      clearError: hasText,
    );

    await _persistLast();
    // Drop any raw stop tokens from the native KV cache before the next turn.
    await _resyncEngineHistory(includeLastUser: true);
  }

  /// Rebuilds the LiteRT conversation from the cleaned UI transcript.
  ///
  /// [includeLastUser] is false right before [send] feeds the new prompt, and
  /// true after a reply is finished so the assistant turn is included.
  Future<void> _resyncEngineHistory({required bool includeLastUser}) async {
    final messages = state.messages
        .where((m) => !m.isError && !m.isStreaming)
        .where((m) => m.content.trim().isNotEmpty)
        .toList();
    if (!includeLastUser && messages.isNotEmpty && messages.last.isUser) {
      messages.removeLast();
    }
    final replay = messages
        .map((m) => gemma.Message(text: m.content, isUser: m.isUser))
        .toList();
    try {
      await _llm.restoreHistory(replay);
    } catch (e) {
      debugPrint('ChatController: history resync failed: $e');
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
