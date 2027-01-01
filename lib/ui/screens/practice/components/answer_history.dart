import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/practice_round.dart';
import '../../../../data/models/user_answer.dart';
import '../../../../l10n/l10n.dart';
import '../../../common/round_labels.dart';

String _result(BuildContext context, UserAnswer answer) {
  final strings = context.l10n;
  if (answer.isCorrect == null) return strings.viewedCard;
  final values = [
    for (final value in answer.responses)
      value.isEmpty ? strings.noAnswer : value,
  ];
  return [
    if (values.isNotEmpty) values.join(', '),
    answer.isCorrect! ? strings.correct : strings.wrong,
  ].join(' · ');
}

/// Shown only after submission, or alongside a frozen answer in history.
class AnswerComparison extends StatelessWidget {
  const AnswerComparison({
    super.key,
    required this.answer,
    required this.expected,
    this.previous,
  });

  final UserAnswer answer;
  final String expected;
  final UserAnswer? previous;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', answer.questionId))
      ..add(
        FlagProperty(
          'hasPrevious',
          value: previous != null,
          ifTrue: 'compared',
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              '${strings.practiceThisAnswer}  ${_result(context, answer)}',
              style: theme.textTheme.titleSmall,
            ),
            Text('${strings.correctAnswerLabel}  $expected'),
            if (previous case final last?)
              Text(
                '${strings.practiceLastAnswer}  ${_result(context, last)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Only live previews fetch the full, newest-first timeline. A historic round
/// remains a snapshot even if the learner has since answered more questions.
class AnswerHistory extends StatefulWidget {
  const AnswerHistory({
    super.key,
    required this.questionId,
    required this.load,
  });

  final int questionId;
  final Future<List<AnswerAttempt>> Function() load;

  @override
  State<AnswerHistory> createState() => _AnswerHistoryState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', questionId))
      ..add(
        ObjectFlagProperty<Future<List<AnswerAttempt>> Function()>.has(
          'load',
          load,
        ),
      );
  }
}

class _AnswerHistoryState extends State<AnswerHistory> {
  late Future<List<AnswerAttempt>> _history = widget.load();

  @override
  void didUpdateWidget(AnswerHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.questionId != oldWidget.questionId) _history = widget.load();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FutureBuilder<List<AnswerAttempt>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return TextButton(
              key: AppKeys.practiceHistoryRetry,
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => setState(() => _history = widget.load()),
              child: Text('${strings.loadFailed}  ${strings.retry}'),
            );
          }
          final attempts = snapshot.data;
          if (attempts == null) return const LinearProgressIndicator();
          if (attempts.isEmpty) return Text(strings.practiceNoAttempts);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  strings.practiceAnswers,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              for (final (index, attempt) in attempts.indexed)
                _entry(context, index, attempt),
            ],
          );
        },
      ),
    );
  }

  Widget _entry(BuildContext context, int index, AnswerAttempt attempt) {
    final theme = Theme.of(context);
    final round = attempt.round;
    final strings = context.l10n;
    final source = round == null
        ? strings.savedAnswer
        : roundLabel(context, round, chapter: round.chapterTitle);
    final localizations = MaterialLocalizations.of(context);
    final time = attempt.answer.answeredAt;
    final date = time > 0 && time <= 8640000000000000
        ? DateTime.fromMillisecondsSinceEpoch(time)
        : null;
    final label = [
      if (index == 0) strings.roundLatest,
      source,
      if (date != null) localizations.formatShortDate(date),
      if (date != null) TimeOfDay.fromDateTime(date).format(context),
    ];
    return Padding(
      key: AppKeys.practiceAttempt('${widget.questionId}_$index'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            label.join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            _result(context, attempt.answer),
            style: theme.textTheme.titleSmall,
          ),
        ],
      ),
    );
  }
}
