import '../database/app_database.dart';
import '../models/question.dart';
import '../models/test_snapshot.dart';
import '../models/user_answer.dart';

/// Persists a completed simulated exam as an isolated snapshot (ADR-0018).
///
/// Simulated tests are standalone evaluations and never mutate daily practice
/// progress (`user_answers`) or SRS scheduling (`srs_reviews`). Only the test
/// session snapshot is finalized on submission.
class StudyResultRepository {
  final AppDatabase _db;

  StudyResultRepository(this._db);

  Future<void> persistTestResults({
    required int sessionId,
    required int bookId,
    required List<Question> questions,
    required Map<int, UserAnswer> answers,
    required int currentIndex,
    required int totalQuestions,
    required int elapsedSeconds,
  }) async {
    if (sessionId <= 0) {
      throw ArgumentError.value(sessionId, 'sessionId', 'must be positive');
    }

    final db = await _db.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final snapshot = TestSnapshot.encode(questions, answers);

    await db.update(
      'study_sessions',
      {
        'currentIndex': currentIndex,
        'totalQuestions': totalQuestions,
        'lastActiveTime': now,
        'isCompleted': 1,
        'isActive': 0,
        'answersJson': snapshot,
        'elapsedSeconds': elapsedSeconds,
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }
}
