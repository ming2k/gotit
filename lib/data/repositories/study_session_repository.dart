import '../database/app_database.dart';
import '../models/study_session.dart';

class StudySessionRepository {
  static const String modePractice = 'Practice';
  static const String modeTest = 'Test';

  /// Browsing with answers shown; never persisted as a session.
  static const String modePreview = 'Preview';

  final AppDatabase _db;

  StudySessionRepository(this._db);

  static (String, List<Object>) _activeScopeWhere(
    int bookId,
    String mode,
    String? nodeId,
  ) {
    if (nodeId == null) {
      return ('bookId = ? AND mode = ? AND nodeId IS NULL AND isActive = 1', [
        bookId,
        mode,
      ]);
    }
    return ('bookId = ? AND mode = ? AND nodeId = ? AND isActive = 1', [
      bookId,
      mode,
      nodeId,
    ]);
  }

  /// The active session for one book, mode, and scope (`nodeId == null` is the
  /// whole book), if any.
  Future<StudySession?> findActive(
    int bookId,
    String mode, {
    String? nodeId,
  }) async {
    final db = await _db.database;
    final (where, whereArgs) = _activeScopeWhere(bookId, mode, nodeId);
    final rows = await db.query(
      'study_sessions',
      where: where,
      whereArgs: whereArgs,
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return StudySession.fromMap(rows.first);
  }

  /// The most recently touched active practice session of each book, in
  /// whatever scope it was left.
  Future<Map<int, StudySession>> getLatestActivePractice(
    List<int> bookIds,
  ) async {
    if (bookIds.isEmpty) return {};
    final db = await _db.database;
    final placeholders = List.filled(bookIds.length, '?').join(',');
    final rows = await db.query(
      'study_sessions',
      where:
          'bookId IN ($placeholders) AND mode = ? AND isActive = 1 '
          'AND totalQuestions > 0',
      whereArgs: [...bookIds, modePractice],
      orderBy: 'lastActiveTime DESC',
    );

    final result = <int, StudySession>{};
    for (final row in rows) {
      final session = StudySession.fromMap(row);
      result.putIfAbsent(session.bookId, () => session);
    }
    return result;
  }

  /// The practice session the app reopens on launch.
  Future<StudySession?> getMostRecentPracticeSession() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM study_sessions s
      INNER JOIN books b ON b.id = s.bookId
      WHERE s.isActive = 1 AND s.mode = ? AND s.totalQuestions > 0
      ORDER BY s.lastActiveTime DESC
      LIMIT 1
    ''',
      [modePractice],
    );
    if (rows.isEmpty) return null;
    return StudySession.fromMap(rows.first);
  }

  /// Submitted tests of a book, newest first.
  Future<List<StudySession>> getCompletedTests(int bookId) async {
    final db = await _db.database;
    final rows = await db.query(
      'study_sessions',
      where: 'bookId = ? AND mode = ? AND isCompleted = 1',
      whereArgs: [bookId, modeTest],
      orderBy: 'lastActiveTime DESC',
    );
    return rows.map(StudySession.fromMap).toList();
  }

  /// All submitted tests across every existing book, newest first.
  Future<List<StudySession>> getAllCompletedTests() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM study_sessions s
      INNER JOIN books b ON b.id = s.bookId
      WHERE s.mode = ? AND s.isCompleted = 1
      ORDER BY s.lastActiveTime DESC
      ''',
      [modeTest],
    );
    return rows.map(StudySession.fromMap).toList();
  }

  Future<void> deleteSession(int sessionId) async {
    final db = await _db.database;
    await db.delete('study_sessions', where: 'id = ?', whereArgs: [sessionId]);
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

  /// Inserts a new session, retiring any active session of the same book,
  /// mode, and scope first, because the partial unique index allows only one.
  Future<int> saveSession(StudySession session) async {
    final db = await _db.database;
    return db.transaction((txn) async {
      if (session.isActive) {
        final (where, whereArgs) = _activeScopeWhere(
          session.bookId,
          session.mode,
          session.nodeId,
        );
        await txn.update(
          'study_sessions',
          {'isActive': 0},
          where: where,
          whereArgs: whereArgs,
        );
      }
      return txn.insert('study_sessions', session.toMap());
    });
  }

  Future<void> updateSessionProgress(
    int sessionId,
    int currentIndex,
    int totalQuestions, {
    String? answersJson,
    int? elapsedSeconds,
  }) async {
    if (sessionId <= 0) return;
    final db = await _db.database;
    await db.update(
      'study_sessions',
      {
        'currentIndex': currentIndex,
        'totalQuestions': totalQuestions,
        'lastActiveTime': DateTime.now().millisecondsSinceEpoch,
        'answersJson': ?answersJson,
        'elapsedSeconds': ?elapsedSeconds,
      },
      where: 'id = ?',
      whereArgs: [sessionId],
    );
  }

  Future<void> clearBookSessions(int bookId) async {
    final db = await _db.database;
    await db.delete('study_sessions', where: 'bookId = ?', whereArgs: [bookId]);
  }
}
