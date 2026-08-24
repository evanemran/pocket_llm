import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/chat_repository.dart';
import 'package:pocket_llm/data/db/app_database.dart';
import 'package:pocket_llm/data/models/chat_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late AppDatabase db;
  late ChatRepository repo;

  setUp(() async {
    // A distinct in-memory database per test keeps them independent.
    db = AppDatabase(fileName: inMemoryDatabasePath);
    repo = ChatRepository(db);
  });

  tearDown(() => db.close());

  test('a new conversation starts empty and is listed', () async {
    final conversation = await repo.createConversation(title: 'First chat');

    expect(conversation.title, 'First chat');
    expect(await repo.messagesFor(conversation.id), isEmpty);
    expect((await repo.listConversations()).map((c) => c.id), [
      conversation.id,
    ]);
  });

  test('messages round-trip with their role, thinking, and order', () async {
    final conversation = await repo.createConversation();
    final start = DateTime(2026, 1, 1, 12);

    await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.user,
        content: 'Why is the sky blue?',
        createdAt: start,
      ),
    );
    await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.assistant,
        content: 'Rayleigh scattering.',
        thinking: 'Recalling atmospheric optics.',
        createdAt: start.add(const Duration(seconds: 2)),
      ),
    );

    final messages = await repo.messagesFor(conversation.id);

    expect(messages, hasLength(2));
    expect(messages.first.role, ChatRole.user);
    expect(messages.first.isUser, isTrue);
    expect(messages.last.role, ChatRole.assistant);
    expect(messages.last.content, 'Rayleigh scattering.');
    expect(messages.last.thinking, 'Recalling atmospheric optics.');
  });

  test('updating a streamed message overwrites its content', () async {
    final conversation = await repo.createConversation();
    final id = await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.assistant,
        content: 'Partial',
        createdAt: DateTime(2026, 1, 1),
      ),
    );

    final stored = (await repo.messagesFor(conversation.id)).single;
    await repo.updateMessage(
      stored.copyWith(id: id, content: 'Partial then complete'),
    );

    final reloaded = (await repo.messagesFor(conversation.id)).single;
    expect(reloaded.content, 'Partial then complete');
  });

  test('deleting a conversation cascades to its messages', () async {
    final conversation = await repo.createConversation();
    await repo.addMessage(
      conversation.id,
      ChatMessage(
        role: ChatRole.user,
        content: 'Hello',
        createdAt: DateTime(2026, 1, 1),
      ),
    );

    await repo.deleteConversation(conversation.id);

    expect(await repo.listConversations(), isEmpty);
    expect(await repo.messagesFor(conversation.id), isEmpty);
  });

  test('conversations are ordered by most recently updated', () async {
    final older = await repo.createConversation(title: 'Older');
    final newer = await repo.createConversation(title: 'Newer');

    // Touching the older conversation should float it to the top.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await repo.touchConversation(older.id);

    final ordered = await repo.listConversations();
    expect(ordered.first.id, older.id);
    expect(ordered.last.id, newer.id);
  });

  test('renaming persists the new title', () async {
    final conversation = await repo.createConversation(title: 'New Chat');
    await repo.renameConversation(conversation.id, 'Sky colours');

    expect((await repo.listConversations()).single.title, 'Sky colours');
  });
}
