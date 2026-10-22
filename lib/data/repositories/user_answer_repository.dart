import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/user_answer.dart';

class BookProgressSummary {
  final int answeredCount;
  final int correctCount;

  const BookProgressSummary({
    required this.answeredCount,
    required this.correctCount,
  });

  int get accuracy =>
      answeredCount > 0 ? (correctCount / answeredCount * 100).round() : 0;
}

class UserAnswerRepository {
  final AppDatabase _db;

  UserAnswerRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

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

  Future<void> saveUserAnswer(int bookId, int questionId, UserAnswer answer) async {
    final db = await _db.database;
    final existing = await getUserAnswer(questionId);

    final toSave = answer.copyWith(
      questionId: questionId,
      bookId: bookId,
      isMarked: existing?.isMarked ?? answer.isMarked,
      markedWrong: (answer.isCorrect == false) || (existing?.markedWrong ?? false),
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );

    await db.insert(
      'user_answers',
      toSave.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setMarked(int bookId, int questionId, bool isMarked) async {
    final db = await _db.database;
    final existing = await getUserAnswer(questionId);
    if (existing != null) {
      await db.update(
        'user_answers',
        {'isMarked': isMarked ? 1 : 0},
        where: 'questionId = ?',
        whereArgs: [questionId],
      );
    } else {
      final newAnswer = UserAnswer(
        questionId: questionId,
        bookId: bookId,
        isMarked: isMarked,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      await db.insert(
        'user_answers',
        newAnswer.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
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
    await db.delete(
      'user_answers',
      where: 'bookId = ?',
      whereArgs: [bookId],
    );
  }

  Future<Map<int, BookProgressSummary>> getProgressSummaries(
    List<int> bookIds,
  ) async {
    if (bookIds.isEmpty) return {};
    final db = await _db.database;
    final placeholders = List.filled(bookIds.length, '?').join(',');
    final rows = await db.rawQuery(
      '''
      SELECT bookId,
             COUNT(*) as answeredCount,
             SUM(CASE WHEN isCorrect = 1 THEN 1 ELSE 0 END) as correctCount
      FROM user_answers
      WHERE bookId IN ($placeholders)
      GROUP BY bookId
      ''',
      bookIds,
    );

    final Map<int, BookProgressSummary> result = {};
    for (final row in rows) {
      final bookId = row['bookId'] as int;
      final answered = (row['answeredCount'] as num?)?.toInt() ?? 0;
      final correct = (row['correctCount'] as num?)?.toInt() ?? 0;
      result[bookId] = BookProgressSummary(
        answeredCount: answered,
        correctCount: correct,
      );
    }
    return result;
  }
}
