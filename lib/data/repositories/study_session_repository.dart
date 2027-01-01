import '../database/app_database.dart';
import '../database/sqlite_ids.dart';
import '../models/book.dart';
import '../models/question.dart';
import '../models/study_session.dart';
import '../models/test_snapshot.dart';
import '../models/user_answer.dart';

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
      return (
        'bookId = ? AND mode = ? AND nodeId IS NULL AND isActive = 1',
        [bookId, mode],
      );
    }
    return (
      'bookId = ? AND mode = ? AND nodeId = ? AND isActive = 1',
      [bookId, mode, nodeId],
    );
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
    final result = <int, StudySession>{};
    for (final (placeholders, ids) in sqliteIdBatches(bookIds, reserved: 1)) {
      final rows = await db.query(
        'study_sessions',
        where:
            'bookId IN ($placeholders) AND mode = ? AND isActive = 1 '
            'AND totalQuestions > 0',
        whereArgs: [...ids, modePractice],
        orderBy: 'lastActiveTime DESC',
      );

      for (final row in rows) {
        final session = StudySession.fromMap(row);
        result.putIfAbsent(session.bookId!, () => session);
      }
    }
    return result;
  }

  /// Last legacy practice bookmark. New launches use the round repository.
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

  /// Only unfinished papers with an existing source book can be resumed.
  Future<List<({StudySession session, String? chapter})>>
  getActiveTests() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT s.*, n.title AS chapter FROM study_sessions s
      JOIN books b ON b.id = s.bookId
      LEFT JOIN nodes n ON n.bookId = s.bookId AND n.id = s.nodeId
      WHERE s.mode = ? AND s.isActive = 1 AND s.isCompleted = 0
      ORDER BY s.lastActiveTime DESC, s.id DESC
      ''',
      [modeTest],
    );
    return [
      for (final row in rows)
        (
          session: StudySession.fromMap(row),
          chapter: row['chapter'] as String?,
        ),
    ];
  }

  /// A stale discard confirmation must never remove a submitted result.
  Future<void> discardActiveTest(int id) async {
    final db = await _db.database;
    final count = await db.delete(
      'study_sessions',
      where: 'id = ? AND mode = ? AND isActive = 1 AND isCompleted = 0',
      whereArgs: [id, modeTest],
    );
    if (count != 1) throw StateError('Test session is no longer active');
  }

  /// All submitted tests including deleted books, newest first.
  Future<List<StudySession>> getAllCompletedTests() async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      '''
      SELECT s.*
      FROM study_sessions s
      WHERE s.mode = ? AND s.isCompleted = 1
      ORDER BY s.lastActiveTime DESC
      ''',
      [modeTest],
    );
    return rows.map(StudySession.fromMap).toList();
  }

  Future<Map<int, Question>> getTestQuestions(int sessionId) async {
    final db = await _db.database;
    final rows = await db.query(
      'test_questions',
      where: 'sessionId = ?',
      whereArgs: [sessionId],
    );
    return {
      for (final row in rows)
        row['questionId'] as int: TestSnapshot.decodeQuestion(
          row['payload'] as String,
        ),
    };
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

  /// Practice may replace a position. The partial unique index prevents a
  /// second test for the same scope until the first is submitted or discarded.
  Future<int> saveSession(StudySession session, {List<Question>? paper}) async {
    final bookId = session.bookId;
    if (bookId == null) {
      throw ArgumentError('A new session needs a source book');
    }
    final isTest = session.mode == modeTest;
    if (isTest != (paper != null) ||
        (paper != null &&
            (paper.isEmpty ||
                paper.length != session.totalQuestions ||
                paper.any((q) => q.bookId != session.bookId || q.id <= 0)))) {
      throw ArgumentError('A test requires its complete paper from one book');
    }
    final data = session.toMap();
    final frozen = paper
        ?.map((q) => {...q.toMap(), 'parentContent': q.parentContent})
        .toList();
    if (paper != null) data['answersJson'] = TestSnapshot.encode(paper, {});

    final db = await _db.database;
    return db.transaction((txn) async {
      if (session.isActive && !isTest) {
        final (where, whereArgs) = _activeScopeWhere(
          bookId,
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
      if (frozen == null) return txn.insert('study_sessions', data);
      final book = Book.fromMap(
        (await txn.query(
          'books',
          where: 'id = ?',
          whereArgs: [session.bookId],
        )).single,
      );
      final id = await txn.insert('study_sessions', {
        ...data,
        'testBookName': book.displayName,
        'testPackageHash': book.contentHash,
      });
      final batch = txn.batch();
      for (final row in frozen) {
        batch.insert('test_questions', TestSnapshot.questionRow(id, row));
      }
      await batch.commit(noResult: true);
      return id;
    });
  }

  Future<void> updatePracticePosition(
    int sessionId,
    int currentIndex,
    int totalQuestions,
  ) async {
    final db = await _db.database;
    await db.update(
      'study_sessions',
      {
        'currentIndex': currentIndex,
        'totalQuestions': totalQuestions,
        'lastActiveTime': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ? AND mode = ? AND isActive = 1 AND isCompleted = 0',
      whereArgs: [sessionId, modePractice],
    );
  }

  /// Capture the answers before yielding. Submission closes the attempt in
  /// the same write so a late draft cannot replace a completed snapshot.
  Future<void> saveTestSnapshot({
    required int sessionId,
    required int bookId,
    required Map<int, UserAnswer> answers,
    required int currentIndex,
    required int elapsedSeconds,
    required bool submit,
  }) async {
    final captured = {
      for (final entry in answers.entries)
        entry.key: entry.value.copyWith(
          responses: List.of(entry.value.responses),
        ),
    };
    final db = await _db.database;
    await db.transaction((txn) async {
      const where =
          'id = ? AND bookId = ? AND mode = ? AND isActive = 1 AND isCompleted = 0';
      final args = [sessionId, bookId, modeTest];
      final rows = await txn.query(
        'study_sessions',
        columns: ['answersJson', 'totalQuestions'],
        where: where,
        whereArgs: args,
      );
      if (rows.isEmpty) throw StateError('Test session is no longer active');
      final ids = TestSnapshot.decode(rows.single['answersJson'] as String?)
          .map((e) => e.questionId)
          .toList();
      if (ids.isEmpty ||
          ids.length != rows.single['totalQuestions'] ||
          currentIndex < 0 ||
          currentIndex >= ids.length ||
          elapsedSeconds < 0 ||
          !ids.toSet().containsAll(captured.keys)) {
        throw StateError('Answers do not match the test paper');
      }
      final snapshot = TestSnapshot.encodeIds(ids, captured);
      final updated = await txn.update(
        'study_sessions',
        {
          'currentIndex': currentIndex,
          'lastActiveTime': DateTime.now().millisecondsSinceEpoch,
          'answersJson': snapshot,
          'elapsedSeconds': elapsedSeconds,
          if (submit) 'isCompleted': 1,
          if (submit) 'isActive': 0,
        },
        where: where,
        whereArgs: args,
      );
      if (updated != 1) throw StateError('Test session is no longer active');
    });
  }

  Future<void> clearBookSessions(int bookId) async {
    final db = await _db.database;
    await db.delete('study_sessions', where: 'bookId = ?', whereArgs: [bookId]);
  }
}
