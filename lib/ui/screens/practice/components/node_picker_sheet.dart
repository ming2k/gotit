import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/chapter_range.dart';
import '../../../../l10n/l10n.dart';

class NodePickerSheet extends StatelessWidget {
  final List<ChapterRange> chapters;
  final String currentNodeId;
  final ValueChanged<int> onJumpToQuestion;

  const NodePickerSheet({
    super.key,
    required this.chapters,
    required this.currentNodeId,
    required this.onJumpToQuestion,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.3,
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
                color: colors.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.jumpToChapter,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    key: AppKeys.nodePickerCloseButton,
                    tooltip: context.l10n.close,
                    icon: CircleAvatar(
                      radius: 14,
                      backgroundColor: colors.inset,
                      foregroundColor: colors.onSurfaceVariant,
                      child: const Icon(
                        AppIcons.close,
                        size: AppIconSize.inline,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    _list(context, scrollController, constraints.maxWidth),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _list(
    BuildContext context,
    ScrollController controller,
    double width,
  ) {
    // Use one layout for the entire outline, independent of title length or depth.
    final stacked = width < MediaQuery.textScalerOf(context).scale(13) * 20;
    return ListView.separated(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: chapters.length,
      itemBuilder: (context, index) =>
          _tile(context, chapters[index], stacked: stacked, width: width),
      separatorBuilder: (_, index) => chapters[index + 1].node.depth == 0
          ? const Divider(height: 17, thickness: 0.5, indent: 10, endIndent: 10)
          : const SizedBox.shrink(),
    );
  }

  Widget _tile(
    BuildContext context,
    ChapterRange chapter, {
    required bool stacked,
    required double width,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final strings = context.l10n;
    final (:node, :firstIndex, :lastIndex) = chapter;
    final current = node.id == currentNodeId;
    final root = node.depth == 0;
    final indent = 16.0 * node.depth.clamp(0, 4);
    final accent = Color.lerp(colors.primary, colors.onSurface, 0.35)!;
    final title = Text(
      node.displayTitle,
      style: theme.textTheme.bodyLarge?.copyWith(
        fontSize: root ? 16 : 15,
        fontWeight: root
            ? FontWeight.w600
            : current
            ? FontWeight.w500
            : FontWeight.w400,
        color: current ? accent : colors.onSurface,
        letterSpacing: 0,
        height: 1.4,
      ),
    );
    final start = firstIndex + 1;
    final end = lastIndex + 1;
    final numbers = Text(
      strings.chapterNumbers(start == end ? '$start' : '$start–$end'),
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      semanticsLabel: start == end
          ? strings.chapterQuestion(start)
          : strings.chapterQuestionRange(start, end),
      style: theme.textTheme.labelMedium?.copyWith(
        fontSize: 13,
        color: current ? accent : colors.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return ListTile(
      key: AppKeys.nodePickerItem(node.id),
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 0,
      minTileHeight: kMinInteractiveDimension,
      shape: const RoundedRectangleBorder(borderRadius: AppShapes.control),
      selected: current,
      selectedTileColor: colors.primary.withValues(alpha: 0.08),
      title: Stack(
        children: [
          if (!root)
            PositionedDirectional(
              start: 14,
              top: 0,
              bottom: 0,
              width: 1,
              child: ColoredBox(color: colors.outlineVariant),
            ),
          if (current)
            PositionedDirectional(
              start: root ? 1 : 13,
              top: 0,
              bottom: 0,
              child: Center(
                child: Container(
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          Container(
            alignment: AlignmentDirectional.centerStart,
            constraints: const BoxConstraints(
              minHeight: kMinInteractiveDimension,
            ),
            padding: EdgeInsetsDirectional.fromSTEB(10 + indent, 10, 10, 10),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [title, numbers],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      Expanded(child: title),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: width * 0.38),
                        child: numbers,
                      ),
                    ],
                  ),
          ),
        ],
      ),
      onTap: () {
        onJumpToQuestion(firstIndex);
        Navigator.of(context).pop();
      },
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('chapterCount', chapters.length))
      ..add(StringProperty('currentNodeId', currentNodeId))
      ..add(
        ObjectFlagProperty<ValueChanged<int>>.has(
          'onJumpToQuestion',
          onJumpToQuestion,
        ),
      );
  }
}
