import 'dart:math' as math;

import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../l10n/l10n.dart';
import '../../../common/markdown_view.dart';

class QuizChoiceCard extends StatefulWidget {
  /// One line at the default text scale. Longer content grows naturally.
  static const minHeight = 56.0;

  final QuestionChoice choice;

  /// Renders a checkbox-style badge and exposes `checked` semantics instead
  /// of the mutually exclusive radio-style default.
  final bool multiSelect;
  final bool isSelected;
  final bool showAnswer;
  final bool isCorrectChoice;

  /// In preview, unanswered correct choices are answers, never omissions.
  final bool hasResponse;
  final VoidCallback? onTap;
  final String? imageBasePath;

  const QuizChoiceCard({
    super.key,
    required this.choice,
    this.multiSelect = false,
    required this.isSelected,
    required this.showAnswer,
    required this.isCorrectChoice,
    this.hasResponse = true,
    this.onTap,
    this.imageBasePath,
  });

  @override
  State<QuizChoiceCard> createState() => _QuizChoiceCardState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('choiceKey', choice.key))
      ..add(
        FlagProperty('multiSelect', value: multiSelect, ifTrue: 'multi-select'),
      )
      ..add(FlagProperty('isSelected', value: isSelected, ifTrue: 'selected'))
      ..add(
        FlagProperty('showAnswer', value: showAnswer, ifTrue: 'answer shown'),
      )
      ..add(
        FlagProperty(
          'isCorrectChoice',
          value: showAnswer && isCorrectChoice,
          ifTrue: 'correct',
        ),
      )
      ..add(FlagProperty('hasResponse', value: hasResponse, ifTrue: 'answered'))
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}

class _QuizChoiceCardState extends State<QuizChoiceCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final selected = widget.isSelected;
    final revealed = widget.showAnswer;
    final incorrect = revealed && selected && !widget.isCorrectChoice;
    final missed =
        revealed &&
        widget.multiSelect &&
        widget.hasResponse &&
        !selected &&
        widget.isCorrectChoice;
    final choice = widget.choice;
    final badgeSize = MediaQuery.textScalerOf(context).scale(14) + 16;

    var background = colors.surface;
    var accent = colors.onSurfaceVariant;
    IconData? icon;
    String? result;
    if (incorrect) {
      background = colors.errorContainer;
      accent = colors.onErrorContainer;
      icon = AppIcons.incorrect;
      result = context.l10n.choiceIncorrect;
    } else if (missed) {
      background = Color.alphaBlend(
        AppColors.warningColor.withValues(alpha: 0.14),
        colors.surface,
      );
      accent = colors.onSurface;
      icon = AppIcons.missed;
      result = context.l10n.choiceMissed;
    } else if (revealed && widget.isCorrectChoice) {
      background = colors.tertiaryContainer;
      accent = colors.onTertiaryContainer;
      icon = AppIcons.correct;
      result = selected
          ? context.l10n.choiceCorrect
          : context.l10n.choiceAnswer;
    } else if (selected) {
      background = colors.primaryContainer;
      accent = colors.onPrimaryContainer;
      icon = AppIcons.check;
    }

    // Imported banks may use words as choice keys. Keep those in the
    // wrapping text column rather than clipping them inside a letter badge.
    final useBadge = choice.key.characters.length == 1;
    final keyLabel = Text(
      choice.key,
      style: TextStyle(
        color: accent,
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
    );
    final row = Row(
      children: [
        if (useBadge) ...[
          Container(
            width: badgeSize,
            height: badgeSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              shape: widget.multiSelect ? BoxShape.rectangle : BoxShape.circle,
              borderRadius: widget.multiSelect
                  ? BorderRadius.circular(8)
                  : null,
            ),
            child: keyLabel,
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!useBadge) keyLabel,
              MarkdownView(
                data: choice.content,
                selectable: false,
                imageBasePath: widget.imageBasePath,
                style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
              ),
              // For a correct single answer the checkmark already says it.
              // Keep the spoken result and avoid moving the answer text.
              if (result != null &&
                  (widget.multiSelect || !selected || !widget.isCorrectChoice))
                Text(
                  result,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        // Reserve the checkmark's space so toggling never reflows the choice.
        const SizedBox(width: 8),
        SizedBox.square(
          dimension: AppIconSize.feedback,
          child: icon == null
              ? null
              : Icon(icon, color: accent, size: AppIconSize.feedback),
        ),
      ],
    );

    final onTap = revealed ? null : widget.onTap;
    final card = Material(
      color: background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      animationDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 140),
      child: InkWell(
        onTap: onTap,
        splashFactory: reduceMotion ? NoSplash.splashFactory : null,
        onHighlightChanged: reduceMotion
            ? null
            : (pressed) {
                setState(() => _isPressed = pressed);
              },
        child: Container(
          constraints: const BoxConstraints(
            minHeight: QuizChoiceCard.minHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: row,
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      onTap: onTap,
      selected: widget.multiSelect ? null : selected,
      checked: widget.multiSelect ? selected : null,
      inMutuallyExclusiveGroup: !widget.multiSelect,
      label: '${choice.key}. ${choice.content}',
      value: result,
      excludeSemantics: true,
      child: reduceMotion
          ? card
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(end: incorrect ? 1 : 0),
              duration: const Duration(milliseconds: 260),
              builder: (context, t, child) {
                final x = incorrect
                    ? math.sin(t * math.pi * 4) * (1 - t) * 6
                    : 0.0;
                return Transform.translate(offset: Offset(x, 0), child: child);
              },
              child: AnimatedScale(
                scale: _isPressed && onTap != null ? 0.985 : 1.0,
                duration: const Duration(milliseconds: 100),
                child: card,
              ),
            ),
    );
  }
}
