import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';
import 'quiz_choice_card.dart';

/// Renders the choices of a choice-based question and collects a response.
///
/// Single answers submit on tap. Each multi-select edit reports an ordered
/// draft to the parent, which can place Check outside the scrolling content.
///
/// The view is read-only when [showAnswer] is true or [onSubmit] is null.
class ChoiceQuestionView extends StatefulWidget {
  static const _spacing = 8.0;
  static const _headingGap = 8.0;
  static double _headingHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(24);

  /// Shared reference for the first answer, independent of the actual number
  /// of options. Extra rows and multiline answers can scroll below it.
  static double fourRowHeight(BuildContext context) =>
      _headingHeight(context) +
      _headingGap +
      4 * QuizChoiceCard.minHeight +
      3 * _spacing;

  final Question question;

  /// The saved response or current draft, in choice order.
  final List<String> responses;
  final bool showAnswer;
  final bool showSubmitButton;
  final ValueChanged<List<String>>? onDraftChanged;
  final ValueChanged<List<String>>? onSubmit;
  final VoidCallback? onSelectionChanged;
  final String? imageBasePath;

  const ChoiceQuestionView({
    super.key,
    required this.question,
    required this.responses,
    required this.showAnswer,
    this.showSubmitButton = true,
    this.onDraftChanged,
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
        FlagProperty(
          'showSubmitButton',
          value: showSubmitButton,
          ifFalse: 'external submission',
        ),
      )
      ..add(
        ObjectFlagProperty<ValueChanged<List<String>>>.has(
          'onDraftChanged',
          onDraftChanged,
        ),
      )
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
    widget.onDraftChanged?.call(_orderedSelection);
  }

  String _result(AppLocalizations strings) {
    final question = widget.question;
    if (widget.responses.isEmpty) {
      return strings.correctAnswer(question.answerLabel);
    }
    final missed = <String>[];
    final wrong = <String>[];
    for (final choice in question.choices) {
      final selected = _selection.contains(choice.key);
      final correct = question.isCorrectChoiceKey(choice.key);
      if (correct && !selected) missed.add(choice.key);
      if (!correct && selected) wrong.add(choice.key);
    }
    if (missed.isEmpty && wrong.isEmpty) return strings.correct;
    return [
      if (wrong.isNotEmpty) strings.wrongChoices(wrong.join(', ')),
      if (missed.isNotEmpty) strings.missedChoices(missed.join(', ')),
    ].join(' · ');
  }

  Widget _heading(AppLocalizations strings) {
    if (!widget.question.isMultiSelect) return Text(strings.singleChoice);
    if (widget.showAnswer) {
      return Semantics(liveRegion: true, child: Text(_result(strings)));
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [
        Text(strings.multiSelect),
        Text(strings.selectionCount(_selection.length)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = widget.question;
    final isMultiSelect = question.isMultiSelect;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Mixed CJK and numeric labels can differ slightly in line height.
        // Reserve one line across modes, allowing longer feedback to wrap.
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: ChoiceQuestionView._headingHeight(context),
          ),
          child: DefaultTextStyle(
            style: theme.textTheme.labelLarge!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            child: _heading(context.l10n),
          ),
        ),
        const SizedBox(height: ChoiceQuestionView._headingGap),
        for (final (index, choice) in question.choices.indexed) ...[
          if (index > 0) const SizedBox(height: ChoiceQuestionView._spacing),
          QuizChoiceCard(
            key: AppKeys.quizChoiceCard(choice.key),
            choice: choice,
            multiSelect: isMultiSelect,
            isSelected: _selection.contains(choice.key),
            showAnswer: widget.showAnswer,
            hasResponse: widget.responses.isNotEmpty,
            isCorrectChoice: question.isCorrectChoiceKey(choice.key),
            imageBasePath: widget.imageBasePath,
            onTap: _isLocked ? null : () => _onChoiceTap(choice.key),
          ),
        ],
        if (isMultiSelect && !_isLocked && widget.showSubmitButton)
          Padding(
            padding: const EdgeInsets.only(top: 16),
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
