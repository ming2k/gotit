import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/practice_progress.dart';
import '../../data/models/practice_scope.dart';
import '../../l10n/l10n.dart';

IconData roundIcon(PracticeScope scope) => switch (scope) {
  BookScope() => AppIcons.overview,
  ChapterScope() => AppIcons.chapters,
  ReviewScope(set: ReviewSet.mistakes) => AppIcons.reviewMistakes,
  ReviewScope(set: ReviewSet.starred) => AppIcons.starred,
  QuestionIdsScope() => AppIcons.questions,
};

Color roundColor(BuildContext context, PracticeScope scope) {
  final scheme = Theme.of(context).colorScheme;
  final dark = scheme.brightness == Brightness.dark;
  return switch (scope) {
    ReviewScope(set: ReviewSet.mistakes) =>
      dark ? const Color(0xFFFF9773) : const Color(0xFFAC410F),
    ReviewScope(set: ReviewSet.starred) =>
      dark ? const Color(0xFFF4C448) : const Color(0xFF906300),
    ChapterScope() => dark ? const Color(0xFF72D5AD) : const Color(0xFF007B5A),
    _ => scheme.primary,
  };
}

/// The main action opens a round. Preview is a separate target because its
/// live question set may differ from the saved round's paper.
class RoundTile extends StatelessWidget {
  const RoundTile({
    super.key,
    required this.label,
    required this.progress,
    required this.total,
    required this.icon,
    required this.color,
    required this.onTap,
    this.previewKey,
    this.onPreview,
    this.previewLabel,
    this.actionLabel,
    this.showAccuracy = true,
    this.showProgress = true,
  });

  final String label;
  final PracticeProgress progress;
  final int total;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final Key? previewKey;
  final VoidCallback? onPreview;
  final String? previewLabel;
  final String? actionLabel;
  final bool showAccuracy;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = onTap == null ? scheme.onSurfaceVariant : color;
    final accuracy = progress.accuracy;
    final summary = !showProgress || total == 0
        ? context.l10n.questionCount(total)
        : showAccuracy && accuracy != null
        ? '${progress.studiedCount} / $total · ${context.l10n.roundAccuracy(accuracy)}'
        : context.l10n.roundCompletedCount(progress.studiedCount, total);
    final practice = Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppShapes.control,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: AppShapes.control,
                ),
                child: Icon(icon, color: accent, size: AppIconSize.feedback),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: onTap == null ? scheme.onSurfaceVariant : null,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (showProgress && total > 0) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        minHeight: 5,
                        borderRadius: AppShapes.control,
                        backgroundColor: scheme.surfaceContainerHighest,
                        value: (progress.studiedCount / total).clamp(0.0, 1.0),
                        color: accent,
                      ),
                    ],
                    if (onTap != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(AppIcons.start, size: 18, color: scheme.primary),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              actionLabel ?? context.l10n.roundContinue,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (previewKey == null && onPreview == null) return practice;
    final preview = TextButton.icon(
      key: previewKey,
      onPressed: onPreview,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        backgroundColor: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: AppShapes.control),
      ),
      icon: const Icon(AppIcons.preview, size: 18),
      label: Text(
        context.l10n.preview,
        semanticsLabel: context.l10n.roundPreviewScope(previewLabel ?? label),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        if (constraints.maxWidth < 104 + 180 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [practice, preview],
          );
        }
        return Row(
          children: [
            Expanded(child: practice),
            const SizedBox(width: 4),
            preview,
          ],
        );
      },
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('total', total))
      ..add(IntProperty('studied', progress.studiedCount))
      ..add(
        FlagProperty('showProgress', value: showProgress, ifTrue: 'progress'),
      )
      ..add(
        FlagProperty('showAccuracy', value: showAccuracy, ifTrue: 'accuracy'),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap))
      ..add(ObjectFlagProperty<VoidCallback>.has('onPreview', onPreview));
  }
}
