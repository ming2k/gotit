import 'package:flutter/material.dart';
import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/question.dart';

class ClozeInputView extends StatefulWidget {
  final Question question;
  final String? selectedOption;
  final bool showAnswer;
  final void Function(String answer)? onSubmit;

  const ClozeInputView({
    super.key,
    required this.question,
    required this.selectedOption,
    required this.showAnswer,
    this.onSubmit,
  });

  @override
  State<ClozeInputView> createState() => _ClozeInputViewState();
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
    final rawParts = widget.question.answer.split(';').map((s) => s.trim()).toList();
    _expectedParts = rawParts.isEmpty ? [''] : rawParts;

    final userParts = (widget.selectedOption ?? '').split(';');
    _controllers = List.generate(_expectedParts.length, (i) {
      final initialVal = i < userParts.length ? userParts[i].trim() : '';
      return TextEditingController(text: initialVal);
    });
  }

  @override
  void didUpdateWidget(covariant ClozeInputView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.question.id != oldWidget.question.id ||
        widget.selectedOption != oldWidget.selectedOption) {
      for (final c in _controllers) {
        c.dispose();
      }
      _initParts();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final values = _controllers.map((c) => c.text.trim()).toList();
    if (values.any((v) => v.isNotEmpty)) {
      widget.onSubmit?.call(values.join(';'));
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
                  enabled: widget.onSubmit != null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    hintText: 'Type your answer here...',
                    border: InputBorder.none,
                  ),
                ),
              ),
              IconButton.filled(
                key: AppKeys.clozeSubmitButton,
                onPressed: widget.onSubmit != null ? _submit : null,
                icon: const Icon(Icons.arrow_upward_rounded),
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Blank ${i + 1}',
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
                        enabled: widget.onSubmit != null,
                        textInputAction: i == _expectedParts.length - 1
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onSubmitted: (_) {
                          if (i == _expectedParts.length - 1) {
                            _submit();
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Answer for blank ${i + 1}...',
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
          const SizedBox(height: 4),
          FilledButton.icon(
            key: AppKeys.clozeSubmitButton,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: widget.onSubmit != null ? _submit : null,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Submit Answers'),
          ),
        ],
      );
    }

    // Answer revealed state
    final userParts = (widget.selectedOption ?? '').split(';');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < _expectedParts.length; i++) ...[
          Builder(builder: (context) {
            final expected = _expectedParts[i].trim();
            final answered = (i < userParts.length ? userParts[i] : '').trim();
            final isPartCorrect =
                answered.isNotEmpty && answered.toLowerCase() == expected.toLowerCase();

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isPartCorrect
                    ? AppColors.successColor.withValues(alpha: 0.12)
                    : AppColors.errorColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isPartCorrect ? AppColors.successColor : AppColors.errorColor,
                  width: 1.2,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isPartCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded,
                        color: isPartCorrect ? AppColors.successColor : AppColors.errorColor,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _expectedParts.length > 1 ? 'Blank ${i + 1}' : 'Your Answer',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: isPartCorrect ? AppColors.successColor : AppColors.errorColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    answered.isEmpty ? '(No answer)' : answered,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!isPartCorrect) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Correct: $expected',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.successColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
