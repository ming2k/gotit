import 'package:flutter/foundation.dart';

/// A derived set of questions worth going over again.
///
/// Membership is owned by `ReviewRepository`; see ADR-0018.
enum ReviewSet {
  /// Questions whose latest graded answer is wrong.
  mistakes,

  /// Questions the learner starred.
  starred,
}

/// Which questions a practice run covers.
///
/// Every round can resume its saved paper. Only book and chapter practice
/// allow switching to another chapter from inside the practice view.
sealed class PracticeScope {
  const PracticeScope();

  /// The scope a stored session represents: `null` is the whole book.
  static PracticeScope forNode(String? nodeId) =>
      nodeId == null || nodeId.isEmpty
      ? const BookScope()
      : ChapterScope(nodeId);

  /// Chapter persisted on the session, or `null` for the whole book.
  String? get nodeId => null;

  bool get supportsChapterPicker => true;
}

final class BookScope extends PracticeScope {
  const BookScope();

  @override
  bool operator ==(Object other) => other is BookScope;

  @override
  int get hashCode => (BookScope).hashCode;

  @override
  String toString() => 'BookScope()';
}

final class ChapterScope extends PracticeScope {
  @override
  final String nodeId;

  const ChapterScope(this.nodeId);

  @override
  bool operator ==(Object other) =>
      other is ChapterScope && other.nodeId == nodeId;

  @override
  int get hashCode => Object.hash(ChapterScope, nodeId);

  @override
  String toString() => 'ChapterScope($nodeId)';
}

final class ReviewScope extends PracticeScope {
  final ReviewSet set;

  const ReviewScope(this.set);

  @override
  bool get supportsChapterPicker => false;

  @override
  bool operator ==(Object other) => other is ReviewScope && other.set == set;

  @override
  int get hashCode => Object.hash(ReviewScope, set);

  @override
  String toString() => 'ReviewScope(${set.name})';
}

/// An explicit list of question IDs, e.g. the wrong answers from one specific
/// simulated test (ADR-0018).
final class QuestionIdsScope extends PracticeScope {
  final List<int> questionIds;

  const QuestionIdsScope(this.questionIds);

  @override
  bool get supportsChapterPicker => false;

  @override
  bool operator ==(Object other) =>
      other is QuestionIdsScope && listEquals(other.questionIds, questionIds);

  @override
  int get hashCode =>
      Object.hash(QuestionIdsScope, Object.hashAll(questionIds));

  @override
  String toString() => 'QuestionIdsScope(${questionIds.length} questions)';
}
