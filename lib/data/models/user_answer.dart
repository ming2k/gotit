class UserAnswer {
  final int questionId;
  final int bookId;
  final String? selected;
  final bool? isCorrect;
  final bool markedWrong;
  final bool isMarked;
  final int timestamp;

  const UserAnswer({
    this.questionId = 0,
    this.bookId = 0,
    this.selected,
    this.isCorrect,
    this.markedWrong = false,
    this.isMarked = false,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      'questionId': questionId,
      'bookId': bookId,
      'selected': selected,
      'isCorrect': isCorrect == null ? null : (isCorrect! ? 1 : 0),
      'markedWrong': markedWrong ? 1 : 0,
      'isMarked': isMarked ? 1 : 0,
      'timestamp': timestamp,
    };
  }

  factory UserAnswer.fromMap(Map<String, dynamic> map) {
    final correctRaw = map['isCorrect'];
    bool? isCorrect;
    if (correctRaw != null) {
      isCorrect = (correctRaw is int) ? correctRaw == 1 : (correctRaw as bool);
    }

    final markedWrongRaw = map['markedWrong'];
    final markedWrong = (markedWrongRaw is int)
        ? markedWrongRaw == 1
        : (markedWrongRaw as bool? ?? false);

    final isMarkedRaw = map['isMarked'];
    final isMarked =
        (isMarkedRaw is int) ? isMarkedRaw == 1 : (isMarkedRaw as bool? ?? false);

    return UserAnswer(
      questionId: map['questionId'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      selected: map['selected'] as String?,
      isCorrect: isCorrect,
      markedWrong: markedWrong,
      isMarked: isMarked,
      timestamp: map['timestamp'] as int? ?? 0,
    );
  }

  UserAnswer copyWith({
    int? questionId,
    int? bookId,
    String? selected,
    bool? isCorrect,
    bool? markedWrong,
    bool? isMarked,
    int? timestamp,
  }) {
    return UserAnswer(
      questionId: questionId ?? this.questionId,
      bookId: bookId ?? this.bookId,
      selected: selected ?? this.selected,
      isCorrect: isCorrect ?? this.isCorrect,
      markedWrong: markedWrong ?? this.markedWrong,
      isMarked: isMarked ?? this.isMarked,
      timestamp: timestamp ?? this.timestamp,
    );
  }
}
