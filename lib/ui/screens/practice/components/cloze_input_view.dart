import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';

class ClozeInputView extends StatefulWidget {
  final Question question;
  final List<String> responses;
  final bool showAnswer;

  /// Practice can grade explicitly. Tests only collect drafts until hand-in.
  final ValueChanged<List<String>>? onSubmit;
  final ValueChanged<List<String>>? onDraftChanged;

  const ClozeInputView({
    super.key,
    required this.question,
    required this.responses,
    required this.showAnswer,
    this.onSubmit,
    this.onDraftChanged,
  });

  @override
  State<ClozeInputView> createState() => _ClozeInputViewState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', question.id))
      ..add(IntProperty('responseCount', responses.length))
      ..add(
        FlagProperty('showAnswer', value: showAnswer, ifTrue: 'answer shown'),
      )
      ..add(
        ObjectFlagProperty<ValueChanged<List<String>>>.has(
          'onDraftChanged',
          onDraftChanged,
        ),
      )
      ..add(
        ObjectFlagProperty<void Function(List<String>)>.has(
          'onSubmit',
          onSubmit,
        ),
      );
  }
}

class _ClozeInputViewState extends State<ClozeInputView> {
  late List<TextEditingController> _controllers;
  late List<String> _expectedParts;

  @override
  void initState() {
    super.initState();
    _initParts();
  }

  void _initParts() {
    _expectedParts = widget.question.answer.isEmpty
        ? const ['']
        : widget.question.answer;
    _controllers = List.generate(_expectedParts.length, (i) {
      final initial = i < widget.responses.length ? widget.responses[i] : '';
      return TextEditingController(text: initial);
    });
  }

  @override
  void didUpdateWidget(covariant ClozeInputView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.question.id != oldWidget.question.id ||
        _controllers.length !=
            (widget.question.answer.isEmpty
                ? 1
                : widget.question.answer.length)) {
      for (final c in _controllers) {
        c.dispose();
      }
      _initParts();
    } else if (!listEquals(widget.responses, oldWidget.responses)) {
      // A parent may echo each draft. Preserve the selection and IME
      // composing range unless the value actually changed externally.
      for (final (i, controller) in _controllers.indexed) {
        final text = i < widget.responses.length ? widget.responses[i] : '';
        if (controller.text != text) controller.text = text;
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _editable =>
      widget.onSubmit != null || widget.onDraftChanged != null;

  void _edited(String _) {
    final values = [for (final c in _controllers) c.text];
    widget.onDraftChanged?.call(
      values.any((v) => v.trim().isNotEmpty) ? values : const [],
    );
  }

  void _submit() {
    final values = _controllers.map((c) => c.text.trim()).toList();
    if (values.any((v) => v.isNotEmpty)) {
      widget.onSubmit?.call(values);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!widget.showAnswer) {
      if (_expectedParts.length <= 1) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: theme.colorScheme.outlineVariant,
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: AppKeys.clozeInputField(0),
                  controller: _controllers.first,
                  enabled: _editable,
                  onChanged: _edited,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: context.l10n.typeAnswerHint,
                    border: InputBorder.none,
                  ),
                ),
              ),
              if (widget.onSubmit != null)
                IconButton.filled(
                  tooltip: context.l10n.submitAnswers,
                  key: AppKeys.clozeSubmitButton,
                  onPressed: _submit,
                  icon: const Icon(AppIcons.send),
                ),
            ],
          ),
        );
      }

      // Multi-blank input fields
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < _expectedParts.length; i++) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant,
                    width: 1.2,
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        context.l10n.blank(i + 1),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: AppKeys.clozeInputField(i),
                        controller: _controllers[i],
                        enabled: _editable,
                        onChanged: _edited,
                        textInputAction: i == _expectedParts.length - 1
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onSubmitted: (_) {
                          if (i == _expectedParts.length - 1) {
                            _submit();
                          }
                        },
                        decoration: InputDecoration(
                          hintText: context.l10n.answerForBlankHint(i + 1),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (widget.onSubmit != null) ...[
            const SizedBox(height: 4),
            FilledButton.icon(
              key: AppKeys.clozeSubmitButton,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _submit,
              icon: const Icon(AppIcons.check),
              label: Text(context.l10n.submitAnswers),
            ),
          ],
        ],
      );
    }

    // Answer revealed state
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < _expectedParts.length; i++) ...[
          Builder(
            builder: (context) {
              final expected = _expectedParts[i].trim();
              final answered = i < widget.responses.length
                  ? widget.responses[i].trim()
                  : '';
              final isPartCorrect =
                  answered.isNotEmpty &&
                  answered.toLowerCase() == expected.toLowerCase();

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isPartCorrect
                      ? AppColors.successColor.withValues(alpha: 0.12)
                      : AppColors.errorColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isPartCorrect
                        ? AppColors.successColor
                        : AppColors.errorColor,
                    width: 1.2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isPartCorrect ? AppIcons.correct : AppIcons.incorrect,
                          color: isPartCorrect
                              ? AppColors.successColor
                              : AppColors.errorColor,
                          size: AppIconSize.feedback,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _expectedParts.length > 1
                              ? context.l10n.blank(i + 1)
                              : context.l10n.yourAnswer,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isPartCorrect
                                ? AppColors.successColor
                                : AppColors.errorColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      answered.isEmpty ? context.l10n.noAnswer : answered,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!isPartCorrect) ...[
                      const SizedBox(height: 6),
                      Text(
                        context.l10n.correctAnswer(expected),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.successColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
