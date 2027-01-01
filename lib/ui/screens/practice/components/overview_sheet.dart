import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../data/models/practice_progress.dart';
import '../../../../data/models/question.dart';
import '../../../../l10n/l10n.dart';

enum OverviewAction { retry, finish }

class OverviewSheet extends StatefulWidget {
  final List<({QuestionStatus status, bool starred})> items;
  final int currentIndex;
  final ValueChanged<int> onSelectQuestion;
  final PracticeProgress? completedRound;
  final ({int corrected, int regressed, int? before})? changes;

  const OverviewSheet({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelectQuestion,
    this.completedRound,
    this.changes,
  });

  @override
  State<OverviewSheet> createState() => _OverviewSheetState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('totalQuestions', items.length))
      ..add(IntProperty('currentIndex', currentIndex))
      ..add(IntProperty('roundCount', completedRound?.studiedCount))
      ..add(IntProperty('correctedCount', changes?.corrected))
      ..add(IntProperty('regressionCount', changes?.regressed))
      ..add(
        FlagProperty(
          'hasParentScore',
          value: changes?.before != null,
          ifTrue: 'compared',
        ),
      )
      ..add(
        ObjectFlagProperty<ValueChanged<int>>.has(
          'onSelectQuestion',
          onSelectQuestion,
        ),
      );
  }
}

class _OverviewSheetState extends State<OverviewSheet> {
  static const _gridPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  bool _positioned = false;

  void _select(int index) {
    widget.onSelectQuestion(index);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final strings = context.l10n;
    final items = widget.items;
    final progress = PracticeProgress.fromStatuses(items.map((e) => e.status));
    final starredCount = items.where((e) => e.starred).length;
    final percent = items.isEmpty
        ? 0
        : (100 * progress.studiedCount / items.length).round();
    final accuracy = progress.accuracy;
    final compact = MediaQuery.textScalerOf(context).scale(14) > 18;
    final header = Material(
      color:
          theme.bottomSheetTheme.modalBackgroundColor ??
          theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    compact
                        ? strings.overview
                        : strings.questionOverview(items.length),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  key: AppKeys.overviewCloseButton,
                  icon: const Icon(AppIcons.close),
                  tooltip: strings.close,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(child: _metric(strings.overviewProgress, '$percent%')),
                const SizedBox(width: 16),
                Expanded(
                  child: _metric(
                    strings.accuracy,
                    accuracy == null ? '—' : '$accuracy%',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _legend([
              _legendItem(
                AppIcons.check,
                AppColors.successColor,
                strings.correctCount,
                progress.correctCount,
                compact,
              ),
              _legendItem(
                AppIcons.close,
                AppColors.errorColor,
                strings.wrongCount,
                progress.wrongCount,
                compact,
              ),
              if (progress.viewedCount > 0)
                _legendItem(
                  AppIcons.preview,
                  theme.colorScheme.primary,
                  strings.viewedCount,
                  progress.viewedCount,
                  compact,
                ),
              _legendItem(
                AppIcons.unselected,
                theme.colorScheme.outline,
                strings.pendingCount,
                items.length - progress.studiedCount,
                compact,
              ),
              _legendItem(
                AppIcons.starred,
                AppColors.warningColor,
                strings.starredCount,
                starredCount,
                compact,
              ),
            ]),
            const SizedBox(height: 8),
            const Divider(height: 1),
          ],
        ),
      ),
    );

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, controller) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: CustomScrollView(
          controller: controller,
          slivers: [
            if (widget.completedRound case final round?)
              SliverToBoxAdapter(child: _summary(context, round)),
            PinnedHeaderSliver(child: header),
            SliverSafeArea(
              top: false,
              sliver: SliverPadding(
                padding: _gridPadding,
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    const spacing = 8.0;
                    final columns =
                        ((constraints.crossAxisExtent + spacing) ~/
                                (kMinInteractiveDimension + spacing))
                            .clamp(1, 10);
                    final delegate = SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                    );
                    // Position once so manual scrolling survives sheet resizes.
                    if (!_positioned &&
                        widget.completedRound == null &&
                        items.isNotEmpty) {
                      _positioned = true;
                      final cell = delegate
                          .getLayout(constraints)
                          .getGeometryForChildIndex(widget.currentIndex);
                      final headerHeight =
                          constraints.precedingScrollExtent - _gridPadding.top;
                      final viewport =
                          constraints.viewportMainAxisExtent - headerHeight;
                      final target =
                          _gridPadding.top +
                          cell.scrollOffset -
                          (viewport - cell.mainAxisExtent) / 2;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted || !controller.hasClients) return;
                        controller.jumpTo(
                          target.clamp(
                            0.0,
                            controller.position.maxScrollExtent,
                          ),
                        );
                      });
                    }
                    return SliverGrid.builder(
                      gridDelegate: delegate,
                      itemCount: items.length,
                      itemBuilder: _cell,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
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
          if ((widget.changes?.before, round.accuracy) case (
            final before?,
            final after?,
          ))
            Text(strings.practiceScoreChange(before, after)),
          if (widget.changes case final changes?)
            Text(strings.practiceChanges(changes.corrected, changes.regressed)),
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
    final item = widget.items[index];
    final current = index == widget.currentIndex;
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
      strings.questionOf(index + 1, widget.items.length),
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
        onTap: () => _select(index),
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
                    Icon(icon, size: AppIconSize.caption, color: color),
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

  Widget _metric(String label, String value) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _legend(List<Widget> entries) {
    return Column(
      spacing: 6,
      children: [
        for (var i = 0; i < entries.length; i += 2)
          Row(
            children: [
              Expanded(child: entries[i]),
              const SizedBox(width: 16),
              Expanded(
                child: i + 1 < entries.length
                    ? entries[i + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ],
    );
  }

  Widget _legendItem(
    IconData icon,
    Color color,
    String Function(int) label,
    int count,
    bool compact,
  ) {
    final item = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppIconSize.caption, color: color),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            compact ? '$count' : label(count),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
    return compact ? Tooltip(message: label(count), child: item) : item;
  }
}
