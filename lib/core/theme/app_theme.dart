import 'package:flutter/material.dart';

/// Semantic status colors shared across dark and light themes for instant
/// scannability across 370+ accounts.
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  const AppStatusColors({
    required this.ready,
    required this.warning,
    required this.danger,
    required this.returnActive,
    required this.purchaseGift,
    required this.profitPositive,
    required this.profitNegative,
    required this.muted,
  });

  final Color ready;
  final Color warning;
  final Color danger;
  final Color returnActive;
  final Color purchaseGift;
  final Color profitPositive;
  final Color profitNegative;
  final Color muted;

  static const AppStatusColors dark = AppStatusColors(
    ready: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    returnActive: Color(0xFF38BDF8),
    purchaseGift: Color(0xFFA855F7),
    profitPositive: Color(0xFF34D399),
    profitNegative: Color(0xFFF87171),
    muted: Color(0xFF94A3B8),
  );

  static const AppStatusColors light = AppStatusColors(
    ready: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFB91C1C),
    returnActive: Color(0xFF0369A1),
    purchaseGift: Color(0xFF7E22CE),
    profitPositive: Color(0xFF047857),
    profitNegative: Color(0xFFDC2626),
    muted: Color(0xFF64748B),
  );

  @override
  AppStatusColors copyWith({
    Color? ready,
    Color? warning,
    Color? danger,
    Color? returnActive,
    Color? purchaseGift,
    Color? profitPositive,
    Color? profitNegative,
    Color? muted,
  }) {
    return AppStatusColors(
      ready: ready ?? this.ready,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      returnActive: returnActive ?? this.returnActive,
      purchaseGift: purchaseGift ?? this.purchaseGift,
      profitPositive: profitPositive ?? this.profitPositive,
      profitNegative: profitNegative ?? this.profitNegative,
      muted: muted ?? this.muted,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      ready: Color.lerp(ready, other.ready, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      returnActive: Color.lerp(returnActive, other.returnActive, t)!,
      purchaseGift: Color.lerp(purchaseGift, other.purchaseGift, t)!,
      profitPositive: Color.lerp(profitPositive, other.profitPositive, t)!,
      profitNegative: Color.lerp(profitNegative, other.profitNegative, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  static const Color _seedAmber = Color(0xFFEAB308);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seedAmber,
      brightness: Brightness.dark,
      surface: const Color(0xFF0F141A),
      surfaceContainerLowest: const Color(0xFF0A0E12),
      surfaceContainerLow: const Color(0xFF151C24),
      surfaceContainer: const Color(0xFF1B242F),
      surfaceContainerHigh: const Color(0xFF222D3B),
      surfaceContainerHighest: const Color(0xFF2B3849),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primary.withValues(alpha: 0.18),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      extensions: const [AppStatusColors.dark],
    );
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFB45309),
      brightness: Brightness.light,
      surface: const Color(0xFFF8FAFC),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: scheme.primary.withValues(alpha: 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      extensions: const [AppStatusColors.light],
    );
  }
}

extension AppThemeContext on BuildContext {
  AppStatusColors get statusColors =>
      Theme.of(this).extension<AppStatusColors>() ?? AppStatusColors.dark;
}
