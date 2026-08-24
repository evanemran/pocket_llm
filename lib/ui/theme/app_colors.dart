import 'package:flutter/material.dart';

/// Palette taken from `docs/design/mockup.png`.
class AppColors {
  const AppColors._();

  static const Color background = Color(0xFF0B1017);
  static const Color surface = Color(0xFF161C24);
  static const Color surfaceElevated = Color(0xFF1C232D);
  static const Color divider = Color(0xFF232B36);

  static const Color accent = Color(0xFF22C55E);
  static const Color accentBright = Color(0xFF4ADE80);

  static const Color userBubble = Color(0xFF1B3A2A);
  static const Color userBubbleText = Color(0xFFBBF7D0);
  static const Color assistantBubble = Color(0xFF1C222B);

  static const Color textPrimary = Color(0xFFE6EDF3);
  static const Color textSecondary = Color(0xFF8B949E);
  static const Color textTertiary = Color(0xFF6B7480);

  static const Color danger = Color(0xFFF87171);

  /// Accent choices offered on the Settings > Accent Color row.
  static const Map<String, Color> accentChoices = <String, Color>{
    'Green': accent,
    'Cyan': Color(0xFF22D3EE),
    'Blue': Color(0xFF60A5FA),
    'Violet': Color(0xFFA78BFA),
    'Amber': Color(0xFFFBBF24),
    'Rose': Color(0xFFFB7185),
  };
}
