import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/round_storage.dart';
import '../database/sqlite_ids.dart';
import '../models/practice_progress.dart';
import '../models/user_answer.dart';

class UserAnswerRepository {
  final AppDatabase _db;

  UserAnswerRepository(this._db);

  Future<Map<int, UserAnswer>> getUserAnswers(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'user_answers',
      where: 'bookId = ?',
      whereArgs: [bookId],
    );

    final Map<int, UserAnswer> map = {};
    for (final r in rows) {
      final answer = UserAnswer.fromMap(r);
      map[answer.questionId] = answer;
    }
    return map;
  }

  /// Includes review and selected rounds without altering ordinary progress.
  Future<Map<int, UserAnswer>> getLatestAnswers(int bookId) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT * FROM answer_attempts WHERE id IN (
        SELECT MAX(id) FROM ${RoundStorage.effectiveAttempts} WHERE bookId = ? GROUP BY questionId
      )
    ''',
      [bookId],
    );
    return {
      for (final row in rows) row['questionId'] as int: UserAnswer.fromMap(row),
    };
  }

  Future<UserAnswer?> getUserAnswer(int questionId) async {
    final db = await _db.database;
    final rows = await db.query(
      'user_answers',
      where: 'questionId = ?',
      whereArgs: [questionId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserAnswer.fromMap(rows.first);
  }

  Future<void> saveUserAnswer(
    int bookId,
    int questionId,
    UserAnswer answer,
  ) async {
    final db = await _db.database;
    final values = answer
        .copyWith(
          questionId: questionId,
          bookId: bookId,
          answeredAt: DateTime.now().millisecondsSinceEpoch,
        )
        .toMap();
    await db.transaction((txn) async {
      await txn.insert('answer_attempts', values);
      await txn.insert(
        'user_answers',
        values,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> clearAnswer(int questionId) async {
    final db = await _db.database;
    await db.delete(
      'user_answers',
      where: 'questionId = ?',
      whereArgs: [questionId],
    );
  }

  Future<void> clearBookProgress(int bookId) async {
    final db = await _db.database;
    await db.transaction((txn) => clearProgress(txn, bookId));
  }

  static Future<void> clearProgress(DatabaseExecutor db, int bookId) async {
    await db.rawDelete(
      'DELETE FROM practice_round_items WHERE roundId IN (SELECT id FROM practice_rounds WHERE bookId = ?)',
      [bookId],
    );
    for (final table in [
      'answer_attempts',
      'practice_rounds',
      'user_answers',
    ]) {
      await db.delete(table, where: 'bookId = ?', whereArgs: [bookId]);
    }
  }

  Future<Map<int, PracticeProgress>> getProgressSummaries(
    List<int> bookIds,
  ) async {
    if (bookIds.isEmpty) return {};
    final db = await _db.database;
    final result = <int, PracticeProgress>{};
    for (final (placeholders, ids) in sqliteIdBatches(bookIds)) {
      final rows = await db.rawQuery('''
      SELECT bookId,
             COUNT(*) as studiedCount,
             COUNT(isCorrect) as gradedCount,
             SUM(CASE WHEN isCorrect = 1 THEN 1 ELSE 0 END) as correctCount,
             MAX(answeredAt) as lastAnsweredAt
      FROM user_answers
      WHERE bookId IN ($placeholders)
      GROUP BY bookId
      ''', ids);

      for (final row in rows) {
        final bookId = row['bookId'] as int;
        result[bookId] = PracticeProgress(
          studiedCount: row['studiedCount'] as int,
          gradedCount: row['gradedCount'] as int,
          correctCount: row['correctCount'] as int,
          lastAnsweredAt: (row['lastAnsweredAt'] as num?)?.toInt() ?? 0,
        );
      }
    }
    return result;
  }

  /// Direct progress for each node that has answered questions in [bookId].
  Future<Map<String, PracticeProgress>> getNodeProgressSummaries(
    int bookId,
  ) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT q.nodeId AS nodeId,
             COUNT(*) AS studiedCount,
             COUNT(a.isCorrect) AS gradedCount,
             SUM(CASE WHEN a.isCorrect = 1 THEN 1 ELSE 0 END) AS correctCount,
             MAX(a.answeredAt) AS lastAnsweredAt
      FROM user_answers a
      INNER JOIN questions q ON q.id = a.questionId
      WHERE a.bookId = ? AND q.nodeId IS NOT NULL AND q.nodeId != ''
      GROUP BY q.nodeId
      ''',
      [bookId],
    );
    return {
      for (final row in rows)
        row['nodeId'] as String: PracticeProgress(
          studiedCount: (row['studiedCount'] as num).toInt(),
          gradedCount: (row['gradedCount'] as num).toInt(),
          correctCount: (row['correctCount'] as num).toInt(),
          lastAnsweredAt: (row['lastAnsweredAt'] as num?)?.toInt() ?? 0,
        ),
    };
  }
}
