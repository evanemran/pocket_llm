import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/model_catalog.dart';
import '../../providers/model_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/model_card.dart';
import '../widgets/section_header.dart';

class ModelsScreen extends ConsumerWidget {
  const ModelsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(modelControllerProvider);
    final controller = ref.read(modelControllerProvider.notifier);

    final downloaded = ModelCatalog.all
        .where((m) => state.installedIds.contains(m.id))
        .toList();
    final available = ModelCatalog.all
        .where((m) => !state.installedIds.contains(m.id))
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu),
            onPressed: Scaffold.of(context).openDrawer,
          ),
        ),
        title: const Text('Models'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          20,
        ),
        children: [
          if (state.error != null)
            _ErrorCard(
              message: state.error!,
              onDismiss: controller.clearError,
            ),

          if (downloaded.isNotEmpty) ...[
            const SectionHeader('Downloaded'),
            for (final model in downloaded)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ModelCard(
                  model: model,
                  isActive: state.activeId == model.id,
                  isInstalled: true,
                  isLoading:
                      state.activeId == model.id &&
                      state.phase == ModelPhase.loading,
                  onActivate: () => controller.activate(model),
                  onDelete: () => _confirmDelete(context, model, controller),
                ),
              ),
          ],

          const SectionHeader('Available Models'),
          if (available.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                'Every model in the catalogue is already downloaded.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final model in available)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ModelCard(
                model: model,
                isActive: false,
                isInstalled: false,
                downloadProgress: state.downloadingId == model.id
                    ? state.progress
                    : null,
                onDownload: state.downloadingId == null
                    ? () => controller.download(model)
                    : null,
                onCancelDownload: state.downloadingId == model.id
                    ? controller.cancelDownload
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    CatalogModel model,
    ModelController controller,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${model.name}?'),
        content: Text(
          'This frees ${model.sizeLabel} of storage. You can download it '
          'again later.',
        ),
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

    if (confirmed ?? false) await controller.uninstall(model);
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: theme.colorScheme.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            iconSize: 18,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}
