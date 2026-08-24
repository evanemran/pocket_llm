import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Corner radii and spacing shared across screens so the mockup's proportions
/// stay consistent.
class AppRadius {
  const AppRadius._();

  static const double bubble = 18;
  static const double card = 14;
  static const double composer = 26;
  static const double tile = 12;
}

class AppSpacing {
  const AppSpacing._();

  static const double screen = 16;
  static const double gap = 12;
  static const double tight = 8;
}

class AppTheme {
  const AppTheme._();

  static ThemeData dark({
    Color accent = AppColors.accent,
    double textScale = 1.0,
  }) => _build(Brightness.dark, accent, textScale);

  /// The mockup is dark-only, but Settings exposes a Theme row, so a light
  /// variant reuses the same shapes with an inverted surface ramp.
  static ThemeData light({
    Color accent = AppColors.accent,
    double textScale = 1.0,
  }) => _build(Brightness.light, accent, textScale);

  static ThemeData _build(Brightness brightness, Color accent, double scale) {
    final bool isDark = brightness == Brightness.dark;

    final Color background = isDark
        ? AppColors.background
        : const Color(0xFFF6F8FA);
    final Color surface = isDark ? AppColors.surface : Colors.white;
    final Color textPrimary = isDark
        ? AppColors.textPrimary
        : const Color(0xFF1F2328);
    final Color textSecondary = isDark
        ? AppColors.textSecondary
        : const Color(0xFF656D76);
    final Color divider = isDark ? AppColors.divider : const Color(0xFFD8DEE4);

    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          secondary: accent,
          surface: surface,
          onSurface: textPrimary,
          outline: divider,
          error: AppColors.danger,
        );

    final TextTheme text = _textTheme(textPrimary, textSecondary, scale);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      dividerColor: divider,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: textPrimary),
        titleTextStyle: text.titleLarge,
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: isDark ? const Color(0xFF0E141B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        width: 300,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
      ),
      dividerTheme: DividerThemeData(color: divider, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF0E141B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withValues(alpha: 0.16),
        elevation: 0,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? accent
                : textSecondary,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? accent
                : textSecondary,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : (isDark ? const Color(0xFF6B7480) : Colors.white),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : (isDark ? const Color(0xFF262E39) : const Color(0xFFD8DEE4)),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: isDark
            ? const Color(0xFF262E39)
            : const Color(0xFFD8DEE4),
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.14),
        trackHeight: 4,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.surfaceElevated : const Color(0xFFEFF2F5),
        hintStyle: text.bodyMedium?.copyWith(color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 18,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.composer),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.composer),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.composer),
          borderSide: BorderSide.none,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: accent.withValues(alpha: 0.55)),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.tile),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: const Color(0xFF06210F),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.tile),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: text.labelLarge,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: isDark
            ? const Color(0xFF262E39)
            : const Color(0xFFD8DEE4),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? AppColors.surfaceElevated : surface,
        contentTextStyle: text.bodyMedium,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card + 4),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? AppColors.surfaceElevated : surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.tile),
        ),
        textStyle: text.bodyMedium,
      ),
    );
  }

  static TextTheme _textTheme(Color primary, Color secondary, double scale) {
    double s(double v) => v * scale;
    return TextTheme(
      titleLarge: TextStyle(
        fontSize: s(19),
        fontWeight: FontWeight.w600,
        color: primary,
        letterSpacing: 0.1,
      ),
      titleMedium: TextStyle(
        fontSize: s(16),
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      titleSmall: TextStyle(
        fontSize: s(14),
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      bodyLarge: TextStyle(fontSize: s(15.5), height: 1.45, color: primary),
      bodyMedium: TextStyle(fontSize: s(14), height: 1.45, color: primary),
      bodySmall: TextStyle(fontSize: s(12.5), height: 1.4, color: secondary),
      labelLarge: TextStyle(
        fontSize: s(14),
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      labelMedium: TextStyle(
        fontSize: s(12.5),
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
      labelSmall: TextStyle(
        fontSize: s(11.5),
        fontWeight: FontWeight.w500,
        color: secondary,
      ),
    );
  }
}
