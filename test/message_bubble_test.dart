import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/models/chat_models.dart';
import 'package:pocket_llm/ui/chat/message_bubble.dart';
import 'package:pocket_llm/ui/theme/app_theme.dart';

void main() {
  testWidgets('assistant bubble shows markdown content', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: ListView(
            children: [
              MessageBubble(
                message: ChatMessage(
                  role: ChatRole.assistant,
                  content:
                      'Flutter is an **open-source** UI toolkit.\n\nIt uses Dart.',
                  createdAt: DateTime(2026, 1, 1, 10, 30),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Flutter is an'), findsWidgets);
    expect(find.textContaining('open-source'), findsWidgets);
  });

  testWidgets('think-only stream expands the thinking block', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: MessageBubble(
            message: ChatMessage(
              role: ChatRole.assistant,
              content: '',
              thinking: 'Working through the steps carefully.',
              createdAt: DateTime.now(),
              isStreaming: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thinking'), findsOneWidget);
    expect(
      find.textContaining('Working through the steps carefully.'),
      findsOneWidget,
    );
  });
}
