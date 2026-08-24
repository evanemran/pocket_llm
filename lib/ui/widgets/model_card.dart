import 'package:flutter/material.dart';

import '../../data/model_catalog.dart';
import '../theme/app_theme.dart';
import 'icon_tile.dart';
import 'pill_badge.dart';

/// A row on the Models screen: brand mark, name, `size • quantization`, and
/// either a download control or an overflow menu.
class ModelCard extends StatelessWidget {
  const ModelCard({
    super.key,
    required this.model,
    required this.isActive,
    required this.isInstalled,
    this.isLoading = false,
    this.downloadProgress,
    this.onDownload,
    this.onCancelDownload,
    this.onActivate,
    this.onDelete,
  });

  final CatalogModel model;
  final bool isActive;
  final bool isInstalled;
  final bool isLoading;

  /// 0-100 while downloading, null otherwise.
  final int? downloadProgress;

  final VoidCallback? onDownload;
  final VoidCallback? onCancelDownload;
  final VoidCallback? onActivate;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downloading = downloadProgress != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: isActive
            ? Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.4))
            : null,
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconTile(icon: model.icon, color: model.accent, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            model.name,
                            style: theme.textTheme.bodyLarge,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          const PillBadge('Active'),
                        ],
                        if (model.isGated && !isInstalled) ...[
                          const SizedBox(width: 8),
                          PillBadge('Token', color: theme.colorScheme.error),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(model.subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _Trailing(
                model: model,
                isInstalled: isInstalled,
                isActive: isActive,
                isLoading: isLoading,
                downloadProgress: downloadProgress,
                onDownload: onDownload,
                onCancelDownload: onCancelDownload,
                onActivate: onActivate,
                onDelete: onDelete,
                onInfo: () => _showInfo(context),
              ),
            ],
          ),
          if (downloading) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: downloadProgress! <= 0
                          ? null
                          : downloadProgress! / 100,
                      minHeight: 5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$downloadProgress%',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _showInfo(BuildContext context) {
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
                IconTile(icon: model.icon, color: model.accent, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(model.name, style: theme.textTheme.titleMedium),
                      Text(model.subtitle, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(model.description, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PillBadge('${model.minRamGb} GB RAM'),
                PillBadge('${model.recommendedContext} context'),
                if (model.supportsThinking) const PillBadge('Reasoning'),
                if (model.supportsFunctionCalls) const PillBadge('Tools'),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Trailing extends StatelessWidget {
  const _Trailing({
    required this.model,
    required this.isInstalled,
    required this.isActive,
    required this.isLoading,
    required this.downloadProgress,
    required this.onDownload,
    required this.onCancelDownload,
    required this.onActivate,
    required this.onDelete,
    required this.onInfo,
  });

  final CatalogModel model;
  final bool isInstalled;
  final bool isActive;
  final bool isLoading;
  final int? downloadProgress;
  final VoidCallback? onDownload;
  final VoidCallback? onCancelDownload;
  final VoidCallback? onActivate;
  final VoidCallback? onDelete;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isLoading) {
      return const SizedBox(
        width: 38,
        height: 38,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (downloadProgress != null) {
      return IconButton(
        onPressed: onCancelDownload,
        tooltip: 'Cancel download',
        icon: const Icon(Icons.close),
      );
    }

    if (!isInstalled) {
      return IconButton(
        onPressed: onDownload,
        tooltip: 'Download',
        icon: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.arrow_downward,
            size: 17,
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Model options',
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (value) => switch (value) {
        'activate' => onActivate?.call(),
        'info' => onInfo(),
        'delete' => onDelete?.call(),
        _ => null,
      },
      itemBuilder: (context) => [
        if (!isActive)
          const PopupMenuItem(value: 'activate', child: Text('Make active')),
        const PopupMenuItem(value: 'info', child: Text('Model info')),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            'Delete',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
      ],
    );
  }
}
