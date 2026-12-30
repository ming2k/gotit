import 'question.dart';

/// Progress counts every studied item once. Only graded answers have accuracy.
/// The library reads aggregate counts from SQLite. A round uses the same
/// definitions for the latest submissions made during that round.
final class PracticeProgress {
  const PracticeProgress({
    required this.studiedCount,
    required this.gradedCount,
    required this.correctCount,
    this.lastAnsweredAt = 0,
  }) : assert(studiedCount >= gradedCount),
       assert(gradedCount >= correctCount),
       assert(correctCount >= 0);

  static const empty = PracticeProgress(
    studiedCount: 0,
    gradedCount: 0,
    correctCount: 0,
  );

  factory PracticeProgress.fromStatuses(Iterable<QuestionStatus> statuses) {
    var correct = 0;
    var wrong = 0;
    var viewed = 0;
    for (final status in statuses) {
      switch (status) {
        case QuestionStatus.correct:
          correct++;
        case QuestionStatus.wrong:
          wrong++;
        case QuestionStatus.viewed:
          viewed++;
        case QuestionStatus.unanswered:
          break;
      }
    }
    return PracticeProgress(
      studiedCount: correct + wrong + viewed,
      gradedCount: correct + wrong,
      correctCount: correct,
    );
  }

  final int studiedCount;
  final int gradedCount;
  final int correctCount;
  final int lastAnsweredAt;

  int get viewedCount => studiedCount - gradedCount;
  int get wrongCount => gradedCount - correctCount;
  int? get accuracy =>
      gradedCount == 0 ? null : (correctCount / gradedCount * 100).round();

  PracticeProgress operator +(PracticeProgress other) => PracticeProgress(
    studiedCount: studiedCount + other.studiedCount,
    gradedCount: gradedCount + other.gradedCount,
    correctCount: correctCount + other.correctCount,
    lastAnsweredAt: lastAnsweredAt >= other.lastAnsweredAt
        ? lastAnsweredAt
        : other.lastAnsweredAt,
  );
}
