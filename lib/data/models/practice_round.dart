import 'practice_progress.dart';
import 'practice_scope.dart';
import 'user_answer.dart';

enum SelectedOrigin { search, testMistakes, retry, selected }

/// A lightweight summary. Selected papers expose their ordered IDs in
/// [RoundPaper] only, so listing a library never fetches every question.
final class PracticeRound {
  const PracticeRound({
    required this.id,
    required this.bookId,
    required this.scope,
    required this.number,
    required this.currentIndex,
    required this.totalQuestions,
    required this.startedAt,
    required this.lastActiveAt,
    required this.isActive,
    required this.isCompleted,
    required this.progress,
    this.parentRoundId,
    this.selectedOrigin,
    this.chapterTitle,
    this.endedAt,
    this.isLegacy = false,
  });

  final int id;
  final int bookId;
  final PracticeScope scope;

  /// One-based ordinal within the question bank, scope and selection source.
  final int number;
  final int currentIndex;
  final int totalQuestions;
  final int startedAt;
  final int lastActiveAt;
  final int? endedAt;
  final int? parentRoundId;
  final SelectedOrigin? selectedOrigin;
  final String? chapterTitle;
  final bool isActive;
  final bool isCompleted;

  /// Internal provenance of a carried-over bookmark. The same progress,
  /// numbering and comparison rules apply to every practice round.
  final bool isLegacy;
  final PracticeProgress progress;

  /// Active mistakes and starred rounds sync untouched items with live review
  /// membership. Explicit repeats of a historical paper stay fixed.
  bool get isLiveReview =>
      isActive && scope is ReviewScope && parentRoundId == null;
}

final class RoundPaper {
  const RoundPaper({
    required this.round,
    required this.questionIds,
    required this.answers,
    required this.previous,
    required this.drafts,
  });

  final PracticeRound round;
  final List<int> questionIds;
  final Map<int, UserAnswer> answers;
  final Map<int, UserAnswer> previous;
  final Map<int, List<String>> drafts;
}

final class AnswerAttempt {
  const AnswerAttempt({required this.answer, this.round});

  final UserAnswer answer;

  /// A null round denotes a saved answer from before round tracking.
  final PracticeRound? round;
}
