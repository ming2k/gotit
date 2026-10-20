enum SrsRating {
  again,
  hard,
  good,
  easy,
}

enum SrsReviewState {
  newCard(0),
  learning(1),
  review(2),
  relearning(3);

  final int value;
  const SrsReviewState(this.value);

  static SrsReviewState fromValue(int val) {
    for (final s in SrsReviewState.values) {
      if (s.value == val) return s;
    }
    return SrsReviewState.newCard;
  }
}

class SrsState {
  final int questionId;
  final int bookId;
  final int intervalDays;
  final double easeFactor;
  final int repetitions;
  final int lapses;
  final int? dueDate;
  final int? lastReviewed;
  final SrsReviewState reviewState;

  const SrsState({
    required this.questionId,
    required this.bookId,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    this.repetitions = 0,
    this.lapses = 0,
    this.dueDate,
    this.lastReviewed,
    this.reviewState = SrsReviewState.newCard,
  });

  Map<String, dynamic> toMap() {
    return {
      'questionId': questionId,
      'bookId': bookId,
      'intervalDays': intervalDays,
      'easeFactor': easeFactor,
      'repetitions': repetitions,
      'lapses': lapses,
      'dueDate': dueDate,
      'lastReviewed': lastReviewed,
      'reviewState': reviewState.value,
    };
  }

  factory SrsState.fromMap(Map<String, dynamic> map) {
    return SrsState(
      questionId: map['questionId'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      intervalDays: map['intervalDays'] as int? ?? 0,
      easeFactor: (map['easeFactor'] as num?)?.toDouble() ?? 2.5,
      repetitions: map['repetitions'] as int? ?? 0,
      lapses: map['lapses'] as int? ?? 0,
      dueDate: map['dueDate'] as int?,
      lastReviewed: map['lastReviewed'] as int?,
      reviewState: SrsReviewState.fromValue(map['reviewState'] as int? ?? 0),
    );
  }

  SrsState copyWith({
    int? intervalDays,
    double? easeFactor,
    int? repetitions,
    int? lapses,
    int? dueDate,
    int? lastReviewed,
    SrsReviewState? reviewState,
  }) {
    return SrsState(
      questionId: questionId,
      bookId: bookId,
      intervalDays: intervalDays ?? this.intervalDays,
      easeFactor: easeFactor ?? this.easeFactor,
      repetitions: repetitions ?? this.repetitions,
      lapses: lapses ?? this.lapses,
      dueDate: dueDate ?? this.dueDate,
      lastReviewed: lastReviewed ?? this.lastReviewed,
      reviewState: reviewState ?? this.reviewState,
    );
  }
}

class SrsStats {
  final int total;
  final int newCards;
  final int learning;
  final int review;
  final int dueToday;

  const SrsStats({
    this.total = 0,
    this.newCards = 0,
    this.learning = 0,
    this.review = 0,
    this.dueToday = 0,
  });
}
