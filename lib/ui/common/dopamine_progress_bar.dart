import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class DopamineProgressBar extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double height;

  const DopamineProgressBar({
    super.key,
    required this.progress,
    this.height = 2.0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final track = colors.surfaceContainerHighest;
    // The app bar already announces the current question and total.
    return ExcludeSemantics(
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: ColoredBox(
          color: track,
          child: AnimatedFractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: progress.clamp(0.0, 1.0),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: ColoredBox(
              color: Color.lerp(track, colors.onSurface, 0.56)!,
            ),
          ),
        ),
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
