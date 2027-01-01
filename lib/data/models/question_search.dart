import 'package:ezp/ezp.dart';

import 'question.dart';

/// Parts of a question that can participate in keyword search.
enum QuestionSearchField {
  /// Question stem (`content`), flashcard front (`front`), and parent reading
  /// passage (`parentContent`).
  stem,

  /// Choice text (`choices[].content`), excluding raw JSON structure and keys.
  choices,

  /// Explanation (`explanation`) and flashcard back (`back`).
  explanation;

  /// Default search scope: stems and choices enabled, explanations off to keep
  /// signal-to-noise high and avoid spoilers on unanswered questions.
  static const Set<QuestionSearchField> defaults = {stem, choices};
}

/// Toggles [field] in [current] while guaranteeing at least one field remains
/// selected.
Set<QuestionSearchField> toggleQuestionSearchField(
  Set<QuestionSearchField> current,
  QuestionSearchField field,
) {
  if (current.contains(field)) {
    if (current.length <= 1) return current;
    return Set.unmodifiable({
      for (final item in current)
        if (item != field) item,
    });
  }
  return Set.unmodifiable({...current, field});
}

/// A matched question together with which enabled search fields matched.
class QuestionSearchHit {
  final Question question;
  final Set<QuestionSearchField> matchedFields;

  const QuestionSearchHit({
    required this.question,
    required this.matchedFields,
  });
}

/// Results of a scoped keyword search.
class QuestionSearchResult {
  final List<QuestionSearchHit> hits;
  final bool hasMore;

  const QuestionSearchResult({required this.hits, this.hasMore = false});

  static const empty = QuestionSearchResult(hits: []);
}

/// Splits [query] into deduplicated, whitespace-separated search terms.
List<String> tokenizeSearchQuery(String query, {int maxTerms = 12}) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return const [];
  final seen = <String>{};
  final terms = <String>[];
  for (final raw in trimmed.split(RegExp(r'\s+'))) {
    if (raw.isEmpty) continue;
    final lower = raw.toLowerCase();
    if (seen.add(lower)) {
      terms.add(raw);
      if (terms.length >= maxTerms) break;
    }
  }
  return List.unmodifiable(terms);
}

/// Evaluates whether [question] satisfies all [terms] within [scope].
///
/// Every term must appear in at least one field enabled by [scope]. Returns
/// the subset of [scope] that matched at least one term, or `null` when
/// [question] does not match.
Set<QuestionSearchField>? matchQuestionFields(
  Question question,
  List<String> terms,
  Set<QuestionSearchField> scope,
) {
  if (terms.isEmpty || scope.isEmpty) return null;

  final fieldTexts = <QuestionSearchField, List<String>>{};
  if (scope.contains(QuestionSearchField.stem)) {
    fieldTexts[QuestionSearchField.stem] = _stemTexts(question);
  }
  if (scope.contains(QuestionSearchField.choices)) {
    fieldTexts[QuestionSearchField.choices] = [
      for (final c in question.choices) c.content.toLowerCase(),
    ];
  }
  if (scope.contains(QuestionSearchField.explanation)) {
    fieldTexts[QuestionSearchField.explanation] = _explanationTexts(question);
  }

  final matched = <QuestionSearchField>{};
  for (final term in terms) {
    final lower = term.toLowerCase();
    var termMatched = false;
    for (final entry in fieldTexts.entries) {
      if (entry.value.any((text) => text.contains(lower))) {
        matched.add(entry.key);
        termMatched = true;
      }
    }
    if (!termMatched) return null;
  }
  return matched.isEmpty ? null : Set.unmodifiable(matched);
}

/// Extracts a compact contextual snippet when a match occurred outside the
/// question's primary title (e.g. inside choices, explanation, or a parent
/// reading passage).
String? extractMatchSnippet(
  Question question,
  List<String> terms,
  Set<QuestionSearchField> matchedFields,
) {
  if (terms.isEmpty || matchedFields.isEmpty) return null;
  final primaryTitle =
      (question.questionType == QuestionType.flashcard
              ? question.displayFront
              : question.displayStem)
          .toLowerCase();
  final missingFromTitle = [
    for (final term in terms)
      if (!primaryTitle.contains(term.toLowerCase())) term,
  ];
  final preferred = missingFromTitle.isNotEmpty ? missingFromTitle : terms;

  if (matchedFields.contains(QuestionSearchField.choices)) {
    final match = _firstMatchingText(
      [for (final c in question.choices) c.content],
      preferred,
      fallbackTerms: terms,
    );
    if (match != null) return _windowAround(match.$1, match.$2);
  }

  if (matchedFields.contains(QuestionSearchField.explanation)) {
    final sources = question.questionType == QuestionType.flashcard
        ? [question.displayBack]
        : [question.explanation];
    final match = _firstMatchingText(sources, preferred, fallbackTerms: terms);
    if (match != null) return _windowAround(match.$1, match.$2);
  }

  if (question.questionType != QuestionType.flashcard &&
      missingFromTitle.isNotEmpty) {
    final passage = question.displayPassage;
    if (passage != null && passage.isNotEmpty) {
      final match = _firstMatchingText([passage], missingFromTitle);
      if (match != null) return _windowAround(match.$1, match.$2);
    }
  }

  return null;
}

List<String> _stemTexts(Question question) {
  if (question.questionType == QuestionType.flashcard) {
    return [question.displayFront.toLowerCase()];
  }
  final passage = question.displayPassage;
  return [
    question.displayStem.toLowerCase(),
    if (passage != null && passage.isNotEmpty) passage.toLowerCase(),
  ];
}

List<String> _explanationTexts(Question question) {
  if (question.questionType == QuestionType.flashcard) {
    return [question.displayBack.toLowerCase()];
  }
  return [question.explanation.toLowerCase()];
}

(String, String)? _firstMatchingText(
  List<String> texts,
  List<String> primaryTerms, {
  List<String> fallbackTerms = const [],
}) {
  for (final term in primaryTerms) {
    final lower = term.toLowerCase();
    for (final text in texts) {
      if (text.toLowerCase().contains(lower)) return (text, term);
    }
  }
  for (final term in fallbackTerms) {
    final lower = term.toLowerCase();
    for (final text in texts) {
      if (text.toLowerCase().contains(lower)) return (text, term);
    }
  }
  return null;
}

String _windowAround(String raw, String term, {int radius = 36}) {
  final compact = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.isEmpty) return '';
  final index = compact.toLowerCase().indexOf(term.toLowerCase());
  if (index < 0) return compact;
  var start = (index - radius).clamp(0, compact.length);
  var end = (index + term.length + radius).clamp(0, compact.length);
  start = _safeBoundary(compact, start, backward: true);
  end = _safeBoundary(compact, end, backward: false);
  final prefix = start > 0 ? '…' : '';
  final suffix = end < compact.length ? '…' : '';
  return '$prefix${compact.substring(start, end).trim()}$suffix';
}

int _safeBoundary(String text, int index, {required bool backward}) {
  if (index <= 0 || index >= text.length) return index;
  final unit = text.codeUnitAt(index);
  // Avoid splitting a UTF-16 surrogate pair.
  if (unit >= 0xDC00 && unit <= 0xDFFF) {
    return backward ? index - 1 : index + 1;
  }
  return index;
}
