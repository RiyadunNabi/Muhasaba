import 'package:material_ui/material_ui.dart';

/// Material 3 light and dark themes for Muhasaba.
///
/// Uses a refined obsidian-slate dark palette and clean alabaster light
/// palette accented with emerald primary, warm amber-gold secondary, and
/// coral-rose tertiary for subtle, eye-catching clarity without visual noise.
abstract final class AppTheme {
  static const _emeraldDark = Color(0xFF2DD4A0);
  static const _emeraldLight = Color(0xFF059669);
  static const _amberDark = Color(0xFFF5B041);
  static const _amberLight = Color(0xFFD97706);
  static const _coralDark = Color(0xFFF44E66);
  static const _coralLight = Color(0xFFE11D48);

  static ThemeData light() {
    final base = ColorScheme.fromSeed(seedColor: _emeraldLight);
    final scheme = base.copyWith(
      primary: _emeraldLight,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFD1FAE5),
      onPrimaryContainer: const Color(0xFF064E3B),
      secondary: _amberLight,
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFFEF3C7),
      onSecondaryContainer: const Color(0xFF78350F),
      tertiary: _coralLight,
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFFFE4E6),
      onTertiaryContainer: const Color(0xFF881337),
      surface: const Color(0xFFFFFFFF),
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFF8FAFC),
      surfaceContainer: const Color(0xFFF1F5F9),
      surfaceContainerHigh: const Color(0xFFE8EEF5),
      surfaceContainerHighest: const Color(0xFFE2E8F0),
      outlineVariant: const Color(0xFFDFE6EF),
    );
    return _build(scheme, scaffoldBg: const Color(0xFFF4F6FA));
  }

  static ThemeData dark() {
    final base = ColorScheme.fromSeed(
      seedColor: _emeraldDark,
      brightness: Brightness.dark,
    );
    final scheme = base.copyWith(
      primary: _emeraldDark,
      onPrimary: const Color(0xFF04261B),
      primaryContainer: const Color(0xFF0F352B),
      onPrimaryContainer: const Color(0xFFA7F3D0),
      secondary: _amberDark,
      onSecondary: const Color(0xFF2B1902),
      secondaryContainer: const Color(0xFF3A2910),
      onSecondaryContainer: const Color(0xFFFDE68A),
      tertiary: _coralDark,
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFF3F1620),
      onTertiaryContainer: const Color(0xFFFFD6DC),
      surface: const Color(0xFF111622),
      surfaceContainerLowest: const Color(0xFF0D111A),
      surfaceContainerLow: const Color(0xFF141B29),
      surfaceContainer: const Color(0xFF182030),
      surfaceContainerHigh: const Color(0xFF1E283B),
      surfaceContainerHighest: const Color(0xFF263248),
      outlineVariant: const Color(0xFF243046),
    );
    return _build(scheme, scaffoldBg: const Color(0xFF0B0F17));
  }

  static ThemeData _build(ColorScheme scheme, {required Color scaffoldBg}) {
    final isDark = scheme.brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scaffoldBg,
        foregroundColor: scheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? const Color(0xFF141B28) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF101521) : Colors.white,
        indicatorColor: scheme.primary.withValues(alpha: isDark ? 0.18 : 0.14),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF161E2E) : const Color(0xFFF6F8FB),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? const Color(0xFF131926) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
