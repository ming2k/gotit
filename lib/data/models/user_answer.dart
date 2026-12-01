import 'dart:convert';

class UserAnswer {
  final int questionId;
  final int bookId;

  /// The user's submitted response values, ordered. A choice question has one
  /// element (the choice key); a cloze question has one element per blank.
  final List<String> responses;

  /// `true`/`false` for graded questions, `null` for ungraded (e.g. a revealed
  /// flashcard).
  final bool? isCorrect;
  final int answeredAt;

  const UserAnswer({
    this.questionId = 0,
    this.bookId = 0,
    this.responses = const [],
    this.isCorrect,
    required this.answeredAt,
  });

  String get responseLabel => responses.join(', ');

  Map<String, dynamic> toMap() {
    return {
      'questionId': questionId,
      'bookId': bookId,
      'response': jsonEncode(responses),
      'isCorrect': isCorrect == null ? null : (isCorrect! ? 1 : 0),
      'answeredAt': answeredAt,
    };
  }

  factory UserAnswer.fromMap(Map<String, dynamic> map) {
    return UserAnswer(
      questionId: map['questionId'] as int? ?? 0,
      bookId: map['bookId'] as int? ?? 0,
      responses: _decodeResponses(map['response']),
      isCorrect: _decodeBool(map['isCorrect']),
      answeredAt: map['answeredAt'] as int? ?? 0,
    );
  }

  UserAnswer copyWith({
    int? questionId,
    int? bookId,
    List<String>? responses,
    bool? isCorrect,
    int? answeredAt,
  }) {
    return UserAnswer(
      questionId: questionId ?? this.questionId,
      bookId: bookId ?? this.bookId,
      responses: responses ?? this.responses,
      isCorrect: isCorrect ?? this.isCorrect,
      answeredAt: answeredAt ?? this.answeredAt,
    );
  }

  static List<String> _decodeResponses(dynamic raw) {
    if (raw == null) return const [];
    if (raw is List) {
      return raw.map((e) => e.toString()).toList();
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return const [];
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) return decoded.map((e) => e.toString()).toList();
      } catch (_) {}
      return [raw];
    }
    return [raw.toString()];
  }

  static bool? _decodeBool(dynamic raw) {
    if (raw == null) return null;
    if (raw is bool) return raw;
    if (raw is int) return raw == 1;
    return null;
  }
}
