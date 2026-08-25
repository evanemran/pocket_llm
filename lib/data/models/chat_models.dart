import 'package:flutter/foundation.dart';

enum ChatRole { user, assistant }

@immutable
class ChatMessage {
  const ChatMessage({
    this.id,
    required this.role,
    required this.content,
    this.thinking,
    required this.createdAt,
    this.isError = false,
    this.isStreaming = false,
  });

  final int? id;
  final ChatRole role;
  final String content;

  /// Reasoning emitted before the answer, shown in a collapsible block.
  final String? thinking;

  final DateTime createdAt;
  final bool isError;

  /// True while tokens are still arriving, so the UI can show a caret and
  /// suppress the timestamp.
  final bool isStreaming;

  bool get isUser => role == ChatRole.user;

  ChatMessage copyWith({
    int? id,
    ChatRole? role,
    String? content,
    String? thinking,
    bool clearThinking = false,
    DateTime? createdAt,
    bool? isError,
    bool? isStreaming,
  }) => ChatMessage(
    id: id ?? this.id,
    role: role ?? this.role,
    content: content ?? this.content,
    thinking: clearThinking ? null : (thinking ?? this.thinking),
    createdAt: createdAt ?? this.createdAt,
    isError: isError ?? this.isError,
    isStreaming: isStreaming ?? this.isStreaming,
  );

  Map<String, Object?> toRow(int conversationId) => {
    'conversation_id': conversationId,
    'role': role.name,
    'content': content,
    'thinking': thinking,
    'created_at': createdAt.millisecondsSinceEpoch,
    'is_error': isError ? 1 : 0,
  };

  factory ChatMessage.fromRow(Map<String, Object?> row) => ChatMessage(
    id: row['id'] as int?,
    role: (row['role'] as String) == 'user' ? ChatRole.user : ChatRole.assistant,
    content: row['content'] as String,
    thinking: row['thinking'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    isError: (row['is_error'] as int? ?? 0) == 1,
  );
}

@immutable
class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.modelId,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? modelId;

  Conversation copyWith({String? title, DateTime? updatedAt}) => Conversation(
    id: id,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    modelId: modelId,
  );

  factory Conversation.fromRow(Map<String, Object?> row) => Conversation(
    id: row['id'] as int,
    title: row['title'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
    modelId: row['model_id'] as String?,
  );
}
