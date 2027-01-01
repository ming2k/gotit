import 'package:flutter/widgets.dart';

import '../../data/models/practice_round.dart';
import '../../data/models/practice_scope.dart';
import '../../l10n/l10n.dart';

String roundLabel(
  BuildContext context,
  PracticeRound round, {
  String? chapter,
}) {
  final l10n = context.l10n;
  final name = switch (round.scope) {
    BookScope() => l10n.wholeBook,
    ChapterScope() => chapter ?? round.chapterTitle ?? l10n.chapters,
    ReviewScope(set: ReviewSet.mistakes) => l10n.reviewMistakes,
    ReviewScope(set: ReviewSet.starred) => l10n.reviewStarred,
    QuestionIdsScope() => switch (round.selectedOrigin) {
      SelectedOrigin.search => l10n.roundSearchSource,
      SelectedOrigin.testMistakes => l10n.roundTestSource,
      SelectedOrigin.retry => l10n.roundRetry,
      _ => l10n.roundSelected,
    },
  };
  return '$name · ${l10n.roundNumber(round.number)}';
}
