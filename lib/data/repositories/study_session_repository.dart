import '../database/app_database.dart';
import '../models/study_session.dart';

class StudySessionRepository {
  final AppDatabase _db;

  StudySessionRepository([AppDatabase? db]) : _db = db ?? AppDatabase.instance;

  Future<Map<int, Map<String, StudySession>>> getActiveSessionsPerMode(
    List<int> bookIds,
  ) async {
    if (bookIds.isEmpty) return {};
    final db = await _db.database;
    final placeholders = List.filled(bookIds.length, '?').join(',');

    final rows = await db.query(
      'study_sessions',
      where: 'bookId IN ($placeholders) AND isActive = 1',
      whereArgs: bookIds,
      orderBy: 'lastActiveTime DESC',
    );

    final Map<int, Map<String, StudySession>> result = {};
    for (final r in rows) {
      final session = StudySession.fromMap(r);
      final modeMap = result.putIfAbsent(session.bookId, () => {});
      if (!modeMap.containsKey(session.mode)) {
        modeMap[session.mode] = session;
      }
    }
    return result;
  }

  Future<List<StudySession>> getSessionsByBook(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'study_sessions',
      where: 'bookId = ?',
      whereArgs: [bookId],
      orderBy: 'lastActiveTime DESC',
    );
    return rows.map((r) => StudySession.fromMap(r)).toList();
  }

  Future<List<StudySession>> getAllSessions() async {
    final db = await _db.database;
    final rows = await db.query(
      'study_sessions',
      orderBy: 'lastActiveTime DESC',
    );
    return rows.map((r) => StudySession.fromMap(r)).toList();
  }

  Future<StudySession?> getSessionById(int id) async {
    final db = await _db.database;
    final rows = await db.query(
      'study_sessions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return StudySession.fromMap(rows.first);
  }

  Future<int> saveSession(StudySession session) async {
    final db = await _db.database;
    if (session.id > 0) {
      await db.update(
        'study_sessions',
        session.toMap(),
        where: 'id = ?',
        whereArgs: [session.id],
      );
      return session.id;
    }

    // A partial unique index allows only one active session per (book, mode),
    // so retiring any existing active session first keeps the model coherent.
    return await db.transaction((txn) async {
      if (session.isActive) {
        await txn.update(
          'study_sessions',
          {'isActive': 0},
          where: 'bookId = ? AND mode = ? AND isActive = 1',
          whereArgs: [session.bookId, session.mode],
        );
      }
      return txn.insert('study_sessions', session.toMap());
    });
  }

  Future<void> updateSessionProgress(
    int sessionId,
    int currentIndex,
    int totalQuestions, {
    bool? isCompleted,
    bool? isActive,
    String? answersJson,
    int? elapsedSeconds,
  }) async {
    if (sessionId <= 0) return;
    final db = await _db.database;
    final Map<String, dynamic> values = {
      'currentIndex': currentIndex,
      'totalQuestions': totalQuestions,
      'lastActiveTime': DateTime.now().millisecondsSinceEpoch,
    };
    if (isCompleted != null) values['isCompleted'] = isCompleted ? 1 : 0;
    if (isActive != null) values['isActive'] = isActive ? 1 : 0;
    if (answersJson != null) values['answersJson'] = answersJson;
    if (elapsedSeconds != null) values['elapsedSeconds'] = elapsedSeconds;

    await db.update(
      'study_sessions',
      values,
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> deactivateSession(int sessionId) async {
    if (sessionId <= 0) return;
    final db = await _db.database;
    await db.update(
      'study_sessions',
      {'isActive': 0},
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> clearBookSessions(int bookId) async {
    final db = await _db.database;
    await db.delete('study_sessions', where: 'bookId = ?', whereArgs: [bookId]);
  }
}
