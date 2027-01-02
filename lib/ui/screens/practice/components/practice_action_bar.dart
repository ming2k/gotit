import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../l10n/l10n.dart';

/// The primary action remains at thumb height, outside the question scroller.
class PracticeActionBar extends StatelessWidget {
  const PracticeActionBar({
    super.key,
    required this.starred,
    required this.onToggleStar,
    required this.needsCheck,
    required this.isLast,
    this.hasSummary = false,
    required this.onPrevious,
    required this.onNext,
    required this.onCheck,
    required this.onTutor,
    this.onExplanation,
    this.confetti,
    this.burst = 0,
  });

  final bool starred;
  final VoidCallback onToggleStar;
  final bool needsCheck;
  final bool isLast;
  final bool hasSummary;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onCheck;
  final VoidCallback onTutor;
  final ConfettiController? confetti;
  final int burst;
  final VoidCallback? onExplanation;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(FlagProperty('starred', value: starred, ifTrue: 'starred'))
      ..add(ObjectFlagProperty<VoidCallback>.has('onToggleStar', onToggleStar))
      ..add(FlagProperty('needsCheck', value: needsCheck, ifTrue: 'check'))
      ..add(FlagProperty('isLast', value: isLast, ifTrue: 'last'))
      ..add(FlagProperty('hasSummary', value: hasSummary, ifTrue: 'summary'))
      ..add(
        FlagProperty('confetti', value: confetti != null, ifTrue: 'enabled'),
      )
      ..add(IntProperty('burst', burst))
      ..add(ObjectFlagProperty<VoidCallback>.has('onPrevious', onPrevious))
      ..add(ObjectFlagProperty<VoidCallback>.has('onNext', onNext))
      ..add(ObjectFlagProperty<VoidCallback>.has('onCheck', onCheck))
      ..add(
        ObjectFlagProperty<VoidCallback>.has('onExplanation', onExplanation),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onTutor', onTutor));
  }

  // Paint only behind the leading edge of the button, below the label. The
  // emitter itself has no bounds and can otherwise draw across the screen.
  Widget _celebration(BuildContext context, Set<WidgetState> _, Widget? label) {
    final color = Theme.of(context).colorScheme.onPrimary;
    return Stack(
      children: [
        PositionedDirectional(
          start: 4,
          top: 0,
          bottom: 0,
          width: 40,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ClipRect(
                key: AppKeys.practiceConfettiBurst(burst),
                child: Center(
                  child: ConfettiWidget(
                    key: AppKeys.practiceConfetti,
                    confettiController: confetti!,
                    blastDirectionality: BlastDirectionality.explosive,
                    emissionFrequency: 0,
                    numberOfParticles: 7,
                    minBlastForce: 1,
                    maxBlastForce: 3,
                    minimumSize: const Size(3, 2),
                    maximumSize: const Size(6, 3),
                    colors: [
                      color.withValues(alpha: .85),
                      color.withValues(alpha: .5),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        ?label,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    final nextLabel = hasSummary
        ? strings.summary
        : isLast
        ? strings.overview
        : strings.next;
    final scheme = theme.colorScheme;
    final previous = IconButton(
      key: AppKeys.practicePrevButton,
      tooltip: strings.previous,
      onPressed: onPrevious,
      icon: const Icon(AppIcons.previous),
    );
    final star = IconButton(
      key: AppKeys.practiceStarButton,
      tooltip: starred ? strings.unstar : strings.star,
      isSelected: starred,
      selectedIcon: Icon(
        AppIcons.starred,
        color: scheme.brightness == Brightness.dark
            ? AppColors.warningColor
            : const Color(0xFFAB6500),
      ),
      onPressed: onToggleStar,
      icon: const Icon(AppIcons.star),
    );
    final primary = FilledButton.icon(
      key: needsCheck ? AppKeys.choiceSubmitButton : AppKeys.practiceNextButton,
      style: FilledButton.styleFrom(
        backgroundColor: Color.alphaBlend(
          Colors.black.withValues(alpha: .18),
          scheme.primary,
        ),
        backgroundBuilder: confetti == null || needsCheck ? null : _celebration,
        minimumSize: const Size(64, 48),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        textStyle: theme.textTheme.titleMedium,
      ),
      onPressed: needsCheck ? onCheck : onNext,
      icon: needsCheck || isLast || hasSummary
          ? null
          : const Icon(AppIcons.next, size: AppIconSize.list),
      iconAlignment: IconAlignment.end,
      label: Text(
        needsCheck ? strings.checkAnswer : nextLabel,
        textAlign: TextAlign.center,
      ),
    );
    final secondary = needsCheck
        ? IconButton(
            key: AppKeys.practiceNextButton,
            onPressed: onNext,
            tooltip: isLast ? strings.overview : strings.nextWithoutChecking,
            icon: Icon(isLast ? AppIcons.overview : AppIcons.forward),
          )
        : IconButton(
            key: AppKeys.practiceShowExplanationButton,
            onPressed: onExplanation,
            tooltip: strings.showExplanationAnalysis,
            icon: const Icon(AppIcons.explanation),
          );
    final tutor = IconButton(
      key: AppKeys.practiceAskAiButton,
      tooltip: strings.aiTutor,
      onPressed: onTutor,
      icon: const Icon(AppIcons.tutor),
    );

    Widget layout(BuildContext context, BoxConstraints constraints) {
      // Reserve five ems for all labels so changing question
      // state never moves the controls between rows.
      final em = MediaQuery.textScalerOf(context)
          .scale(theme.textTheme.titleMedium!.fontSize!);
      if (constraints.maxWidth < 4 * 48 + 16 + 5 * em) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [star, previous, secondary, tutor],
            ),
            const SizedBox(height: 4),
            primary,
          ],
        );
      }
      return Row(
        children: [
          star,
          previous,
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: primary,
            ),
          ),
          secondary,
          tutor,
        ],
      );
    }

    return Material(
      color: scheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Divider(height: 1, thickness: 0, color: scheme.outlineVariant),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(8, 8, 8, 12),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: IconButtonTheme(
                  data: IconButtonThemeData(
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                      iconSize: AppIconSize.action,
                      foregroundColor: scheme.onSurfaceVariant,
                    ),
                  ),
                  child: LayoutBuilder(builder: layout),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
