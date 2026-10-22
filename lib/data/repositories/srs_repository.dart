import 'package:sqflite/sqflite.dart';
import '../database/app_database.dart';
import '../models/srs_state.dart';
import '../../domain/services/srs_service.dart';

class SrsRepository {
  final AppDatabase _db;

  SrsRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<SrsState> getState(int questionId, int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'srs_reviews',
      where: 'questionId = ?',
      whereArgs: [questionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return SrsState(questionId: questionId, bookId: bookId);
    }
    return SrsState.fromMap(rows.first);
  }

  Future<SrsState> applyRating(
    int bookId,
    int questionId,
    SrsRating rating, {
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final current = await getState(questionId, bookId);
    final updated = SrsService.review(current, rating, nowMs: now);

    final db = await _db.database;
    await db.insert(
      'srs_reviews',
      updated.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return updated;
  }

  Future<List<int>> getDueQuestionIds(int bookId, {int? nowMs}) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT questionId FROM srs_reviews WHERE bookId = ? AND dueDate <= ?',
      [bookId, now],
    );
    return rows.map((r) => r['questionId'] as int).toList();
  }

  Future<SrsStats> getSrsStats(int bookId, {int? nowMs}) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT 
        COUNT(*) as total,
        SUM(CASE WHEN reviewState = 0 THEN 1 ELSE 0 END) as newCards,
        SUM(CASE WHEN reviewState IN (1, 3) THEN 1 ELSE 0 END) as learning,
        SUM(CASE WHEN reviewState = 2 THEN 1 ELSE 0 END) as review,
        SUM(CASE WHEN dueDate <= ? THEN 1 ELSE 0 END) as dueToday
      FROM srs_reviews WHERE bookId = ?
      ''',
      [now, bookId],
    );

    if (rows.isEmpty) return const SrsStats();
    final row = rows.first;
    return SrsStats(
      total: (row['total'] as int?) ?? 0,
      newCards: (row['newCards'] as int?) ?? 0,
      learning: (row['learning'] as int?) ?? 0,
      review: (row['review'] as int?) ?? 0,
      dueToday: (row['dueToday'] as int?) ?? 0,
    );
  }

  Future<void> clearBookSrs(int bookId) async {
    final db = await _db.database;
    await db.delete(
      'srs_reviews',
      where: 'bookId = ?',
      whereArgs: [bookId],
    );
  }

  Future<Map<int, int>> getDueCountsByBooks(
    List<int> bookIds, {
    int? nowMs,
  }) async {
    if (bookIds.isEmpty) return {};
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final db = await _db.database;
    final placeholders = List.filled(bookIds.length, '?').join(',');
    final rows = await db.rawQuery(
      '''
      SELECT bookId, COUNT(*) as dueCount
      FROM srs_reviews
      WHERE bookId IN ($placeholders) AND dueDate <= ?
      GROUP BY bookId
      ''',
      [...bookIds, now],
    );

    final Map<int, int> result = {};
    for (final row in rows) {
      final bookId = row['bookId'] as int;
      final count = (row['dueCount'] as num?)?.toInt() ?? 0;
      result[bookId] = count;
    }
    return result;
  }
}
