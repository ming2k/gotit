import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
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
        // One scroll view for the whole sheet: the header and legend scroll
        // with the grid, so wrapped text at large scales can never overflow
        // the sheet's initial height, and dragging works from any point.
        return CustomScrollView(
          controller: scrollController,
          slivers: [
            SliverToBoxAdapter(
              child: Column(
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.questionOverview(totalQuestions),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          key: AppKeys.overviewCloseButton,
                          icon: const Icon(AppIcons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  // Legend
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    // Wraps onto extra lines on narrow screens and at large text
                    // scales instead of overflowing.
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 6,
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
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  const spacing = 10.0;
                  final columns =
                      (constraints.crossAxisExtent + spacing) ~/
                      (kMinInteractiveDimension + spacing);
                  return SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns.clamp(1, 6),
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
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
                          padding: const EdgeInsets.all(2),
                          // Cells have a fixed size; large text scales shrink the
                          // number to fit rather than painting past the cell.
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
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
                        ),
                      );
                    },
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

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('totalQuestions', totalQuestions))
      ..add(IntProperty('currentIndex', currentIndex));
  }
}
