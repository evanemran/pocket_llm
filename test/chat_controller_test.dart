import 'dart:async';

import 'package:flutter_gemma/flutter_gemma.dart' as gemma;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/app_settings.dart';
import 'package:pocket_llm/data/chat_repository.dart';
import 'package:pocket_llm/data/db/app_database.dart';
import 'package:pocket_llm/data/model_catalog.dart';
import 'package:pocket_llm/data/models/chat_models.dart';
import 'package:pocket_llm/data/settings_store.dart';
import 'package:pocket_llm/providers/chat_providers.dart';
import 'package:pocket_llm/providers/core_providers.dart';
import 'package:pocket_llm/services/llm_service.dart';
import 'package:pocket_llm/services/model_install_service.dart';
import 'package:pocket_llm/services/voice/speech_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A scripted engine: emits the tokens it is given, and records what it was
/// asked so tests can assert on prompts and replayed history.
class FakeChatEngine implements ChatEngine {
  FakeChatEngine({this.tokens = const ['Hello', ' there'], this.thinking});

  List<String> tokens;
  String? thinking;
  Object? errorToThrow;

  final List<String> prompts = <String>[];
  final List<List<gemma.Message>> replays = <List<gemma.Message>>[];
  int resetCount = 0;
  int stopCount = 0;

  /// Completes when a turn has started, so tests can assert mid-stream.
  Completer<void>? gate;

  @override
  Stream<GenerationEvent> send(String prompt) async* {
    prompts.add(prompt);

    if (errorToThrow != null) throw errorToThrow!;

    if (thinking != null) yield ThinkingEvent(thinking!);

    if (gate != null) await gate!.future;

    for (final token in tokens) {
      yield TokenEvent(token);
    }
    yield DoneEvent(
      GenerationStats(
        firstTokenMs: tokens.isEmpty ? 0 : 10,
        totalMs: 20,
        tokenCount: tokens.length,
      ),
    );
  }

  @override
  Future<void> stop() async => stopCount++;

  @override
  Future<void> resetSession() async => resetCount++;

  @override
  Future<void> restoreHistory(List<gemma.Message> history) async =>
      replays.add(history);
}

/// Reports nothing installed, so [ModelController] settles on `needsSetup`
/// without reaching for the native plugin.
class FakeInstallService extends ModelInstallService {
  @override
  Future<Set<String>> installedModelIds() async => <String>{};

  @override
  CatalogModel? activeModel() => null;
}

class FakeSynthesizer implements SpeechSynthesizer {
  final List<String> spoken = <String>[];
  bool stopped = false;

  @override
  bool get isSpeaking => false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async => stopped = true;

  @override
  Future<void> setRate(double rate) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late FakeChatEngine engine;
  late FakeSynthesizer synth;
  late ProviderContainer container;

  Future<ProviderContainer> makeContainer({AppSettings? settings}) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = await SettingsStore.open();
    if (settings != null) await store.save(settings);

    db = AppDatabase(fileName: inMemoryDatabasePath);
    engine = FakeChatEngine();
    synth = FakeSynthesizer();

