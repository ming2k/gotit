import 'dart:convert';

import 'question.dart';
import 'user_answer.dart';

/// One question of a simulated test as stored in `study_sessions.answersJson`.
class TestSnapshotEntry {
  final int questionId;
  final List<String> responses;

  /// `null` when the question was left unanswered.
  final bool? isCorrect;

  const TestSnapshotEntry({
    required this.questionId,
    this.responses = const [],
    this.isCorrect,
  });

  bool get isAnswered => isCorrect != null;
}

/// The single encoder and decoder for a test's `answersJson` snapshot.
///
/// Every question of the exam is recorded in exam order, so history can show
/// unanswered questions too (ADR-0017 §2.5).
abstract final class TestSnapshot {
  static String encode(List<Question> questions, Map<int, UserAnswer> answers) {
    return jsonEncode([
      for (final question in questions)
        {
          'questionId': question.id,
          'responses': answers[question.id]?.responses ?? const <String>[],
          'isCorrect': answers[question.id]?.isCorrect,
        },
    ]);
  }

  /// Decodes a snapshot; a missing or malformed value yields no entries.
  static List<TestSnapshotEntry> decode(String? json) {
    if (json == null || json.trim().isEmpty) return const [];
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (item is Map && item['questionId'] is int)
          TestSnapshotEntry(
            questionId: item['questionId'] as int,
            responses: item['responses'] is List
                ? [for (final r in item['responses'] as List) r.toString()]
                : const [],
            isCorrect: item['isCorrect'] as bool?,
          ),
    ];
  }
}
