import 'package:ezp/ezp.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_keys.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../data/models/question_search.dart';
import '../../data/models/user_answer.dart';
import '../../l10n/l10n.dart';
import 'app_card.dart';

/// Localized label for a [QuestionSearchField].
String searchFieldLabel(BuildContext context, QuestionSearchField field) {
  final l10n = context.l10n;
  return switch (field) {
    QuestionSearchField.stem => l10n.searchScopeStem,
    QuestionSearchField.choices => l10n.searchScopeChoices,
    QuestionSearchField.explanation => l10n.searchScopeExplanation,
  };
}

/// Builds a [TextSpan] that highlights every case-insensitive match of [terms]
/// inside [text].
TextSpan buildHighlightedTextSpan({
  required String text,
  required List<String> terms,
  TextStyle? baseStyle,
  TextStyle? highlightStyle,
}) {
  if (text.isEmpty || terms.isEmpty) {
    return TextSpan(text: text, style: baseStyle);
  }
  // Sort longest first so overlapping prefixes highlight the fuller token.
  final sorted = [
    for (final term in terms)
      if (term.isNotEmpty) term,
  ]..sort((a, b) => b.length.compareTo(a.length));
  if (sorted.isEmpty) {
    return TextSpan(text: text, style: baseStyle);
  }
  final pattern = RegExp(
    sorted.map(RegExp.escape).join('|'),
    caseSensitive: false,
  );
  final spans = <InlineSpan>[];
  var cursor = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start)));
    }
    spans.add(
      TextSpan(
        text: text.substring(match.start, match.end),
        style: highlightStyle,
      ),
    );
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor)));
  }
  return TextSpan(style: baseStyle, children: spans);
}

/// Compact multi-select filter chips choosing which question fields participate
/// in keyword search.
class QuestionSearchScopeBar extends StatelessWidget {
  final Set<QuestionSearchField> selectedFields;
  final ValueChanged<QuestionSearchField> onToggle;
  final EdgeInsetsGeometry padding;

  const QuestionSearchScopeBar({
    super.key,
    required this.selectedFields,
    required this.onToggle,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final field in QuestionSearchField.values)
              _buildChip(context, theme, field),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(
    BuildContext context,
    ThemeData theme,
    QuestionSearchField field,
  ) {
    final selected = selectedFields.contains(field);
    return FilterChip(
      key: AppKeys.questionSearchScope(field.name),
      label: Text(searchFieldLabel(context, field)),
      selected: selected,
      showCheckmark: true,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      selectedColor: theme.colorScheme.primaryContainer,
      backgroundColor: theme.colorScheme.surface,
      checkmarkColor: theme.colorScheme.onPrimaryContainer,
      side: BorderSide(
        color: selected ? Colors.transparent : theme.colorScheme.outlineVariant,
      ),
      labelStyle: theme.textTheme.labelLarge?.copyWith(
        color: selected
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurfaceVariant,
      ),
      onSelected: (_) => onToggle(field),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(
        IterableProperty<String>(
          'selectedFields',
          selectedFields.map((f) => f.name),
        ),
      )
      ..add(
        DiagnosticsProperty<EdgeInsetsGeometry>(
          'padding',
          padding,
          defaultValue: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        ),
      )
      ..add(
        ObjectFlagProperty<ValueChanged<QuestionSearchField>>.has(
          'onToggle',
          onToggle,
        ),
      );
  }
}

/// Shared search result card used across Book Detail and Practice Search.
class QuestionSearchResultTile extends StatelessWidget {
  final QuestionSearchHit hit;
  final List<String> terms;
  final UserAnswer? answer;
  final String? chapterTitle;

  /// Optional 1-based position within the active practice queue.
  final int? queuePosition;
  final Key? tileKey;
  final VoidCallback onTap;

  const QuestionSearchResultTile({
    super.key,
    required this.hit,
    required this.terms,
    this.answer,
    this.chapterTitle,
    this.queuePosition,
    this.tileKey,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = hit.question;
    final rawPreview = question.questionType == QuestionType.flashcard
        ? question.displayFront
        : question.displayStem;
    final previewText = rawPreview.replaceAll(RegExp(r'\s+'), ' ').trim();
    final (icon, iconColor) = switch (answer) {
      null => (AppIcons.questions, theme.colorScheme.onSurfaceVariant),
      UserAnswer(isCorrect: true) => (AppIcons.correct, AppColors.successColor),
      UserAnswer(isCorrect: false) => (
        AppIcons.incorrect,
        AppColors.errorColor,
      ),
      UserAnswer(isCorrect: null) => (
        AppIcons.preview,
        theme.colorScheme.primary,
      ),
    };

    final highlightStyle = TextStyle(
      backgroundColor: theme.colorScheme.primaryContainer,
      color: theme.colorScheme.onPrimaryContainer,
      fontWeight: FontWeight.w600,
    );

    final nonStemFields = [
      for (final field in QuestionSearchField.values)
        if (field != QuestionSearchField.stem &&
            hit.matchedFields.contains(field))
          searchFieldLabel(context, field),
    ];
    final snippet = extractMatchSnippet(question, terms, hit.matchedFields);
    final hasMeta =
        queuePosition != null ||
        (chapterTitle != null && chapterTitle!.isNotEmpty) ||
        nonStemFields.isNotEmpty;
    final hasSubtitle = hasMeta || (snippet != null && snippet.isNotEmpty);

    return AppCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      child: ListTile(
        key: tileKey,
        leading: Icon(icon, color: iconColor, size: AppIconSize.list),
        title: Text.rich(
          buildHighlightedTextSpan(
            text: previewText,
            terms: terms,
            baseStyle: theme.textTheme.bodyLarge,
            highlightStyle: highlightStyle,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: !hasSubtitle
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasMeta)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (queuePosition case final pos?)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '#$pos',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (chapterTitle case final title?
                              when title.isNotEmpty)
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          if (nonStemFields.isNotEmpty)
                            Text(
                              context.l10n.searchMatchedIn(
                                nonStemFields.join(' · '),
                              ),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    if (snippet != null && snippet.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: hasMeta ? 4 : 0),
                        child: Text.rich(
                          buildHighlightedTextSpan(
                            text: snippet,
                            terms: terms,
                            baseStyle: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            highlightStyle: highlightStyle,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
        trailing: const Icon(AppIcons.next, size: AppIconSize.list),
        onTap: onTap,
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', hit.question.id))
      ..add(
        IterableProperty<String>(
          'matchedFields',
          hit.matchedFields.map((f) => f.name),
        ),
      )
      ..add(IntProperty('queuePosition', queuePosition, defaultValue: null))
      ..add(
        FlagProperty('hasAnswer', value: answer != null, ifTrue: 'answered'),
      )
      ..add(
        FlagProperty(
          'hasChapterTitle',
          value: chapterTitle != null && chapterTitle!.isNotEmpty,
          ifTrue: 'has chapter',
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}
