import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/models/chat_models.dart';
import '../../providers/chat_providers.dart';
import '../../providers/core_providers.dart';
import '../../providers/shell_providers.dart';
import '../theme/app_theme.dart';
import 'icon_tile.dart';

/// Branded header, New Chat, and the conversation history grouped by day.
class AppDrawer extends ConsumerStatefulWidget {
  const AppDrawer({super.key});

  @override
  ConsumerState<AppDrawer> createState() => _AppDrawerState();
}

class _AppDrawerState extends ConsumerState<AppDrawer> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversations = ref.watch(conversationsProvider);
    final activeId = ref.watch(
      chatControllerProvider.select((s) => s.conversation?.id),
    );

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _DrawerHeader(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    ref.read(shellTabProvider.notifier).state = 0;
                    await ref.read(chatControllerProvider.notifier)
                        .newConversation();
                  },
                  icon: const Icon(Icons.add_comment_outlined, size: 18),
                  label: const Text('New Chat'),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _DrawerRow(
              icon: Icons.history,
              label: 'History',
              onTap: () => _showSearch(context),
            ),
            const SizedBox(height: 6),
            Divider(color: theme.dividerColor),

            Expanded(
              child: conversations.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Could not load chats: $e',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                data: (list) {
                  final filtered = _query.isEmpty
                      ? list
                      : list
                            .where(
                              (c) => c.title.toLowerCase().contains(
                                _query.toLowerCase(),
                              ),
                            )
                            .toList();

                  if (filtered.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _query.isEmpty
                            ? 'No saved chats yet.'
                            : 'No chats match "$_query".',
                        style: theme.textTheme.bodySmall,
                      ),
                    );
                  }

                  return ListView(
                    padding: const EdgeInsets.only(bottom: 8),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                        child: Text('Chats', style: theme.textTheme.labelMedium),
                      ),
                      for (final group in _groupByDay(filtered)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                          child: Text(
                            group.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        for (final c in group.conversations)
                          _ConversationRow(
                            conversation: c,
                            isActive: c.id == activeId,
                            onTap: () async {
                              Navigator.of(context).pop();
                              ref.read(shellTabProvider.notifier).state = 0;
                              await ref
                                  .read(chatControllerProvider.notifier)
                                  .openConversation(c);
                            },
                            onRename: () => _rename(context, c),
                            onDelete: () => _delete(c),
                          ),
                      ],
                    ],
                  );
                },
              ),
            ),

            Divider(color: theme.dividerColor),
            _DrawerRow(
              icon: Icons.info_outline,
              label: 'About Pocket LLM',
              onTap: () {
                Navigator.of(context).pop();
                _showAbout(context);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }

  void _showSearch(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Search chats'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Chat title'),
          onChanged: (v) => setState(() => _query = v),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _query = '');
              Navigator.of(context).pop();
            },
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, Conversation c) async {
    final controller = TextEditingController(text: c.title);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename chat'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (result == null || result.isEmpty) return;
    await ref.read(chatRepositoryProvider).renameConversation(c.id, result);
    ref.invalidate(conversationsProvider);
  }

  Future<void> _delete(Conversation c) async {
    final chat = ref.read(chatControllerProvider);
    await ref.read(chatRepositoryProvider).deleteConversation(c.id);
    if (chat.conversation?.id == c.id) {
      await ref.read(chatControllerProvider.notifier).newConversation();
    }
    ref.invalidate(conversationsProvider);
  }

  void _showAbout(BuildContext context) {
    final theme = Theme.of(context);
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
                const IconTile(icon: Icons.smart_toy_outlined, size: 40),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pocket LLM', style: theme.textTheme.titleMedium),
                    Text(
                      'Private. Local. Offline.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Pocket LLM runs open language models entirely on your device '
              'using Google\'s LiteRT-LM runtime. No account, no server, no '
              'telemetry — your conversations stay on this phone.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Row(
        children: [
          const IconTile(icon: Icons.smart_toy_outlined, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pocket LLM', style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  'Private. Local. Offline.',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerRow extends StatelessWidget {
  const _DrawerRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListTile(
        dense: true,
        leading: Icon(icon, size: 20),
        title: Text(label, style: theme.textTheme.bodyMedium),
        onTap: onTap,
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.conversation,
    required this.isActive,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final Conversation conversation;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: isActive
            ? theme.colorScheme.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.tile),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.tile),
          onTap: onTap,
          onLongPress: () => _showActions(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.chat_bubble_outline,
                  size: 16,
                  color: isActive
                      ? theme.colorScheme.primary
                      : theme.textTheme.bodySmall?.color,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    conversation.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isActive ? theme.colorScheme.primary : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onRename();
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                onDelete();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A day bucket in the drawer's history list.
class _DayGroup {
  const _DayGroup(this.label, this.conversations);
  final String label;
  final List<Conversation> conversations;
}

List<_DayGroup> _groupByDay(List<Conversation> conversations) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final buckets = <String, List<Conversation>>{};
  final order = <String>[];

  for (final c in conversations) {
    final day = DateTime(
      c.updatedAt.year,
      c.updatedAt.month,
      c.updatedAt.day,
    );
    final daysAgo = today.difference(day).inDays;
    final label = switch (daysAgo) {
      <= 0 => 'Today',
      1 => 'Yesterday',
      < 7 => '$daysAgo Days Ago',
      _ => DateFormat('d MMM yyyy').format(day),
    };

    if (!buckets.containsKey(label)) order.add(label);
    buckets.putIfAbsent(label, () => <Conversation>[]).add(c);
  }

  return order.map((l) => _DayGroup(l, buckets[l]!)).toList();
}
