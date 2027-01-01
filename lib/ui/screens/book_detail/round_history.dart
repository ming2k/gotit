import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_keys.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/models/practice_round.dart';
import '../../../data/models/round_comparison.dart';
import '../../../data/repositories/practice_round_repository.dart';
import '../../../l10n/l10n.dart';
import '../../common/round_labels.dart';

enum RoundAction { review, repeat, retry, start, end }

/// The paper is loaded on demand. Never compare two different sets just
/// because they share a name or a total.
Future<({PracticeRound earlier, RoundComparison differences})?>
previousComparison(PracticeRoundRepository repository, RoundPaper paper) async {
  final before = await repository.comparisonBase(paper.round);
  if (before == null) return null;
  final changes = RoundComparison.between(before, paper);
  if (changes == null) return null;
  return (earlier: before.round, differences: changes);
}

Future<RoundAction?> showRoundHistory(
  BuildContext context, {
  required String title,
  required RoundPaper paper,
  required ({PracticeRound earlier, RoundComparison differences})? comparison,
}) {
  final l10n = context.l10n;
  final progress = paper.round.progress;
  final theme = Theme.of(context);
  final earlier = comparison?.earlier;
  final diff = comparison?.differences;
  return showModalBottomSheet<RoundAction>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              l10n.roundCompletedCount(
                progress.studiedCount,
                paper.round.totalQuestions,
              ),
            ),
            if (progress.accuracy case final score?)
              Text(
                l10n.gradedAccuracy(
                  progress.correctCount,
                  progress.gradedCount,
                  score,
                ),
              ),
            if (progress.viewedCount > 0)
              Text('${l10n.viewed} · ${progress.viewedCount}'),
            if (earlier != null && diff != null) ...[
              const Divider(height: 28),
              Text(
                l10n.roundCompare(
                  roundLabel(context, earlier, chapter: earlier.chapterTitle),
                ),
                style: theme.textTheme.titleMedium,
              ),
              Text(
                l10n.practiceScoreChange(
                  earlier.progress.accuracy!,
                  progress.accuracy!,
                ),
              ),
              const SizedBox(height: 8),
              for (final (label, ids) in [
                (l10n.roundBothCorrect, diff.bothCorrect),
                (l10n.roundRecovered, diff.corrected),
                (l10n.roundRegressed, diff.regressed),
                (l10n.roundBothWrong, diff.bothWrong),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      Text('${ids.length}', style: theme.textTheme.titleMedium),
                    ],
                  ),
                ),
            ],
            const Divider(height: 28),
            for (final (key, action, icon, label) in [
              (
                AppKeys.roundReview,
                RoundAction.review,
                AppIcons.preview,
                l10n.roundReview,
              ),
              (
                AppKeys.roundRepeat,
                RoundAction.repeat,
                AppIcons.retry,
                l10n.roundRepeat,
              ),
              if (progress.wrongCount > 0)
                (
                  AppKeys.roundRetry,
                  RoundAction.retry,
                  AppIcons.reviewMistakes,
                  l10n.retryRoundMistakes(progress.wrongCount),
                ),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 52,
                key: key,
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(sheet, action),
              ),
          ],
        ),
      ),
    ),
  );
}
