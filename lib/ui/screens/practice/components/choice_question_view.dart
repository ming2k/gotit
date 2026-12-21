import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';
import 'quiz_choice_card.dart';

/// Renders the choices of a choice-based question and collects a response.
///
/// Single-answer questions submit on the first tap. Multi-select questions
/// ([Question.isMultiSelect]) toggle choices locally and submit through an
/// explicit check button, so a partial selection is never graded.
///
/// The view is read-only when [showAnswer] is true or [onSubmit] is null.
class ChoiceQuestionView extends StatefulWidget {
  final Question question;

  /// The last submitted response, in choice order.
  final List<String> responses;
  final bool showAnswer;
  final ValueChanged<List<String>>? onSubmit;
  final VoidCallback? onSelectionChanged;
  final String? imageBasePath;

  const ChoiceQuestionView({
    super.key,
    required this.question,
    required this.responses,
    required this.showAnswer,
    this.onSubmit,
    this.onSelectionChanged,
    this.imageBasePath,
  });

  @override
  State<ChoiceQuestionView> createState() => _ChoiceQuestionViewState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', question.id))
      ..add(EnumProperty<QuestionType>('questionType', question.questionType))
      ..add(
        FlagProperty(
          'multiSelect',
          value: question.isMultiSelect,
          ifTrue: 'multi-select',
        ),
      )
      ..add(IntProperty('responseCount', responses.length))
      ..add(
        ObjectFlagProperty<VoidCallback>.has(
          'onSelectionChanged',
          onSelectionChanged,
        ),
      )
      ..add(
        FlagProperty('showAnswer', value: showAnswer, ifTrue: 'answer shown'),
      )
      ..add(
        ObjectFlagProperty<ValueChanged<List<String>>>.has(
          'onSubmit',
          onSubmit,
        ),
      );
  }
}

class _ChoiceQuestionViewState extends State<ChoiceQuestionView> {
  late Set<String> _selection;

  @override
  void initState() {
    super.initState();
    _selection = widget.responses.toSet();
  }

  @override
  void didUpdateWidget(covariant ChoiceQuestionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.question.id != oldWidget.question.id ||
        !listEquals(widget.responses, oldWidget.responses)) {
      _selection = widget.responses.toSet();
    }
  }

  bool get _isLocked => widget.showAnswer || widget.onSubmit == null;

  /// The current selection, ordered as the choices are listed.
  List<String> get _orderedSelection => [
    for (final choice in widget.question.choices)
      if (_selection.contains(choice.key)) choice.key,
  ];

  bool get _hasPendingChange =>
      _selection.isNotEmpty && !setEquals(_selection, widget.responses.toSet());

  void _onChoiceTap(String key) {
    if (!widget.question.isMultiSelect) {
      widget.onSubmit!([key]);
      return;
    }
    setState(() {
      if (!_selection.remove(key)) _selection.add(key);
    });
    widget.onSelectionChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = widget.question;
    final isMultiSelect = question.isMultiSelect;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMultiSelect)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              context.l10n.selectAllThatApply,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        for (final choice in question.choices)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: QuizChoiceCard(
              key: AppKeys.quizChoiceCard(choice.key),
              choice: choice,
              multiSelect: isMultiSelect,
              isSelected: _selection.contains(choice.key),
              showAnswer: widget.showAnswer,
              isCorrectChoice: question.isCorrectChoiceKey(choice.key),
              imageBasePath: widget.imageBasePath,
              onTap: _isLocked ? null : () => _onChoiceTap(choice.key),
            ),
          ),
        if (isMultiSelect && !_isLocked)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton(
              key: AppKeys.choiceSubmitButton,
              onPressed: _hasPendingChange
                  ? () => widget.onSubmit!(_orderedSelection)
                  : null,
              child: Text(context.l10n.checkAnswer),
            ),
          ),
      ],
    );
  }
}
