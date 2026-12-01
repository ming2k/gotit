import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef SchemaMigration = Future<void> Function(DatabaseExecutor db);

/// Executes ordered, append-only schema migrations.
///
/// The migrator is intentionally independent of [AppDatabase] so that migration
/// chains can be unit-tested without opening the production database.
class SchemaMigrator {
  final Map<int, SchemaMigration> migrations;

  const SchemaMigrator(this.migrations);

  Future<void> migrate(Database db, int fromVersion, int toVersion) async {
    if (toVersion < fromVersion) {
      throw UnsupportedError(
        'Database downgrade from v$fromVersion to v$toVersion is not supported. '
        'Install a build with a schema version >= $fromVersion.',
      );
    }
    for (var target = fromVersion + 1; target <= toVersion; target++) {
      final migration = migrations[target];
      if (migration == null) {
        throw StateError('Missing database migration for schema v$target.');
      }
      await migration(db);
    }
  }
}

class AppDatabase {
  static const String databaseName = 'quiz.db';

  /// Current production schema.
  ///
  /// v1 is the first production baseline (the pre-production v22 schema was
  /// discarded, see ADR-0006). v2 introduces `starred_questions` and scoped
  /// practice sessions (ADR-0017). Every schema change must add an entry to
  /// [migrations] and a migration test; it must never reset user data.
  static const int schemaVersion = 2;

  /// Append-only migration registry, keyed by the version being introduced.
  static const Map<int, SchemaMigration> migrations = {2: _migrateToV2};

  /// Shared with `BackupService`, which upgrades older backups in staging.
  static const SchemaMigrator migrator = SchemaMigrator(migrations);

  /// Dropped child-first so foreign-key cascades never fire during a reset.
  static const List<String> tablesInDropOrder = [
    'ai_chat_history',
    'ai_chat_sessions',
    'starred_questions',
    'study_sessions',
    'srs_reviews',
    'user_answers',
    'questions',
    'nodes',
    'books',
  ];

  final DatabaseFactory? factory;
  final String? path;
  Database? _db;

  /// Opens [path] through [factory].
  ///
  /// The factory is injected rather than mutated globally so mobile
  /// (`databaseFactory` from `sqflite`) and desktop (`databaseFactoryFfi`)
  /// coexist without process-wide state.
  AppDatabase({required this.factory, required this.path});

  /// Wraps an already-open database for tests and tooling.
  AppDatabase.attach(Database db) : factory = null, path = null, _db = db;

  bool get isOpen => _db?.isOpen ?? false;

  /// Closes the live connection so the next [database] access reopens it.
  ///
  /// Used by backup restore and by tests; it must never be called while another
  /// screen holds an operation in flight.
  Future<void> close() async {
    final current = _db;
    _db = null;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }

