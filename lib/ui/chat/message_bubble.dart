import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:intl/intl.dart';

import '../../data/models/chat_models.dart';
import '../../providers/core_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_tile.dart';

/// One turn in the transcript. User turns sit right in a green bubble with a
/// timestamp and status tick; assistant turns sit left behind the bot avatar.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: message.isUser
          ? _UserBubble(message: message)
          : _AssistantBubble(
              message: message,
              showThinking: ref.watch(
                settingsProvider.select((s) => s.thinking),
              ),
            ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        const SizedBox(width: 48),
        Flexible(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.userBubble
                  : accent.withValues(alpha: 0.14),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppRadius.bubble),
                topRight: Radius.circular(AppRadius.bubble),
                bottomLeft: Radius.circular(AppRadius.bubble),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  message.content,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: isDark ? AppColors.userBubbleText : null,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatTime(message.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark
                            ? AppColors.userBubbleText.withValues(alpha: 0.7)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.done_all,
                      size: 13,
                      color: isDark
                          ? AppColors.userBubbleText.withValues(alpha: 0.8)
                          : accent,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AssistantBubble extends StatelessWidget {
  const _AssistantBubble({
    required this.message,
    required this.showThinking,
  });

  final ChatMessage message;
  final bool showThinking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasThinking =
        showThinking && (message.thinking ?? '').trim().isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const IconTile(icon: Icons.smart_toy_outlined, size: 32),
        const SizedBox(width: 10),
        Flexible(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            decoration: BoxDecoration(
              color: message.isError
                  ? theme.colorScheme.error.withValues(alpha: 0.12)
                  : (isDark
                        ? AppColors.assistantBubble
                        : theme.colorScheme.surface),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(AppRadius.bubble),
                bottomLeft: Radius.circular(AppRadius.bubble),
                bottomRight: Radius.circular(AppRadius.bubble),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasThinking) ...[
                  ThinkingBlock(
                    content: message.thinking!,
                    // Expand while the answer has not started so the user can
                    // actually read the reasoning instead of staring at dots.
                    initiallyExpanded: message.content.trim().isEmpty,
                  ),
                  const SizedBox(height: 8),
                ],
                if (message.content.trim().isEmpty) ...[
                  if (message.isStreaming && !hasThinking)
                    const _TypingIndicator(),
                ] else
                  _Body(message: message),
                if (!message.isStreaming) ...[
                  const SizedBox(height: 6),
                  Text(
                    _formatTime(message.createdAt),
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(width: 32),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (message.isError) {
      return Text(
        message.content,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.error,
        ),
      );
    }

    return GptMarkdown(
      message.content,
      style: theme.textTheme.bodyLarge,
      isStreaming: message.isStreaming,
    );
  }
}

/// Collapsible reasoning block shown above the answer for thinking models.
class ThinkingBlock extends StatefulWidget {
  const ThinkingBlock({
    super.key,
    required this.content,
    this.initiallyExpanded = false,
  });

  final String content;
  final bool initiallyExpanded;

  @override
  State<ThinkingBlock> createState() => _ThinkingBlockState();
}

class _ThinkingBlockState extends State<ThinkingBlock> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  void didUpdateWidget(covariant ThinkingBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follow the parent when it opens the block for a think-only stream, but
    // do not yank it shut if the user already expanded it by hand.
    if (widget.initiallyExpanded && !_expanded) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.psychology_outlined,
                    size: 15,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Thinking',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 17,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Text(
                widget.content.trim(),
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator();

  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 18,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            // Stagger each dot by a third of the cycle.
            final t = (_controller.value - i * 0.2) % 1.0;
            final opacity = 0.3 + 0.7 * (1 - (t * 2 - 1).abs()).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: opacity),
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

String _formatTime(DateTime time) => DateFormat('h:mm a').format(time);
