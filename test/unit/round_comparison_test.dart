import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/practice_progress.dart';
import 'package:gotit/data/models/practice_round.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/round_comparison.dart';
import 'package:gotit/data/models/user_answer.dart';

void main() {
  RoundPaper paper(
    int number,
    Map<int, bool?> grades, {
    bool completed = true,
    bool legacy = false,
    PracticeScope scope = const BookScope(),
  }) {
    return RoundPaper(
      round: PracticeRound(
        id: number,
        bookId: 1,
        scope: scope,
        number: number,
        currentIndex: 0,
        totalQuestions: grades.length,
        startedAt: number,
        lastActiveAt: number,
        isActive: !completed,
        isCompleted: completed,
        isLegacy: legacy,
        progress: PracticeProgress.empty,
      ),
      questionIds: grades.keys.toList(),
      drafts: const {},
      previous: const {},
      answers: {
        for (final e in grades.entries)
          e.key: UserAnswer(
            questionId: e.key,
            bookId: 1,
            isCorrect: e.value,
            answeredAt: number,
          ),
      },
    );
  }

  test(
    'compare by question identity across ordering and skip ungraded reveals',
    () {
      final old = paper(1, {1: true, 2: false, 3: null, 4: true, 5: false});
      final next = paper(2, {2: false, 4: false, 5: true, 1: true, 3: null});
      final result = RoundComparison.between(old, next)!;
      expect(result.bothCorrect, [1]);
      expect(result.bothWrong, [2]);
      expect(result.regressed, [4]);
      expect(result.corrected, [5]);
    },
  );
  test('a completed saved paper is a valid comparison baseline', () {
    final result = RoundComparison.between(
      paper(1, {1: false, 2: true}, legacy: true),
      paper(2, {1: true, 2: false}),
    );
    expect(result!.corrected, [1]);
    expect(result.regressed, [2]);
  });
  test(
    'equal counts do not justify comparing unrelated or partial attempts',
    () {
      final old = paper(1, {1: true, 2: false});
      for (final next in [
        paper(2, {2: true, 3: false}),
        paper(2, {1: true, 2: false}, completed: false),
        paper(2, {1: true, 2: null}),
        paper(2, {2: true}),
        paper(2, {1: true, 2: false}, scope: const ChapterScope('x')),
        old,
      ]) {
        expect(RoundComparison.between(old, next), isNull);
      }
      expect(
        RoundComparison.between(paper(1, {1: null}), paper(2, {1: null})),
        isNull,
      );
    },
  );
}