    return ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(store),
        appDatabaseProvider.overrideWithValue(db),
        chatRepositoryProvider.overrideWithValue(ChatRepository(db)),
        chatEngineProvider.overrideWithValue(engine),
        speechSynthesizerProvider.overrideWithValue(synth),
        modelInstallServiceProvider.overrideWithValue(FakeInstallService()),
      ],
    );
  }

  setUp(() async {
    container = await makeContainer();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  ChatController controllerOf(ProviderContainer c) =>
      c.read(chatControllerProvider.notifier);

  test('sending a message appends the user turn then the streamed reply', () async {
    final controller = controllerOf(container);

    await controller.send('Hi');

    final state = container.read(chatControllerProvider);
    expect(state.messages, hasLength(2));
    expect(state.messages.first.isUser, isTrue);
    expect(state.messages.first.content, 'Hi');
    expect(state.messages.last.isUser, isFalse);
    expect(state.messages.last.content, 'Hello there');
    expect(state.messages.last.isStreaming, isFalse);
    expect(state.isGenerating, isFalse);
    expect(engine.prompts, ['Hi']);
  });

  test('blank input is ignored', () async {
    final controller = controllerOf(container);

    await controller.send('   ');

    expect(container.read(chatControllerProvider).messages, isEmpty);
    expect(engine.prompts, isEmpty);
  });

  test('a second send is refused while one reply is still streaming', () async {
    final controller = controllerOf(container);
    engine.gate = Completer<void>();

    final first = controller.send('First');
    // The guard is claimed synchronously, so this must be dropped outright.
    final second = controller.send('Second');

    engine.gate!.complete();
    await Future.wait([first, second]);

    expect(engine.prompts, ['First']);
    expect(container.read(chatControllerProvider).messages, hasLength(2));
  });

  test('thinking content lands on the reply, separate from the answer', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.thinking = 'Considering the question.';

    await controllerOf(container).send('Why?');

    final reply = container.read(chatControllerProvider).messages.last;
    expect(reply.thinking, 'Considering the question.');
    expect(reply.content, 'Hello there');
  });

  test('leaked think tags are stripped from the visible reply', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.tokens = [
      '</think>\n',
      '</think>\n',
      'Flutter is a UI toolkit from Google.',
    ];

    await controllerOf(container).send('What is Flutter?');

    final reply = container.read(chatControllerProvider).messages.last;
    expect(reply.content, 'Flutter is a UI toolkit from Google.');
    expect(reply.content.contains('think'), isFalse);
  });

  test('endoftext stop tokens cut off past-EOS filler', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.tokens = [
      'Docker runs containers.',
      '<|endoftext|>',
      'Sure! Let me know how I can assist you.',
    ];

    await controllerOf(container).send('what is docker?');

    final reply = container.read(chatControllerProvider).messages.last;
    expect(reply.content, 'Docker runs containers.');
    expect(reply.content.contains('endoftext'), isFalse);
    expect(reply.content.contains('assist you'), isFalse);
  });

  test('runaway zero loops are stopped and surfaced as an error', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.tokens = [
      '<|endoftext|>Why are there only 1000',
      '0' * 80,
    ];

    await controllerOf(container).send('what is docker');

    final reply = container.read(chatControllerProvider).messages.last;
    expect(reply.isError, isTrue);
    expect(reply.content, contains('got stuck'));
    expect(reply.content.contains('00000'), isFalse);
    expect(engine.stopCount, greaterThan(0));
  });

  test('thinking-only replies are promoted into visible content', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.thinking = 'The capital of France is Paris.';
    engine.tokens = const [];

    await controllerOf(container).send('Capital of France?');

    final reply = container.read(chatControllerProvider).messages.last;
    expect(reply.content, 'The capital of France is Paris.');
    expect(reply.thinking, isNull);
    expect(reply.isError, isFalse);
    expect(reply.isStreaming, isFalse);
  });

  test('an engine failure surfaces as an error message, not a crash', () async {
    container.dispose();
    await db.close();
    container = await makeContainer();
    engine.errorToThrow = const LlmException('Model ran out of memory.');

    await controllerOf(container).send('Hi');

    final state = container.read(chatControllerProvider);
    expect(state.isGenerating, isFalse);
    expect(state.messages.last.isError, isTrue);
    expect(state.messages.last.content, contains('out of memory'));
    expect(state.error, 'Model ran out of memory.');
  });

  test('the conversation is titled from the first message and persisted', () async {
    final controller = controllerOf(container);

    await controller.send('Explain quantum tunnelling briefly');

    final conversation = container.read(chatControllerProvider).conversation;
    expect(conversation, isNotNull);
    expect(conversation!.title, 'Explain quantum tunnelling briefly');

    final stored = await container
        .read(chatRepositoryProvider)
        .messagesFor(conversation.id);
    expect(stored.map((m) => m.content), ['Explain quantum tunnelling briefly', 'Hello there']);
  });

  test('a long first message is truncated into the title', () async {
    final controller = controllerOf(container);
    final long = 'a' * 80;

    await controller.send(long);

    final title = container.read(chatControllerProvider).conversation!.title;
    expect(title.length, lessThanOrEqualTo(41));
    expect(title, endsWith('…'));
  });

  test('regenerate drops the old reply and re-sends the same prompt', () async {
    final controller = controllerOf(container);
    await controller.send('Hi');

    engine.tokens = ['Different', ' answer'];
    await controller.regenerate();

    final state = container.read(chatControllerProvider);
    expect(state.messages, hasLength(2));
    expect(state.messages.last.content, 'Different answer');
    expect(engine.prompts, ['Hi', 'Hi']);
    // Fresh native sessions are used per turn; no history replay list required.
    expect(engine.resetCount, greaterThan(0));

    final stored = await container
        .read(chatRepositoryProvider)
        .messagesFor(state.conversation!.id);
    expect(stored.map((m) => m.content), ['Hi', 'Different answer']);
  });

  test('starting a new conversation clears the board and the session', () async {
    final controller = controllerOf(container);
    await controller.send('Hi');

    await controller.newConversation();

    final state = container.read(chatControllerProvider);
    expect(state.messages, isEmpty);
    expect(state.conversation, isNull);
    expect(engine.resetCount, greaterThan(0));
  });

  test('opening a saved conversation replays it into the engine', () async {
    final repo = container.read(chatRepositoryProvider);
    final conversation = await repo.createConversation(title: 'Saved');
    await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.user,
        content: 'Earlier question',
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.assistant,
        content: 'Earlier answer',
        createdAt: DateTime(2026, 1, 1, 0, 1),
      ),
    );

    await controllerOf(container).openConversation(conversation);

    final state = container.read(chatControllerProvider);
    expect(state.conversation?.id, conversation.id);
    expect(state.messages.map((m) => m.content), [
      'Earlier question',
      'Earlier answer',
    ]);
    expect(engine.replays.single.map((m) => m.text), [
      'Earlier question',
      'Earlier answer',
    ]);
  });

  test('nothing is written to the database when auto-save is off', () async {
    container.dispose();
    await db.close();
    container = await makeContainer(
      settings: const AppSettings(autoSaveChats: false),
    );

    await controllerOf(container).send('Hi');

    final state = container.read(chatControllerProvider);
    expect(state.messages, hasLength(2));
    expect(state.conversation, isNull);
    expect(await container.read(chatRepositoryProvider).listConversations(), isEmpty);
  });

  test('replies are spoken sentence by sentence when enabled', () async {
    container.dispose();
    await db.close();
    container = await makeContainer(
      settings: const AppSettings(speakReplies: true),
    );
    engine.tokens = ['The sky looks blue', ' because of scattering.', ' Done'];

    await controllerOf(container).send('Why is the sky blue?');

    expect(synth.spoken, isNotEmpty);
    expect(synth.spoken.join(' '), contains('scattering'));
  });

  test('stop asks the engine and the synthesizer to stop', () async {
    final controller = controllerOf(container);
    engine.gate = Completer<void>();

    final pending = controller.send('Hi');
    // isGenerating is claimed synchronously, so stop() takes effect here.
    final stopping = controller.stop();
    engine.gate!.complete();
    await Future.wait([pending, stopping]);

    expect(engine.stopCount, 1);
    expect(synth.stopped, isTrue);
  });
}
