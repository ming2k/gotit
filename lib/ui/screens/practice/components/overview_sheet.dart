import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/models/practice_progress.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';

enum OverviewAction { retry, finish }

class OverviewSheet extends StatelessWidget {
  final List<({QuestionStatus status, bool starred})> items;
  final int currentIndex;
  final ValueChanged<int> onSelectQuestion;
  final PracticeProgress? completedRound;

  const OverviewSheet({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelectQuestion,
    this.completedRound,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = context.l10n;
    final progress = PracticeProgress.fromStatuses(items.map((e) => e.status));
    final starredCount = items.where((e) => e.starred).length;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        // Keep the summary, legend and grid in one accessible scroll area.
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
                  if (completedRound case final round?)
                    _summary(context, round),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            strings.questionOverview(items.length),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          key: AppKeys.overviewCloseButton,
                          icon: const Icon(AppIcons.close),
                          tooltip: strings.close,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        _legendItem(
                          AppIcons.check,
                          strings.correctCount(progress.correctCount),
                        ),
                        _legendItem(
                          AppIcons.close,
                          strings.wrongCount(progress.wrongCount),
                        ),
                        if (progress.viewedCount > 0)
                          _legendItem(
                            AppIcons.preview,
                            strings.viewedCount(progress.viewedCount),
                          ),
                        _legendItem(
                          AppIcons.unselected,
                          strings.pendingCount(
                            items.length - progress.studiedCount,
                          ),
                        ),
                        _legendItem(
                          AppIcons.starred,
                          strings.starredCount(starredCount),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1),
                ],
              ),
            ),
            SliverSafeArea(
              top: false,
              sliver: SliverPadding(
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
                      itemCount: items.length,
                      itemBuilder: _cell,
                    );
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _summary(BuildContext context, PracticeProgress round) {
    final theme = Theme.of(context);
    final strings = context.l10n;
    final stats = [
      strings.roundStudied(round.studiedCount),
      if (round.accuracy case final accuracy?)
        strings.gradedAccuracy(round.correctCount, round.gradedCount, accuracy),
      if (round.viewedCount > 0) strings.viewedCount(round.viewedCount),
    ];
    return Container(
      key: AppKeys.practiceSummary,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              strings.practiceComplete,
              style: theme.textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 6),
          Text(stats.join(' · '), style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          if (round.wrongCount > 0)
            FilledButton.icon(
              key: AppKeys.practiceRetryMistakes,
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.pop(context, OverviewAction.retry),
              icon: const Icon(AppIcons.reviewMistakes),
              label: Text(strings.retryRoundMistakes(round.wrongCount)),
            ),
          TextButton(
            key: AppKeys.practiceFinish,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.pop(context, OverviewAction.finish),
            child: Text(strings.finishPractice),
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context, int index) {
    final colors = Theme.of(context).colorScheme;
    final strings = context.l10n;
    final item = items[index];
    final current = index == currentIndex;
    final (color, icon, label) = switch (item.status) {
      QuestionStatus.correct => (
        AppColors.successColor,
        AppIcons.check,
        strings.correct,
      ),
      QuestionStatus.wrong => (
        AppColors.errorColor,
        AppIcons.close,
        strings.wrong,
      ),
      QuestionStatus.viewed => (
        colors.primary,
        AppIcons.preview,
        strings.viewedCard,
      ),
      QuestionStatus.unanswered => (
        colors.outline,
        AppIcons.unselected,
        strings.unanswered,
      ),
    };
    final text = [
      strings.questionOf(index + 1, items.length),
      label,
      if (item.starred) strings.reviewStarred,
    ].join(', ');
    const radius = BorderRadius.all(Radius.circular(10));

    return Semantics(
      label: text,
      selected: current,
      button: true,
      child: InkWell(
        key: AppKeys.overviewItem(index),
        onTap: () {
          onSelectQuestion(index);
          Navigator.of(context).pop();
        },
        borderRadius: radius,
        child: ExcludeSemantics(
          child: Ink(
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: radius,
              border: current
                  ? Border.all(color: colors.primary, width: 2)
                  : null,
            ),
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(icon, size: AppIconSize.caption),
                    if (item.starred)
                      const Icon(
                        AppIcons.starred,
                        size: AppIconSize.caption,
                        color: AppColors.warningColor,
                      ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: colors.onSurface,
                          fontWeight: current
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legendItem(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.caption),
        const SizedBox(width: 4),
        Flexible(child: Text(label)),
      ],
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('totalQuestions', items.length))
      ..add(IntProperty('currentIndex', currentIndex))
      ..add(IntProperty('roundCount', completedRound?.studiedCount))
      ..add(
        ObjectFlagProperty<ValueChanged<int>>.has(
          'onSelectQuestion',
          onSelectQuestion,
        ),
      );
  }
}
