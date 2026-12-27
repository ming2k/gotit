import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../l10n/l10n.dart';

/// The primary action remains at thumb height, outside the question scroller.
class PracticeActionBar extends StatelessWidget {
  const PracticeActionBar({
    super.key,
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
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
        child: Row(
          spacing: 4,
          children: [
            IconButton(
              key: AppKeys.practicePrevButton,
              tooltip: strings.previous,
              onPressed: onPrevious,
              icon: const Icon(AppIcons.previous, size: AppIconSize.action),
            ),
            Expanded(
              child: FilledButton(
                key: needsCheck
                    ? AppKeys.choiceSubmitButton
                    : AppKeys.practiceNextButton,
                style: FilledButton.styleFrom(
                  backgroundBuilder: confetti == null || needsCheck
                      ? null
                      : _celebration,
                  minimumSize: const Size(64, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  textStyle: theme.textTheme.titleMedium,
                ),
                onPressed: needsCheck ? onCheck : onNext,
                child: Text(
                  needsCheck ? strings.checkAnswer : nextLabel,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            if (needsCheck)
              IconButton(
                key: AppKeys.practiceNextButton,
                onPressed: onNext,
                tooltip: isLast
                    ? strings.overview
                    : strings.nextWithoutChecking,
                iconSize: AppIconSize.action,
                icon: Icon(isLast ? AppIcons.overview : AppIcons.next),
              )
            else
              IconButton(
                key: AppKeys.practiceShowExplanationButton,
                onPressed: onExplanation,
                tooltip: strings.showExplanationAnalysis,
                icon: const Icon(
                  AppIcons.explanation,
                  size: AppIconSize.action,
                ),
              ),
            IconButton(
              key: AppKeys.practiceAskAiButton,
              icon: const Icon(AppIcons.tutor, size: AppIconSize.action),
              tooltip: strings.aiTutor,
              onPressed: onTutor,
            ),
          ],
        ),
      ),
    );
  }
}
