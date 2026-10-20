import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

class BookAvatar extends StatelessWidget {
  final int bookId;
  final String displayName;
  final String? iconName;
  final double size;

  const BookAvatar({
    super.key,
    required this.bookId,
    required this.displayName,
    this.iconName,
    this.size = 44,
  });

  IconData _resolveIcon(String? name) {
    if (name == null || name.isEmpty) return Icons.menu_book_rounded;
    switch (name.toLowerCase()) {
      case 'school':
        return Icons.school_rounded;
      case 'calculate':
        return Icons.calculate_rounded;
      case 'explore':
        return Icons.explore_rounded;
      case 'language':
        return Icons.language_rounded;
      case 'auto_stories':
        return Icons.auto_stories_rounded;
      case 'science':
        return Icons.science_rounded;
      case 'history_edu':
        return Icons.history_edu_rounded;
      case 'psychology':
        return Icons.psychology_rounded;
      default:
        return Icons.menu_book_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = AppColors.getBookColor(bookId);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Center(
        child: Icon(
          _resolveIcon(iconName),
          color: color,
          size: size * 0.52,
        ),
      ),
    );
  }
}
