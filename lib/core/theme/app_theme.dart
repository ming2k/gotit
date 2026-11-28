import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.seedColor,
      onPrimary: Colors.white,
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
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF9F9FB),
      surfaceContainer: const Color(0xFFF2F2F7),
      surfaceContainerHigh: const Color(0xFFEDEDF2),
      surfaceContainerHighest: const Color(0xFFE5E5EA),
      outline: const Color(0xFFC7C7CC),
      outlineVariant: const Color(0xFFE5E5EA),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF5F5F7),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE5E5EA), width: 0.8),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Color(0xFF1D1D1F),
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: Color(0xFF1D1D1F)),
      ),
      navigationBarTheme: _navigationBarTheme(
        backgroundColor: Colors.white,
        selectedColor: AppColors.seedColor,
        unselectedColor: const Color(0xFF8E8E93),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE5E5EA),
        thickness: 0.8,
        space: 1,
      ),
    );
  }

  static ThemeData get darkTheme {
    final colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: const Color(0xFF0A84FF),
      onPrimary: Colors.white,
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
      surfaceContainerLowest: const Color(0xFF121212),
      surfaceContainerLow: const Color(0xFF18181A),
      surfaceContainer: const Color(0xFF1C1C1E),
      surfaceContainerHigh: const Color(0xFF2C2C2E),
      surfaceContainerHighest: const Color(0xFF3A3A3C),
      outline: const Color(0xFF636366),
      outlineVariant: const Color(0xFF3A3A3C),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF000000),
      cardTheme: CardThemeData(
        color: const Color(0xFF1C1C1E),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF3A3A3C), width: 0.8),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Color(0xFFF2F2F7),
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: Color(0xFFF2F2F7)),
      ),
      navigationBarTheme: _navigationBarTheme(
        backgroundColor: const Color(0xFF121212),
        selectedColor: const Color(0xFF0A84FF),
        unselectedColor: const Color(0xFF8E8E93),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF3A3A3C),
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
      height: 56,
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
          size: 24,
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
