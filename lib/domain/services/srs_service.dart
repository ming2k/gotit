import '../../data/models/srs_state.dart';

class SrsService {
  static const double minEase = 1.3;
  static const double maxEase = 2.5;
  static const double againEaseDelta = 0.2;
  static const double hardEaseDelta = 0.15;
  static const double easyEaseDelta = 0.15;
  static const double hardIntervalMultiplier = 1.2;
  static const double easyIntervalMultiplier = 1.3;

  static const int firstIntervalAgain = 1;
  static const int firstIntervalGood = 1;
  static const int firstIntervalEasy = 4;
  static const int secondIntervalGood = 6;

  static const int minuteMs = 60000;
  static const int dayMs = 86400000;
  static const int maxIntervalDays = 36500;

  static const int daysPerMonth = 30;
  static const int daysPerYear = 365;

  static SrsState review(SrsState state, SrsRating rating, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    switch (rating) {
      case SrsRating.again:
        return _handleAgain(state, now);
      case SrsRating.hard:
        return _handleHard(state, now);
      case SrsRating.good:
        return _handleGood(state, now);
      case SrsRating.easy:
        return _handleEasy(state, now);
    }
  }

  static SrsState _handleAgain(SrsState state, int now) {
    final newEase = (state.easeFactor - againEaseDelta).clamp(minEase, maxEase);
    return state.copyWith(
      intervalDays: firstIntervalAgain,
      easeFactor: newEase,
      repetitions: 0,
      lapses: state.lapses + 1,
      reviewState: SrsReviewState.relearning,
      dueDate: now + minuteMs,
      lastReviewed: now,
    );
  }

  static SrsState _handleHard(SrsState state, int now) {
    final newEase = (state.easeFactor - hardEaseDelta).clamp(minEase, maxEase);
    final newInterval = (state.intervalDays * hardIntervalMultiplier)
        .toInt()
        .clamp(1, maxIntervalDays);

    return state.copyWith(
      intervalDays: newInterval,
      easeFactor: newEase,
      repetitions: state.repetitions + 1,
      reviewState: SrsReviewState.review,
      dueDate: now + newInterval * dayMs,
      lastReviewed: now,
    );
  }

  static SrsState _handleGood(SrsState state, int now) {
    final int newInterval;
    switch (state.repetitions) {
      case 0:
        newInterval = firstIntervalGood;
        break;
      case 1:
        newInterval = secondIntervalGood;
        break;
      default:
        newInterval = (state.intervalDays * state.easeFactor).toInt().clamp(
          1,
          maxIntervalDays,
        );
    }

    return state.copyWith(
      intervalDays: newInterval,
      easeFactor: state.easeFactor.clamp(minEase, maxEase),
      repetitions: state.repetitions + 1,
      reviewState: SrsReviewState.review,
      dueDate: now + newInterval * dayMs,
      lastReviewed: now,
    );
  }

  static SrsState _handleEasy(SrsState state, int now) {
    final newEase = (state.easeFactor + easyEaseDelta).clamp(minEase, maxEase);
    final int newInterval;
    if (state.repetitions == 0) {
      newInterval = firstIntervalEasy;
    } else {
      newInterval =
          (state.intervalDays * state.easeFactor * easyIntervalMultiplier)
              .toInt()
              .clamp(1, maxIntervalDays);
    }

    return state.copyWith(
      intervalDays: newInterval,
      easeFactor: newEase,
      repetitions: state.repetitions + 1,
      reviewState: SrsReviewState.review,
      dueDate: now + newInterval * dayMs,
      lastReviewed: now,
    );
  }

  static String intervalLabel(SrsState state, SrsRating rating, {int? nowMs}) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final scheduled = review(state, rating, nowMs: now);
    final dueDate = scheduled.dueDate;
    if (dueDate == null) return '-';

    final dueInDays = (dueDate - now) ~/ dayMs;
    if (dueInDays < 1) {
      return '< 1 day';
    } else if (dueInDays == 1) {
      return '1 day';
    } else if (dueInDays < daysPerMonth) {
      return '$dueInDays days';
    } else if (dueInDays < daysPerYear) {
      return '${dueInDays ~/ daysPerMonth} months';
    } else {
      return '${dueInDays ~/ daysPerYear} years';
    }
  }
}
