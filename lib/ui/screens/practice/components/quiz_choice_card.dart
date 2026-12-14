import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ezp/ezp.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../common/markdown_view.dart';

class QuizChoiceCard extends StatefulWidget {
  final QuestionChoice choice;

  /// Renders a checkbox-style badge and exposes `checked` semantics instead
  /// of the mutually exclusive radio-style default.
  final bool multiSelect;
  final bool isSelected;
  final bool showAnswer;
  final bool isCorrectChoice;
  final VoidCallback? onTap;
  final String? imageBasePath;

  const QuizChoiceCard({
    super.key,
    required this.choice,
    this.multiSelect = false,
    required this.isSelected,
    required this.showAnswer,
    required this.isCorrectChoice,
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
          value: isCorrectChoice,
          ifTrue: 'correct',
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}

class _QuizChoiceCardState extends State<QuizChoiceCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _shakeAnimation = Tween<double>(
      begin: 0.0,
      end: 8.0,
    ).chain(CurveTween(curve: Curves.elasticIn)).animate(_shakeController);

    if (widget.showAnswer && widget.isSelected && !widget.isCorrectChoice) {
      _shakeController.forward();
    }
  }

  @override
  void didUpdateWidget(covariant QuizChoiceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.showAnswer &&
        widget.showAnswer &&
        widget.isSelected &&
        !widget.isCorrectChoice) {
      _shakeController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Color containerColor;
    Color borderColor;
    Color badgeColor;
    Color badgeTextColor;

    if (widget.showAnswer) {
      if (widget.isCorrectChoice) {
        containerColor = AppColors.successColor.withValues(alpha: 0.12);
        borderColor = AppColors.successColor;
        badgeColor = AppColors.successColor;
        badgeTextColor = Colors.white;
      } else if (widget.isSelected) {
        containerColor = AppColors.errorColor.withValues(alpha: 0.12);
        borderColor = AppColors.errorColor;
        badgeColor = AppColors.errorColor;
        badgeTextColor = Colors.white;
      } else {
        containerColor = theme.colorScheme.surface;
        borderColor = theme.colorScheme.outlineVariant;
        badgeColor = theme.colorScheme.surfaceContainerHighest;
        badgeTextColor = theme.colorScheme.onSurfaceVariant;
      }
    } else if (widget.isSelected) {
      containerColor = theme.colorScheme.primary.withValues(alpha: 0.1);
      borderColor = theme.colorScheme.primary;
      badgeColor = theme.colorScheme.primary;
      badgeTextColor = Colors.white;
    } else {
      containerColor = theme.colorScheme.surface;
      borderColor = theme.colorScheme.outlineVariant;
      badgeColor = theme.colorScheme.surfaceContainerHighest;
      badgeTextColor = theme.colorScheme.onSurfaceVariant;
    }

    return Semantics(
      button: widget.onTap != null,
      onTap: widget.onTap,
      selected: widget.multiSelect ? null : widget.isSelected,
      checked: widget.multiSelect ? widget.isSelected : null,
      inMutuallyExclusiveGroup: !widget.multiSelect,
      label: '${widget.choice.key}. ${widget.choice.content}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _shakeAnimation,
        builder: (context, child) {
          final offset =
              widget.showAnswer && widget.isSelected && !widget.isCorrectChoice
              ? math.sin(_shakeAnimation.value * math.pi * 2) * 6
              : 0.0;
          return Transform.translate(offset: Offset(offset, 0), child: child);
        },
        child: AnimatedScale(
          scale: _isPressed ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          child: Material(
            color: containerColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: borderColor, width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (pressed) {
                setState(() => _isPressed = pressed);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: badgeColor,
                        shape: widget.multiSelect
                            ? BoxShape.rectangle
                            : BoxShape.circle,
                        borderRadius: widget.multiSelect
                            ? BorderRadius.circular(8)
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        widget.choice.key,
                        style: TextStyle(
                          color: badgeTextColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MarkdownView(
                        data: widget.choice.content,
                        selectable: false,
                        imageBasePath: widget.imageBasePath,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                    ),
                    if (widget.showAnswer) ...[
                      const SizedBox(width: 8),
                      if (widget.isCorrectChoice)
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.successColor,
                          size: 22,
                        )
                      else if (widget.isSelected)
                        const Icon(
                          Icons.cancel_rounded,
                          color: AppColors.errorColor,
                          size: 22,
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
