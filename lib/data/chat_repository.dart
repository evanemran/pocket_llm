import 'db/app_database.dart';
import 'models/chat_models.dart';

class ChatRepository {
  ChatRepository(this._db);

  final AppDatabase _db;

  Future<List<Conversation>> listConversations() async {
    final db = await _db.database;
    final rows = await db.query('conversations', orderBy: 'updated_at DESC');
    return rows.map(Conversation.fromRow).toList();
  }

  Future<Conversation> createConversation({
    String title = 'New Chat',
    String? modelId,
  }) async {
    final db = await _db.database;
    final now = DateTime.now();
    final id = await db.insert('conversations', {
      'title': title,
      'created_at': now.millisecondsSinceEpoch,
      'updated_at': now.millisecondsSinceEpoch,
      'model_id': modelId,
    });
    return Conversation(
      id: id,
      title: title,
      createdAt: now,
      updatedAt: now,
      modelId: modelId,
    );
  }

  Future<void> renameConversation(int id, String title) async {
    final db = await _db.database;
    await db.update(
      'conversations',
      {'title': title},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> touchConversation(int id) async {
    final db = await _db.database;
    await db.update(
      'conversations',
      {'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteConversation(int id) async {
    final db = await _db.database;
    await db.delete('conversations', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAllConversations() async {
    final db = await _db.database;
    await db.delete('conversations');
  }

  Future<List<ChatMessage>> messagesFor(int conversationId) async {
    final db = await _db.database;
    final rows = await db.query(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(ChatMessage.fromRow).toList();
  }

  Future<int> addMessage(int conversationId, ChatMessage message) async {
    final db = await _db.database;
    final id = await db.insert('messages', message.toRow(conversationId));
    await touchConversation(conversationId);
    return id;
  }

  Future<void> updateMessage(ChatMessage message) async {
    if (message.id == null) return;
    final db = await _db.database;
    await db.update(
      'messages',
      {
        'content': message.content,
        'thinking': message.thinking,
        'is_error': message.isError ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [message.id],
    );
  }

  Future<void> deleteMessage(int messageId) async {
    final db = await _db.database;
    await db.delete('messages', where: 'id = ?', whereArgs: [messageId]);
  }

  /// Removes the trailing assistant reply so it can be regenerated.
  Future<void> deleteMessagesAfter(int conversationId, int messageId) async {
    final db = await _db.database;
    await db.delete(
      'messages',
      where: 'conversation_id = ? AND id >= ?',
      whereArgs: [conversationId, messageId],
    );
  }
}
