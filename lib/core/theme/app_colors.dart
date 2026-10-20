import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  /// Brand action blue, close to iOS system blue
  static const Color seedColor = Color(0xFF007AFF);

  /// Semantic success color
  static const Color successColor = Color(0xFF34C759);

  /// Semantic warning color
  static const Color warningColor = Color(0xFFFF9500);

  /// Semantic info color
  static const Color infoColor = Color(0xFF5AC8FA);

  /// Semantic error color
  static const Color errorColor = Color(0xFFFF3B30);

  /// Book avatar colors — deterministic palette per bookId
  static const List<Color> bookColors = [
    Color(0xFF007AFF), // Blue
    Color(0xFF34C759), // Green
    Color(0xFFFF9500), // Orange
    Color(0xFFAF52DE), // Purple
    Color(0xFFFF3B30), // Red
    Color(0xFF5AC8FA), // Cyan
    Color(0xFFFF2D55), // Pink
    Color(0xFF8E8E93), // Gray
  ];

  static Color getBookColor(int bookId) {
    if (bookColors.isEmpty) return seedColor;
    return bookColors[bookId.abs() % bookColors.length];
  }
}
