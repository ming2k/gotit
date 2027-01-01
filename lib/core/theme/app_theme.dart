import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_icons.dart';

abstract final class AppShapes {
  static const control = BorderRadius.all(Radius.circular(12));
  static const card = BorderRadius.all(Radius.circular(16));
  static const sheet = BorderRadius.vertical(top: Radius.circular(20));

  static const cardShape = RoundedRectangleBorder(borderRadius: card);
}

extension AppSurfaces on ColorScheme {
  Color get inset =>
      brightness == Brightness.dark ? surfaceContainerHigh : surfaceContainer;
}

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.seedColor,
      onPrimary: Colors.white,
      inversePrimary: const Color(0xFF8AC5FF),
      primaryContainer: const Color(0xFFE5F1FF),
      onPrimaryContainer: const Color(0xFF003E7E),
      secondary: const Color(0xFF8E8E93),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE5E5EA),
      onSecondaryContainer: const Color(0xFF1D1D1F),
      tertiary: AppColors.successColor,
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFE8F8EE),
      onTertiaryContainer: const Color(0xFF0B5F28),
      error: AppColors.errorColor,
      onError: Colors.white,
      errorContainer: const Color(0xFFFFE9E8),
      onErrorContainer: const Color(0xFF8A120D),
      surface: Colors.white,
      onSurface: const Color(0xFF1D1D1F),
      onSurfaceVariant: const Color(0xFF595D66),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF9F9FB),
      surfaceContainer: const Color(0xFFF2F2F7),
      surfaceContainerHigh: const Color(0xFFEDEDF2),
      surfaceContainerHighest: const Color(0xFFE5E5EA),
      outline: const Color(0xFFC7C7CC),
      outlineVariant: const Color(0xFFE5E5EA),
    );

    return _build(colorScheme, const Color(0xFFF5F5F7));
  }

  static ThemeData get darkTheme {
    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: const Color(0xFF0A84FF),
      onPrimary: Colors.white,
      inversePrimary: const Color(0xFF0056B3),
      primaryContainer: const Color(0xFF003E7E),
      onPrimaryContainer: const Color(0xFFE5F1FF),
      secondary: const Color(0xFF98989D),
      onSecondary: const Color(0xFF1C1C1E),
      secondaryContainer: const Color(0xFF3A3A3C),
      onSecondaryContainer: const Color(0xFFF2F2F7),
      tertiary: const Color(0xFF32D74B),
      onTertiary: const Color(0xFF062D13),
      tertiaryContainer: const Color(0xFF0B5F28),
      onTertiaryContainer: const Color(0xFFE8F8EE),
      error: const Color(0xFFFF453A),
      onError: Colors.white,
      errorContainer: const Color(0xFF8A120D),
      onErrorContainer: const Color(0xFFFFE9E8),
      surface: const Color(0xFF1C1C1E),
      onSurface: const Color(0xFFF2F2F7),
      onSurfaceVariant: const Color(0xFFB9BEC8),
      surfaceContainerLowest: const Color(0xFF121212),
      surfaceContainerLow: const Color(0xFF18181A),
      surfaceContainer: const Color(0xFF1C1C1E),
      surfaceContainerHigh: const Color(0xFF2C2C2E),
      surfaceContainerHighest: const Color(0xFF3A3A3C),
      outline: const Color(0xFF636366),
      outlineVariant: const Color(0xFF3A3A3C),
    );

    return _build(colorScheme, const Color(0xFF000000));
  }

  static ThemeData _build(ColorScheme scheme, Color background) {
    final toolbarIcons = IconThemeData(
      color: scheme.onSurface,
      size: AppIconSize.action,
    );
    const control = RoundedRectangleBorder(borderRadius: AppShapes.control);
    const field = OutlineInputBorder(
      borderRadius: AppShapes.control,
      borderSide: BorderSide.none,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(AppIcons.back),
        closeButtonIconBuilder: (_) => const Icon(AppIcons.close),
      ),
      scaffoldBackgroundColor: background,
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        shape: AppShapes.cardShape,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: control,
          minimumSize: const Size(64, 48),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: control,
          minimumSize: const Size(64, 48),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: scheme.inset,
        border: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(borderRadius: AppShapes.sheet),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        shape: AppShapes.cardShape,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        // Transparent app bars cannot infer icon contrast from their own fill.
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarBrightness: scheme.brightness,
          statusBarIconBrightness: scheme.brightness == Brightness.light
              ? Brightness.dark
              : Brightness.light,
        ),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: toolbarIcons,
        actionsIconTheme: toolbarIcons,
      ),
      navigationBarTheme: _navigationBarTheme(
        backgroundColor: scheme.surfaceContainerLowest,
        selectedColor: scheme.primary,
        unselectedColor: scheme.onSurfaceVariant,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 0.8,
        space: 1,
      ),
    );
  }

  /// Compact bottom navigation bar: no capsule/pill indicator or switch
  /// highlight (selected destination is conveyed by solid icon and color),
  /// tighter label spacing, reduced top gap, and lowered overall height.
  static NavigationBarThemeData _navigationBarTheme({
    required Color backgroundColor,
    required Color selectedColor,
    required Color unselectedColor,
  }) {
    return NavigationBarThemeData(
      height: 50,
      elevation: 0,
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      indicatorShape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
      ),
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelPadding: EdgeInsets.zero,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          size: AppIconSize.action,
          color: states.contains(WidgetState.selected)
              ? selectedColor
              : unselectedColor,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final isSelected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          letterSpacing: 0.1,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          color: isSelected ? selectedColor : unselectedColor,
        );
      }),
    );
  }
}
