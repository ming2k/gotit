import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../models/srs_state.dart';
import '../models/user_answer.dart';
import '../../domain/services/srs_service.dart';

/// Persists a completed simulated exam atomically.
///
/// Practice mode writes each answer as it happens; Test mode defers grading
/// until submission so the user cannot infer correctness mid-exam. This
/// repository writes answer history, SRS state, and the session snapshot in one
/// transaction so a failure cannot leave the three views inconsistent.
class StudyResultRepository {
  final AppDatabase _db;

  StudyResultRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<void> persistTestResults({
    required int sessionId,
    required int bookId,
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
    final snapshot = jsonEncode(
      answers.values
          .map(
            (answer) => {
              'questionId': answer.questionId,
              'responses': answer.responses,
              'isCorrect': answer.isCorrect,
            },
          )
          .toList(),
    );

    await db.transaction((txn) async {
      for (final answer in answers.values) {
        final existingRows = await txn.query(
          'user_answers',
          where: 'questionId = ?',
          whereArgs: [answer.questionId],
          limit: 1,
        );
        final existing = existingRows.isEmpty
            ? null
            : UserAnswer.fromMap(existingRows.first);
        final merged = answer.copyWith(
          bookId: bookId,
          questionId: answer.questionId,
          isMarked: existing?.isMarked ?? answer.isMarked,
          everWrong:
              answer.isCorrect == false || (existing?.everWrong ?? false),
          answeredAt: now,
        );
        await txn.insert(
          'user_answers',
          merged.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        final srsRows = await txn.query(
          'srs_reviews',
          where: 'questionId = ?',
          whereArgs: [answer.questionId],
          limit: 1,
        );
        final currentSrs = srsRows.isEmpty
            ? SrsState(questionId: answer.questionId, bookId: bookId)
            : SrsState.fromMap(srsRows.first);
        final nextSrs = SrsService.review(
          currentSrs,
          answer.isCorrect == true ? SrsRating.good : SrsRating.again,
          nowMs: now,
        );
        await txn.insert(
          'srs_reviews',
          nextSrs.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await txn.update(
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
    });
  }
}
