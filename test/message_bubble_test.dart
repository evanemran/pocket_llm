import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_llm/data/app_settings.dart';
import 'package:pocket_llm/data/models/chat_models.dart';
import 'package:pocket_llm/data/settings_store.dart';
import 'package:pocket_llm/providers/core_providers.dart';
import 'package:pocket_llm/ui/chat/message_bubble.dart';
import 'package:pocket_llm/ui/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderScope> wrap(Widget child, {bool thinking = true}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final store = await SettingsStore.open();
  await store.save(AppSettings(thinking: thinking));
  return ProviderScope(
    overrides: [settingsStoreProvider.overrideWithValue(store)],
    child: MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('assistant bubble shows markdown content', (tester) async {
    await tester.pumpWidget(
      await wrap(
        ListView(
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
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Flutter is an'), findsWidgets);
    expect(find.textContaining('open-source'), findsWidgets);
  });

  testWidgets('think-only stream expands the thinking block', (tester) async {
    await tester.pumpWidget(
      await wrap(
        MessageBubble(
          message: ChatMessage(
            role: ChatRole.assistant,
            content: '',
            thinking: 'Working through the steps carefully.',
            createdAt: DateTime.now(),
            isStreaming: true,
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
