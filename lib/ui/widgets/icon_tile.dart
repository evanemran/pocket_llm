import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The rounded-square icon chip used for the app logo, the assistant avatar,
/// and each model row's brand mark.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.color,
    this.size = 36,
    this.iconSize,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size <= 28 ? 8 : AppRadius.tile),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize ?? size * 0.55, color: tint),
    );
  }
}
