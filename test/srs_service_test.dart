import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/srs_state.dart';
import 'package:gotit/domain/services/srs_service.dart';

void main() {
  group('SrsService SM-2 Algorithm Tests', () {
    test('New card rating good moves to review with 1 day interval', () {
      final initial = SrsState(questionId: 1, bookId: 1);
      final reviewed = SrsService.review(
        initial,
        SrsRating.good,
        nowMs: 1000000,
      );

      expect(reviewed.repetitions, 1);
      expect(reviewed.intervalDays, 1);
      expect(reviewed.reviewState, SrsReviewState.review);
      expect(reviewed.dueDate, 1000000 + 1 * SrsService.dayMs);
    });

    test('Second good rating gives 6 days interval', () {
      final state1 = SrsState(
        questionId: 1,
        bookId: 1,
        repetitions: 1,
        intervalDays: 1,
        easeFactor: 2.5,
      );
      final reviewed = SrsService.review(
        state1,
        SrsRating.good,
        nowMs: 1000000,
      );

      expect(reviewed.repetitions, 2);
      expect(reviewed.intervalDays, 6);
      expect(reviewed.dueDate, 1000000 + 6 * SrsService.dayMs);
    });

    test('Third good rating multiplies by ease factor', () {
      final state2 = SrsState(
        questionId: 1,
        bookId: 1,
        repetitions: 2,
        intervalDays: 6,
        easeFactor: 2.5,
      );
      final reviewed = SrsService.review(
        state2,
        SrsRating.good,
        nowMs: 1000000,
      );

      expect(reviewed.repetitions, 3);
      expect(reviewed.intervalDays, 15); // (6 * 2.5).toInt()
    });

    test('Rating again resets repetitions and increases lapses', () {
      final state = SrsState(
        questionId: 1,
        bookId: 1,
        repetitions: 3,
        intervalDays: 15,
        easeFactor: 2.5,
        lapses: 0,
      );
      final reviewed = SrsService.review(
        state,
        SrsRating.again,
        nowMs: 1000000,
      );

      expect(reviewed.repetitions, 0);
      expect(reviewed.lapses, 1);
      expect(reviewed.intervalDays, 1);
      expect(reviewed.reviewState, SrsReviewState.relearning);
      expect(reviewed.easeFactor, 2.3); // 2.5 - 0.2
      expect(reviewed.dueDate, 1000000 + SrsService.minuteMs);
    });

    test('Ease factor clamps between 1.3 and 2.5', () {
      final lowEaseState = SrsState(questionId: 1, bookId: 1, easeFactor: 1.35);
      final reviewedAgain = SrsService.review(lowEaseState, SrsRating.again);
      expect(reviewedAgain.easeFactor, 1.3);

      final highEaseState = SrsState(
        questionId: 1,
        bookId: 1,
        easeFactor: 2.45,
      );
      final reviewedEasy = SrsService.review(highEaseState, SrsRating.easy);
      expect(reviewedEasy.easeFactor, 2.5);
    });

    test('Interval label formats human-readable intervals correctly', () {
      final state = SrsState(questionId: 1, bookId: 1);
      expect(
        SrsService.intervalLabel(state, SrsRating.again, nowMs: 1000),
        '< 1 day',
      );
      expect(
        SrsService.intervalLabel(state, SrsRating.good, nowMs: 1000),
        '1 day',
      );
      expect(
        SrsService.intervalLabel(state, SrsRating.easy, nowMs: 1000),
        '4 days',
      );
    });
  });
}
