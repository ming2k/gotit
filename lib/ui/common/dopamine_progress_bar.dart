import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';

class DopamineProgressBar extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double height;

  const DopamineProgressBar({
    super.key,
    required this.progress,
    this.height = 4.0,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      height: height,
      color: theme.colorScheme.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                width: constraints.maxWidth * clamped,
                height: height,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.seedColor,
                      if (clamped > 0.6)
                        AppColors.successColor
                      else
                        AppColors.infoColor,
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(PercentProperty('progress', progress))
      ..add(DoubleProperty('height', height));
  }
}
