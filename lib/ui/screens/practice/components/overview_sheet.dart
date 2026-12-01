import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';

class OverviewSheet extends StatelessWidget {
  final int totalQuestions;
  final int currentIndex;
  final QuestionStatus Function(int index) getStatus;
  final void Function(int index) onSelectQuestion;

  const OverviewSheet({
    super.key,
    required this.totalQuestions,
    required this.currentIndex,
    required this.getStatus,
    required this.onSelectQuestion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Calculate statistics
    int correctCount = 0;
    int wrongCount = 0;
    int starredCount = 0;
    int unansweredCount = 0;

    for (int i = 0; i < totalQuestions; i++) {
      switch (getStatus(i)) {
        case QuestionStatus.correct:
          correctCount++;
          break;
        case QuestionStatus.wrong:
          wrongCount++;
          break;
        case QuestionStatus.starred:
          starredCount++;
          break;
        case QuestionStatus.unanswered:
          unansweredCount++;
          break;
      }
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.3,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.questionOverview(totalQuestions),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    key: AppKeys.overviewCloseButton,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            // Legend
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _legendItem(
                    AppColors.successColor,
                    context.l10n.correctCount(correctCount),
                  ),
                  _legendItem(
                    AppColors.errorColor,
                    context.l10n.wrongCount(wrongCount),
                  ),
                  _legendItem(
                    AppColors.warningColor,
                    context.l10n.starredCount(starredCount),
                  ),
                  _legendItem(
                    theme.colorScheme.surfaceContainerHighest,
                    context.l10n.pendingCount(unansweredCount),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: GridView.builder(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 6,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: totalQuestions,
                itemBuilder: (context, index) {
                  final status = getStatus(index);
                  final isCurrent = index == currentIndex;

                  Color bg;
                  Color textCol = Colors.white;

                  switch (status) {
                    case QuestionStatus.correct:
                      bg = AppColors.successColor;
                      break;
                    case QuestionStatus.wrong:
                      bg = AppColors.errorColor;
                      break;
                    case QuestionStatus.starred:
                      bg = AppColors.warningColor;
                      break;
                    case QuestionStatus.unanswered:
                      bg = theme.colorScheme.surfaceContainerHighest;
                      textCol = theme.colorScheme.onSurface;
                      break;
                  }

                  return InkWell(
                    key: AppKeys.overviewItem(index),
                    onTap: () {
                      onSelectQuestion(index);
                      Navigator.of(context).pop();
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(10),
                        border: isCurrent
                            ? Border.all(
                                color: theme.colorScheme.primary,
                                width: 2.5,
                              )
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: textCol,
                          fontWeight: isCurrent
                              ? FontWeight.bold
                              : FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
