import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_settings.dart';
import '../../providers/chat_providers.dart';
import '../../providers/core_providers.dart';
import '../../providers/model_providers.dart';
import '../../providers/shell_providers.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/settings_tile.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final model = ref.watch(modelControllerProvider);
    final notifier = ref.read(settingsProvider.notifier);

    /// Reloading is only needed for context size and backend; everything else
    /// takes effect on the next turn.
    Future<void> applyAndReload(AppSettings next) async {
      await notifier.update(next);
      await ref.read(modelControllerProvider.notifier).applySettings();
    }

    return Scaffold(
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: Scaffold.of(context).openDrawer,
          ),
        ),
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          24,
        ),
        children: [
          const SectionHeader('Model Settings'),
          SettingsGroup(
            children: [
              SettingsTile(
                label: 'Active Model',
                value: model.activeModel?.name ?? 'None',
                onTap: () => ref.read(shellTabProvider.notifier).state = 1,
              ),
              SettingsTile(
                label: 'Context Size',
                value: '${settings.contextSize}',
                subtitle: 'Reloads the model',
                onTap: () => _pickInt(
                  context: context,
                  title: 'Context Size',
                  options: AppSettings.contextSizeOptions,
                  current: settings.contextSize,
                  onPicked: (v) =>
                      applyAndReload(settings.copyWith(contextSize: v)),
                ),
              ),
              SettingsSliderTile(
                label: 'Temperature',
                value: settings.temperature,
                min: 0.1,
                max: 1.5,
                divisions: 14,
                onChanged: (v) => notifier.update(
                  settings.copyWith(
                    temperature: double.parse(v.toStringAsFixed(1)),
                  ),
                ),
              ),
              SettingsTile(
                label: 'Max Tokens',
                value: '${settings.maxOutputTokens}',
                subtitle: 'Longest reply the model may produce',
                onTap: () => _pickInt(
                  context: context,
                  title: 'Max Tokens',
                  options: AppSettings.maxOutputTokenOptions,
                  current: settings.maxOutputTokens,
                  onPicked: (v) =>
                      applyAndReload(settings.copyWith(maxOutputTokens: v)),
                ),
              ),
              SettingsSwitchTile(
                label: 'Thinking Mode',
                subtitle: model.activeModel?.supportsThinking ?? false
                    ? 'Show the reasoning block above answers (recommended for Qwen3)'
                    : 'Not supported by the active model',
                value: settings.thinking,
                onChanged: (model.activeModel?.supportsThinking ?? false)
                    ? (v) => ref
                        .read(settingsProvider.notifier)
                        .edit((s) => s.copyWith(thinking: v))
                    : (_) {},
              ),
              SettingsTile(
                label: 'Compute Backend',
                value: settings.backend.label,
                subtitle: model.backendLabel == null
                    ? 'Reloads the model'
                    : 'Currently running on ${model.backendLabel}',
                onTap: () => _pickEnum<BackendOption>(
                  context: context,
                  title: 'Compute Backend',
                  options: BackendOption.values,
                  current: settings.backend,
                  labelOf: (o) => o.label,
                  onPicked: (v) =>
                      applyAndReload(settings.copyWith(backend: v)),
                ),
              ),
              SettingsTile(
                label: 'System Prompt',
                subtitle: 'How the assistant should behave',
                onTap: () => _editSystemPrompt(context, ref, settings),
              ),
            ],
          ),

          const SectionHeader('Appearance'),
          SettingsGroup(
            children: [
              SettingsTile(
                label: 'Theme',
                value: settings.themeMode.label,
                onTap: () => _pickEnum<AppThemeMode>(
                  context: context,
                  title: 'Theme',
                  options: AppThemeMode.values,
                  current: settings.themeMode,
                  labelOf: (o) => o.label,
                  onPicked: (v) =>
                      notifier.update(settings.copyWith(themeMode: v)),
                ),
              ),
              SettingsTile(
                label: 'Accent Color',
                trailing: _AccentDot(name: settings.accentName),
                onTap: () => _pickAccent(context, ref, settings),
              ),
              SettingsTile(
                label: 'Font Size',
                value: settings.fontSize.label,
                onTap: () => _pickEnum<FontSizeOption>(
                  context: context,
                  title: 'Font Size',
                  options: FontSizeOption.values,
                  current: settings.fontSize,
                  labelOf: (o) => o.label,
                  onPicked: (v) =>
                      notifier.update(settings.copyWith(fontSize: v)),
                ),
              ),
            ],
          ),

          const SectionHeader('Voice'),
          SettingsGroup(
            children: [
              SettingsSwitchTile(
                label: 'Speak Replies',
                subtitle: 'Read answers aloud as they arrive',
                value: settings.speakReplies,
                onChanged: (v) =>
                    notifier.update(settings.copyWith(speakReplies: v)),
              ),
              SettingsSliderTile(
                label: 'Speech Rate',
                value: settings.speechRate,
                min: 0.2,
                max: 1.0,
                divisions: 8,
                valueLabel: '${(settings.speechRate * 100).round()}%',
                onChanged: (v) =>
                    notifier.update(settings.copyWith(speechRate: v)),
              ),
            ],
          ),

          const SectionHeader('Other'),
          SettingsGroup(
            children: [
              SettingsSwitchTile(
                label: 'Keep Screen On',
                value: settings.keepScreenOn,
                onChanged: (v) =>
                    notifier.update(settings.copyWith(keepScreenOn: v)),
              ),
              SettingsSwitchTile(
                label: 'Auto Save Chats',
                value: settings.autoSaveChats,
                onChanged: (v) =>
                    notifier.update(settings.copyWith(autoSaveChats: v)),
              ),
              SettingsSwitchTile(
                label: 'Vibration',
                value: settings.vibration,
                onChanged: (v) =>
                    notifier.update(settings.copyWith(vibration: v)),
              ),
              SettingsSwitchTile(
                label: 'Show Performance Stats',
                subtitle: 'First-token latency and tokens per second',
                value: settings.showDebugStats,
                onChanged: (v) =>
                    notifier.update(settings.copyWith(showDebugStats: v)),
              ),
            ],
          ),

          const SectionHeader('Advanced'),
          SettingsGroup(
            children: [
              SettingsTile(
                label: 'Hugging Face Token',
                value: settings.huggingFaceToken.isEmpty ? 'Not set' : 'Set',
                subtitle: 'Needed for gated models',
                onTap: () => _editToken(context, ref, settings),
              ),
              SettingsTile(
                label: 'Delete All Chats',
                subtitle: 'Removes every saved conversation',
                onTap: () => _confirmDeleteChats(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickInt({
    required BuildContext context,
    required String title,
    required List<int> options,
    required int current,
    required ValueChanged<int> onPicked,
  }) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => _OptionSheet<int>(
        title: title,
        options: options,
        current: current,
        labelOf: (v) => '$v',
      ),
    );
    if (picked != null && picked != current) onPicked(picked);
  }

  Future<void> _pickEnum<T>({
    required BuildContext context,
    required String title,
    required List<T> options,
    required T current,
    required String Function(T) labelOf,
    required ValueChanged<T> onPicked,
  }) async {
    final picked = await showModalBottomSheet<T>(
      context: context,
      builder: (context) => _OptionSheet<T>(
        title: title,
        options: options,
        current: current,
        labelOf: labelOf,
      ),
    );
    if (picked != null && picked != current) onPicked(picked);
  }

  Future<void> _pickAccent(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => _OptionSheet<String>(
        title: 'Accent Color',
        options: AppColors.accentChoices.keys.toList(),
        current: settings.accentName,
        labelOf: (v) => v,
        leadingOf: (v) => _AccentDot(name: v),
      ),
    );
    if (picked != null) {
      await ref
          .read(settingsProvider.notifier)
          .update(settings.copyWith(accentName: picked));
    }
  }

  Future<void> _editSystemPrompt(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final controller = TextEditingController(text: settings.systemPrompt);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('System Prompt'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'How should the assistant behave?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(AppSettings.defaultSystemPrompt),
            child: const Text('Reset'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (result == null) return;
    await ref
        .read(settingsProvider.notifier)
        .update(settings.copyWith(systemPrompt: result));
    await ref.read(modelControllerProvider.notifier).applySettings();
  }

  Future<void> _editToken(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final controller = TextEditingController(text: settings.huggingFaceToken);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hugging Face Token'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Some models are gated and need a token with access granted on '
              'the model page.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'hf_...'),
            ),
          ],
        ),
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

    if (result == null) return;
    await ref
        .read(settingsProvider.notifier)
        .update(settings.copyWith(huggingFaceToken: result));
  }

  Future<void> _confirmDeleteChats(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all chats?'),
        content: const Text('Every saved conversation will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false)) return;

    await ref.read(chatRepositoryProvider).deleteAllConversations();
    await ref.read(chatControllerProvider.notifier).newConversation();
    ref.invalidate(conversationsProvider);
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.accentChoices[name] ?? AppColors.accent;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _OptionSheet<T> extends StatelessWidget {
  const _OptionSheet({
    required this.title,
    required this.options,
    required this.current,
    required this.labelOf,
    this.leadingOf,
  });

  final String title;
  final List<T> options;
  final T current;
  final String Function(T) labelOf;
  final Widget Function(T)? leadingOf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          for (final option in options)
            ListTile(
              leading: leadingOf?.call(option),
              title: Text(labelOf(option)),
              trailing: option == current
                  ? Icon(Icons.check, color: theme.colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(option),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
