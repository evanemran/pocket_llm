import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/chat_providers.dart';
import '../../providers/core_providers.dart';
import '../../providers/model_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_tile.dart';
import 'chat_composer.dart';
import 'message_bubble.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chat = ref.watch(chatControllerProvider);
    final model = ref.watch(modelControllerProvider);
    final settings = ref.watch(settingsProvider);

    ref.listen(
      chatControllerProvider.select((s) => s.messages.length),
      (_, _) => _scrollToBottom(),
    );
    ref.listen(
      chatControllerProvider.select(
        (s) {
          if (s.messages.isEmpty) return 0;
          final last = s.messages.last;
          return last.content.length + (last.thinking?.length ?? 0);
        },
      ),
      (_, _) => _scrollToBottom(),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pocket LLM'),
        actions: [
          if (settings.showDebugStats && model.stats != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  model.stats!.toString(),
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ),
          IconButton(
            tooltip: 'Privacy',
            onPressed: () => _showPrivacySheet(context),
            icon: Icon(
              Icons.verified_user_outlined,
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (model.phase == ModelPhase.downloading)
            _StatusStrip(
              icon: Icons.download,
              message:
                  'Downloading model… ${model.progress}%',
              showProgress: true,
            ),
          if (model.phase == ModelPhase.loading)
            const _StatusStrip(
              icon: Icons.hourglass_empty,
              message: 'Loading model…',
              showProgress: true,
            ),
          if (model.phase == ModelPhase.error && model.error != null)
            _StatusStrip(
              icon: Icons.error_outline,
              message: model.error!,
              isError: true,
              onRetry: () =>
                  ref.read(modelControllerProvider.notifier).loadActive(),
            ),
          Expanded(
            child: chat.isEmpty
                ? const _EmptyState()
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      12,
                      AppSpacing.screen,
                      12,
                    ),
                    itemCount: chat.messages.length,
                    itemBuilder: (context, i) =>
                        MessageBubble(message: chat.messages[i]),
                  ),
          ),
          if (!chat.isGenerating && chat.messages.length >= 2)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: AppSpacing.screen),
                child: TextButton.icon(
                  onPressed: () =>
                      ref.read(chatControllerProvider.notifier).regenerate(),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Regenerate'),
                ),
              ),
            ),
          ChatComposer(
            enabled: model.isReady,
            isGenerating: chat.isGenerating,
            onSend: (text) =>
                ref.read(chatControllerProvider.notifier).send(text),
            onStop: () => ref.read(chatControllerProvider.notifier).stop(),
          ),
        ],
      ),
    );
  }

  void _showPrivacySheet(BuildContext context) {
    final theme = Theme.of(context);
    final model = ref.read(modelControllerProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.verified_user,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Text('Fully on-device', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Your conversations never leave this phone. The model runs '
              'locally, and Pocket LLM only uses the network to download '
              'models you choose.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            if (model.activeModel != null)
              Text(
                'Running ${model.activeModel!.name} '
                '${model.backendLabel != null ? 'on ${model.backendLabel}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends ConsumerWidget {
  const _EmptyState();

  static const List<String> _prompts = [
    'Explain what Flutter is in simple terms.',
    'Give me three ideas for dinner tonight.',
    'Summarise the difference between TCP and UDP.',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ready = ref.watch(modelControllerProvider).isReady;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const IconTile(icon: Icons.smart_toy_outlined, size: 54),
            const SizedBox(height: 16),
            Text('Ask me anything', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Everything runs offline on your phone.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            for (final prompt in _prompts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: ready
                      ? () => ref
                            .read(chatControllerProvider.notifier)
                            .send(prompt)
                      : null,
                  child: Text(prompt, textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusStrip extends StatelessWidget {
  const _StatusStrip({
    required this.icon,
    required this.message,
    this.isError = false,
    this.showProgress = false,
    this.onRetry,
  });

  final IconData icon;
  final String message;
  final bool isError;
  final bool showProgress;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = isError ? theme.colorScheme.error : theme.colorScheme.primary;

    return Container(
      width: double.infinity,
      color: tint.withValues(alpha: 0.1),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screen,
        vertical: 10,
      ),
      child: Row(
        children: [
          if (showProgress)
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 2, color: tint),
            )
          else
            Icon(icon, size: 17, color: tint),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(color: tint),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
