import 'package:flutter/material.dart';

abstract final class AppColors {
  static const gain = Color(0xFF22B573);
  static const loss = Color(0xFFE5484D);
  static const neutral = Color(0xFF9BA1A6);

  /// Colour for a signed value: green above zero, red below, grey at zero.
  static Color forSign(int sign) => sign > 0
      ? gain
      : sign < 0
      ? loss
      : neutral;
}

abstract final class AppTheme {
  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF3D63DD),
      brightness: Brightness.dark,
      surface: const Color(0xFF111316),
    );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      visualDensity: VisualDensity.compact,
      scaffoldBackgroundColor: scheme.surface,
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.4),
        space: 1,
        thickness: 1,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

/// Text style for numbers: tabular figures keep columns of prices aligned
/// and stop digits from jittering horizontally as they change.
TextStyle numeric(TextStyle? base, {Color? color, FontWeight? weight}) =>
    (base ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color,
      fontWeight: weight,
    );