  /// Deletes the known pre-production v22 database once, before any screen
  /// tries to open it. Any other version is left untouched: a future production
  /// downgrade must fail rather than silently destroy user data.
  Future<bool> discardPreProductionDatabase() async {
    final path = this.path;
    if (path == null) return false;
    final databaseFile = File(path);
    if (!await databaseFile.exists()) return false;

    var version = -1;
    try {
      final probe = await factory!.openDatabase(
        databaseFile.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final rows = await probe.rawQuery('PRAGMA user_version;');
        version = rows.isEmpty
            ? -1
            : (rows.first.values.first as num?)?.toInt() ?? -1;
      } finally {
        await probe.close();
      }
    } catch (_) {
      return false;
    }

    if (version != 22) return false;
    for (final suffix in const ['', '-wal', '-shm']) {
      final file = File('${databaseFile.path}$suffix');
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    return true;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final factory = this.factory;
    final path = this.path;
    if (factory == null || path == null) {
      throw StateError(
        'This AppDatabase wraps an existing connection and cannot reopen it. '
        'Construct AppDatabase(factory:, path:) to own a database file.',
      );
    }

    final directory = Directory(p.dirname(path));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: configureConnection,
        onCreate: (db, version) async {
          await createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await migrator.migrate(db, oldVersion, newVersion);
        },
        onDowngrade: (db, oldVersion, newVersion) async {
          throw UnsupportedError(
            'Database downgrade from v$oldVersion to v$newVersion is not supported. '
            'Reinstall the application only after exporting a backup with the '
            'matching build.',
          );
        },
      ),
    );
  }

  /// Applies the connection-level invariants required by the schema.
  ///
  /// WAL is mandatory: it keeps readers from blocking the write path and makes
  /// the snapshot used by backup export consistent.
  static Future<void> configureConnection(Database db) async {
    await db.rawQuery('PRAGMA foreign_keys = ON;');
    await db.rawQuery('PRAGMA busy_timeout = 5000;');
    await db.rawQuery('PRAGMA journal_mode = WAL;');
  }

  /// Creates the current canonical schema for a clean install.
  ///
  /// Every statement is idempotent so this is safe to call from tests and from
  /// [onCreate] after a clean install.
  static Future<void> createSchema(DatabaseExecutor db) async {
    // 1. books
    await db.execute('''
      CREATE TABLE IF NOT EXISTS books (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        contentHash TEXT NOT NULL UNIQUE,
        sourceName TEXT NOT NULL,
        name TEXT,
        description TEXT,
        totalQuestions INTEGER NOT NULL DEFAULT 0,
        totalNodes INTEGER NOT NULL DEFAULT 0,
        sortOrder INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER NOT NULL
      );
    ''');

    // 2. nodes
    await db.execute('''
      CREATE TABLE IF NOT EXISTS nodes (
        id TEXT NOT NULL PRIMARY KEY,
        bookId INTEGER NOT NULL,
        parentId TEXT,
        title TEXT,
        questionCount INTEGER NOT NULL DEFAULT 0,
        sortOrder INTEGER NOT NULL,
        depth INTEGER NOT NULL,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(parentId) REFERENCES nodes(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_nodes_bookId ON nodes (bookId);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_nodes_parentId ON nodes (parentId);',
    );

    // 3. questions
    await db.execute('''
      CREATE TABLE IF NOT EXISTS questions (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        bookId INTEGER NOT NULL,
        nodeId TEXT,
        parentId INTEGER,
        sortOrder INTEGER NOT NULL DEFAULT 0,
        content TEXT NOT NULL DEFAULT '',
        choices TEXT NOT NULL DEFAULT '[]',
        answer TEXT NOT NULL DEFAULT '[]',
        explanation TEXT NOT NULL DEFAULT '',
        questionType TEXT NOT NULL,
        front TEXT,
        back TEXT,
        format TEXT NOT NULL DEFAULT 'markdown',
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(nodeId) REFERENCES nodes(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(parentId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_questions_bookId ON questions (bookId);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_questions_nodeId ON questions (nodeId);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_questions_parentId ON questions (parentId);',
    );

    // 4. user_answers
    await _createUserAnswers(db, 'user_answers');
    await _indexUserAnswers(db);

    // 5. srs_reviews
    await db.execute('''
      CREATE TABLE IF NOT EXISTS srs_reviews (
        questionId INTEGER NOT NULL PRIMARY KEY,
        bookId INTEGER NOT NULL,
        intervalDays INTEGER NOT NULL,
        easeFactor REAL NOT NULL,
        repetitions INTEGER NOT NULL,
        lapses INTEGER NOT NULL,
        dueDate INTEGER,
        lastReviewed INTEGER,
        reviewState INTEGER NOT NULL,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_srs_reviews_bookId ON srs_reviews (bookId);',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_srs_reviews_dueDate ON srs_reviews (dueDate);',
    );

    // 6. ai_chat_sessions
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ai_chat_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        questionId INTEGER NOT NULL,
        title TEXT,
        createdAt INTEGER NOT NULL,
        lastScrollIndex INTEGER NOT NULL DEFAULT 0,
        lastScrollOffset INTEGER NOT NULL DEFAULT 0,
        lastScrollAtBottom INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_ai_chat_sessions_questionId ON ai_chat_sessions (questionId);',
    );

    // 7. ai_chat_history
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ai_chat_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        sessionId INTEGER NOT NULL,
        text TEXT NOT NULL,
        isUser INTEGER NOT NULL,
        timestamp INTEGER NOT NULL,
        isInterrupted INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY(sessionId) REFERENCES ai_chat_sessions(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_ai_chat_history_sessionId ON ai_chat_history (sessionId);',
    );

    // 8. starred_questions
    await _createStarredQuestions(db);

    // 9. study_sessions
    await _createStudySessions(db, 'study_sessions');
    await _indexStudySessions(db);
  }

  static Future<void> _createUserAnswers(
    DatabaseExecutor db,
    String table,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        questionId INTEGER NOT NULL PRIMARY KEY,
        bookId INTEGER NOT NULL,
        response TEXT,
        isCorrect INTEGER,
        answeredAt INTEGER NOT NULL,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
  }

  static Future<void> _indexUserAnswers(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_user_answers_bookId ON user_answers (bookId);',
    );
  }

  static Future<void> _createStarredQuestions(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS starred_questions (
        questionId INTEGER NOT NULL PRIMARY KEY,
        bookId INTEGER NOT NULL,
        starredAt INTEGER NOT NULL,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_starred_questions_bookId ON starred_questions (bookId);',
    );
  }

  static Future<void> _createStudySessions(
    DatabaseExecutor db,
    String table,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        bookId INTEGER NOT NULL,
        mode TEXT NOT NULL,
        startTime INTEGER NOT NULL,
        lastActiveTime INTEGER NOT NULL,
        currentIndex INTEGER NOT NULL,
        totalQuestions INTEGER NOT NULL,
        isCompleted INTEGER NOT NULL,
        isActive INTEGER NOT NULL,
        answersJson TEXT,
        elapsedSeconds INTEGER NOT NULL DEFAULT 0,
        nodeId TEXT,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
  }

  static Future<void> _indexStudySessions(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS index_study_sessions_bookId_startTime ON study_sessions (bookId, startTime);',
    );
    // One active session per book, mode, and scope (`NULL` node = whole book),
    // so chapter practice never retires whole-book progress (ADR-0017 §2.2).
    await db.execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS index_study_sessions_active ON study_sessions (bookId, mode, IFNULL(nodeId, '')) WHERE isActive = 1;",
    );
  }

  /// v1 → v2: stars move out of `user_answers` and absorb collections, and
  /// practice sessions become scoped by chapter (ADR-0017 §2.7).
  static Future<void> _migrateToV2(DatabaseExecutor db) async {
    await _createStarredQuestions(db);
    await db.execute('''
      INSERT OR IGNORE INTO starred_questions (questionId, bookId, starredAt)
      SELECT questionId, bookId, MIN(starredAt) FROM (
        SELECT questionId, bookId, answeredAt AS starredAt
        FROM user_answers WHERE isMarked = 1
        UNION ALL
        SELECT ci.questionId, q.bookId, ci.addedAt AS starredAt
        FROM collection_items ci INNER JOIN questions q ON q.id = ci.questionId
      )
      GROUP BY questionId
    ''');

    // Rows that only carried a bookmark are not answers.
    await db.execute('''
      DELETE FROM user_answers
      WHERE isMarked = 1 AND isCorrect IS NULL
        AND (response IS NULL OR response = '' OR response = '[]')
    ''');
    await _createUserAnswers(db, 'user_answers_v2');
    await db.execute('''
      INSERT INTO user_answers_v2 (questionId, bookId, response, isCorrect, answeredAt)
      SELECT questionId, bookId, response, isCorrect, answeredAt FROM user_answers
    ''');
    await db.execute('DROP TABLE user_answers');
    await db.execute('ALTER TABLE user_answers_v2 RENAME TO user_answers');
    await _indexUserAnswers(db);

    await db.execute('DROP TABLE collection_items');
    await db.execute('DROP TABLE collections');

    // A collection-scoped session has no v2 scope; it stays as history only.
    await _createStudySessions(db, 'study_sessions_v2');
    await db.execute('''
      INSERT INTO study_sessions_v2 (
        id, bookId, mode, startTime, lastActiveTime, currentIndex,
        totalQuestions, isCompleted, isActive, answersJson, elapsedSeconds, nodeId
      )
      SELECT
        id, bookId, mode, startTime, lastActiveTime, currentIndex,
        totalQuestions, isCompleted,
        CASE WHEN collectionId IS NULL THEN isActive ELSE 0 END,
        answersJson, elapsedSeconds, nodeId
      FROM study_sessions
    ''');
    await db.execute('DROP TABLE study_sessions');
    await db.execute('ALTER TABLE study_sessions_v2 RENAME TO study_sessions');
    await _indexStudySessions(db);
  }

  Future<Map<String, int>> getDatabaseStats() async {
    final db = await database;
    final booksCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM books'),
        ) ??
        0;
    final questionsCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM questions'),
        ) ??
        0;
    final sessionsCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM study_sessions'),
        ) ??
        0;
    final answersCount =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM user_answers'),
        ) ??
        0;
    return {
      'books': booksCount,
      'questions': questionsCount,
      'sessions': sessionsCount,
      'answers': answersCount,
    };
  }

  /// Removes every row while preserving the schema. Used by the explicit
  /// user-initiated "Reset All Data" action, never by an upgrade.
  Future<void> clearAll() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in tablesInDropOrder) {
        await txn.delete(table);
      }
      await txn.delete('sqlite_sequence');
    });
  }
}
