import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model_catalog.dart';
import '../../providers/core_providers.dart';
import '../../providers/model_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_tile.dart';

/// First launch: explain the download, then fetch the default model.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  CatalogModel _selected = ModelCatalog.defaultModel;
  int? _freeSpace;

  @override
  void initState() {
    super.initState();
    _loadFreeSpace();
  }

  Future<void> _loadFreeSpace() async {
    final free = await ref.read(deviceInfoProvider).freeSpaceBytes();
    if (mounted) setState(() => _freeSpace = free);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(modelControllerProvider);
    final downloading = state.phase == ModelPhase.downloading;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              const IconTile(icon: Icons.smart_toy_outlined, size: 60),
              const SizedBox(height: 20),
              Text('Pocket LLM', style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                'Private. Local. Offline.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Pocket LLM runs a language model directly on your phone. '
                'Nothing you type is ever sent to a server. To get started, '
                'download the model once — after that it works with no '
                'connection at all.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
              const SizedBox(height: 28),

              if (downloading)
                _DownloadProgress(
                  model: ModelCatalog.byId(
                    state.downloadingId ?? _selected.id,
                  ),
                  progress: state.progress,
                  onCancel: () =>
                      ref.read(modelControllerProvider.notifier).cancelDownload(),
                )
              else
                _ModelPicker(
                  selected: _selected,
                  onSelected: (m) => setState(() => _selected = m),
                ),

              if (state.error != null) ...[
                const SizedBox(height: 16),
                _ErrorBanner(message: state.error!),
              ],

              const Spacer(),

              if (!downloading) ...[
                if (_freeSpace != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      '${_formatBytes(_freeSpace!)} free on this device',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => ref
                        .read(modelControllerProvider.notifier)
                        .download(_selected),
                    icon: const Icon(Icons.download),
                    label: Text('Download ${_selected.sizeLabel}'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatBytes(int bytes) {
    const gb = 1000 * 1000 * 1000;
    if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
    return '${(bytes / (1000 * 1000)).round()} MB';
  }
}

class _ModelPicker extends StatelessWidget {
  const _ModelPicker({required this.selected, required this.onSelected});

  final CatalogModel selected;
  final ValueChanged<CatalogModel> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Only the Qwen3 tiers are offered up front; ungated, and the app's default.
    final options = ModelCatalog.all
        .where((m) => !m.isGated && m.modelType == selected.modelType)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Choose a quality level', style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        for (final model in options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: () => onSelected(model),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(
                    color: model.id == selected.id
                        ? theme.colorScheme.primary
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      model.id == selected.id
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                      color: model.id == selected.id
                          ? theme.colorScheme.primary
                          : theme.textTheme.bodySmall?.color,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(model.name, style: theme.textTheme.bodyLarge),
                          const SizedBox(height: 2),
                          Text(
                            '${model.subtitle} • needs ${model.minRamGb} GB RAM',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress({
    required this.model,
    required this.progress,
    required this.onCancel,
  });

  final CatalogModel model;
  final int progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Downloading ${model.name}',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              Text('$progress%', style: theme.textTheme.bodyMedium),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress <= 0 ? null : progress / 100,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Keep the app open. The download resumes if it is interrupted.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onCancel, child: const Text('Cancel')),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            size: 18,
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
