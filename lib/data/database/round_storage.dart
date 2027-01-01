import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// SQLite operations shared by v5 upgrades and newly started rounds.
abstract final class RoundStorage {
  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS practice_rounds (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bookId INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        scopeType TEXT NOT NULL CHECK (scopeType IN
          ('book', 'chapter', 'mistakes', 'starred', 'selected')),
        selectedOrigin TEXT CHECK (selectedOrigin IN
          ('search', 'testMistakes', 'retry', 'selected')),
        nodeId TEXT REFERENCES nodes(id) ON DELETE CASCADE,
        number INTEGER NOT NULL CHECK (number >= 0),
        parentRoundId INTEGER REFERENCES practice_rounds(id) ON DELETE SET NULL,
        status TEXT NOT NULL CHECK (status IN ('active', 'completed', 'ended')),
        startedAt INTEGER NOT NULL,
        lastActiveAt INTEGER NOT NULL,
        endedAt INTEGER,
        currentIndex INTEGER NOT NULL DEFAULT 0,
        totalQuestions INTEGER NOT NULL CHECK (totalQuestions > 0),
        CHECK ((scopeType = 'chapter') = (nodeId IS NOT NULL)),
        CHECK ((scopeType = 'selected') = (selectedOrigin IS NOT NULL)),
        CHECK (currentIndex >= 0 AND currentIndex < totalQuestions)
      )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS index_round_number
      ON practice_rounds(bookId, scopeType, IFNULL(nodeId, ''), IFNULL(selectedOrigin, ''), number)
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS index_active_round
      ON practice_rounds(bookId, scopeType, IFNULL(nodeId, ''))
      WHERE status = 'active' AND scopeType <> 'selected'
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_round_parent ON practice_rounds(parentRoundId)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS answer_attempts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        roundId INTEGER REFERENCES practice_rounds(id) ON DELETE CASCADE,
        questionId INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
        bookId INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
        response TEXT,
        isCorrect INTEGER,
        answeredAt INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_attempt_question
      ON answer_attempts(questionId, id DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_attempt_book
      ON answer_attempts(bookId, questionId, id DESC)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_attempt_round ON answer_attempts(roundId)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS practice_round_items (
        roundId INTEGER NOT NULL REFERENCES practice_rounds(id) ON DELETE CASCADE,
        questionId INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
        position INTEGER NOT NULL CHECK (position >= 0),
        previousAttemptId INTEGER REFERENCES answer_attempts(id) ON DELETE SET NULL,
        attemptId INTEGER REFERENCES answer_attempts(id) ON DELETE SET NULL,
        draft TEXT,
        PRIMARY KEY (roundId, questionId),
        UNIQUE (roundId, position),
        CHECK (attemptId IS NULL OR draft IS NULL)
      )
    ''');
    // Reverse lookups keep cascading a large bank deletion linear.
    for (final column in ['questionId', 'previousAttemptId', 'attemptId']) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS index_round_item_$column '
        'ON practice_round_items($column)',
      );
    }
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_round_remaining
      ON practice_round_items(roundId) WHERE attemptId IS NULL
    ''');
  }

  /// The v4 table retains only the latest response. Copy its exact bytes,
  /// timestamp and nullable grade once, without inventing a first attempt.
  static Future<void> migrateToV5(DatabaseExecutor db) async {
    await createSchema(db);
    await db.execute('''
      INSERT INTO answer_attempts (questionId, bookId, response, isCorrect, answeredAt)
      SELECT questionId, bookId, response, isCorrect, answeredAt FROM user_answers
    ''');
    final counts = (await db.rawQuery('''
      SELECT (SELECT COUNT(*) FROM user_answers) AS expected,
             (SELECT COUNT(*) FROM answer_attempts) AS actual,
             EXISTS (
               SELECT 1 FROM user_answers a WHERE NOT EXISTS (
                 SELECT 1 FROM answer_attempts h WHERE h.questionId = a.questionId
                   AND h.bookId = a.bookId AND h.response IS a.response
                   AND h.isCorrect IS a.isCorrect AND h.answeredAt = a.answeredAt
               )
             ) AS differs
    ''')).single;
    if (counts['actual'] != counts['expected'] || counts['differs'] != 0) {
      throw StateError('Incomplete practice history during v5 migration');
    }

    final sessions = await db.query(
      'study_sessions',
      columns: [
        'bookId',
        'nodeId',
        'startTime',
        'lastActiveTime',
        'currentIndex',
      ],
      where: "mode = 'Practice' AND isActive = 1 AND isCompleted = 0 AND bookId IS NOT NULL",
      orderBy: 'lastActiveTime ASC, id ASC',
    );
    for (final session in sessions) {
      final bookId = session['bookId'] as int;
      final nodeId = session['nodeId'] as String?;
      final ids = await orderedIds(db, bookId, nodeId: nodeId);
      // A stale position may reference an unavailable chapter. Retain the
      // untouched v4 record, but never substitute questions from another scope.
      if (ids.isEmpty) continue;
      final id = await db.insert('practice_rounds', {
        'bookId': bookId,
        'scopeType': nodeId == null ? 'book' : 'chapter',
        'nodeId': nodeId,
        'number': 0,
        'status': 'active',
        'startedAt': session['startTime'],
        'lastActiveAt': session['lastActiveTime'],
        'currentIndex': (session['currentIndex'] as int).clamp(
          0,
          ids.length - 1,
        ),
        'totalQuestions': ids.length,
      });
      await freezeItems(db, id, ids, legacy: true);
      await completeIfFinished(db, id, session['lastActiveTime'] as int);
    }
    if ((await db.rawQuery('PRAGMA foreign_key_check')).isNotEmpty ||
        !await isConsistent(db)) {
      throw StateError('Broken references during v5 migration');
    }
  }

  /// Foreign keys alone cannot tell that an otherwise valid question is
  /// missing from a frozen paper or that a grade belongs to another round.
  /// Run after migration and before a restored copy replaces the live bank.
  static Future<bool> isConsistent(DatabaseExecutor db) async {
    final invalid = await db.rawQuery('''
      SELECT 1 FROM practice_rounds r
      LEFT JOIN nodes n ON n.id = r.nodeId
      LEFT JOIN practice_rounds parent ON parent.id = r.parentRoundId
      WHERE n.bookId <> r.bookId OR parent.bookId <> r.bookId
        OR parent.id >= r.id
        OR (r.number = 0 AND r.scopeType NOT IN ('book', 'chapter'))
        OR (r.status = 'active') <> (r.endedAt IS NULL)
      UNION ALL
      SELECT 1 FROM practice_rounds r
      LEFT JOIN practice_round_items i ON i.roundId = r.id
      GROUP BY r.id
      HAVING COUNT(i.questionId) <> r.totalQuestions
        OR MIN(i.position) <> 0 OR MAX(i.position) <> r.totalQuestions - 1
        OR (r.status = 'completed') <> (COUNT(i.attemptId) = r.totalQuestions)
      UNION ALL
      SELECT 1 FROM practice_round_items i
      JOIN practice_rounds r ON r.id = i.roundId
      JOIN questions q ON q.id = i.questionId
      LEFT JOIN answer_attempts a ON a.id = i.attemptId
      LEFT JOIN answer_attempts p ON p.id = i.previousAttemptId
      WHERE q.bookId <> r.bookId OR q.questionType = 'passage'
        OR a.questionId <> i.questionId OR p.questionId <> i.questionId
        OR a.roundId <> r.id
        OR (a.id IS NOT NULL AND a.roundId IS NULL AND r.number <> 0)
      UNION ALL
      SELECT 1 FROM answer_attempts a
      JOIN questions q ON q.id = a.questionId
      LEFT JOIN practice_round_items i ON i.roundId = a.roundId AND i.questionId = a.questionId
      WHERE q.bookId <> a.bookId OR (a.roundId IS NOT NULL AND i.roundId IS NULL)
      LIMIT 1
    ''');
    if (invalid.isNotEmpty) return false;

    // Some supported SQLite versions lack JSON functions. Check the same
    // representation used at resume, in bounded batches before installation.
    int? cursor;
    const pageSize = 128;
    while (true) {
      final rows = await db.rawQuery(
        '''
        SELECT rowid AS cursor, draft FROM practice_round_items
        WHERE draft IS NOT NULL ${cursor == null ? '' : 'AND rowid > ?'}
        ORDER BY rowid LIMIT ?
      ''',
        [?cursor, pageSize],
      );
      for (final row in rows) {
        final draft = row['draft'];
        if (draft is! String) return false;
        try {
          final decoded = jsonDecode(draft);
          if (decoded is! List || decoded.any((v) => v is! String)) {
            return false;
          }
        } on FormatException {
          return false;
        }
      }
      if (rows.length < pageSize) return true;
      cursor = rows.last['cursor'] as int;
    }
  }

  /// Match QuestionRepository's chapter and passage ordering exactly so an
  /// existing bookmark still lands on the same question after an upgrade.
  static Future<List<int>> orderedIds(
    DatabaseExecutor db,
    int bookId, {
    String? nodeId,
  }) async {
    final rows = await db.rawQuery(
      '''
      WITH RECURSIVE tree(id, path) AS (
        SELECT id, printf('%020d', sortOrder) FROM nodes
        WHERE bookId = ? AND ${nodeId == null ? 'parentId IS NULL' : 'id = ?'}
        UNION ALL
        SELECT c.id, t.path || '/' || printf('%020d', c.sortOrder)
        FROM nodes c JOIN tree t ON c.parentId = t.id WHERE c.bookId = ?
      )
      SELECT q.id FROM questions q
      LEFT JOIN tree n ON n.id = q.nodeId
      LEFT JOIN questions p ON p.id = q.parentId
      WHERE q.bookId = ? AND q.questionType <> 'passage'
        ${nodeId == null ? '' : 'AND n.id IS NOT NULL'}
      ORDER BY n.path, n.id, COALESCE(p.sortOrder, q.sortOrder),
               COALESCE(p.id, q.id), q.parentId IS NOT NULL, q.sortOrder, q.id
    ''',
      [bookId, ?nodeId, bookId, bookId],
    );
    return [for (final row in rows) row['id'] as int];
  }

  /// Every item references the last attempt at capture time. Ownership of
  /// pre-upgrade attempts remains unknown even for overlapping legacy scopes.
  static Future<void> freezeItems(
    DatabaseExecutor db,
    int roundId,
    List<int> ids, {
    bool legacy = false,
  }) async {
    for (var start = 0; start < ids.length; start += 400) {
      final batch = db.batch();
      for (var i = start; i < ids.length && i < start + 400; i++) {
        batch.rawInsert(
          '''
          INSERT INTO practice_round_items
            (roundId, questionId, position, ${legacy ? 'attemptId' : 'previousAttemptId'})
          VALUES (?, ?, ?, (SELECT MAX(id) FROM answer_attempts WHERE questionId = ?))
        ''',
          [roundId, ids[i], i, ids[i]],
        );
      }
      await batch.commit(noResult: true);
    }
  }

  static Future<void> completeIfFinished(
    DatabaseExecutor db,
    int roundId,
    int now,
  ) async {
    await db.rawUpdate(
      '''
      UPDATE practice_rounds SET status = 'completed', endedAt = ?
      WHERE id = ? AND status = 'active'
        AND NOT EXISTS (SELECT 1 FROM practice_round_items
                        WHERE roundId = ? AND attemptId IS NULL)
    ''',
      [now, roundId, roundId],
    );
  }
}
