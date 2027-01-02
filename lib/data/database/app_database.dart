import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/test_snapshot.dart';
import 'round_storage.dart';

typedef SchemaMigration = Future<void> Function(DatabaseExecutor db);

/// The installed app cannot safely open a database from a newer release.
final class DatabaseVersionTooNew extends UnsupportedError {
  DatabaseVersionTooNew(int version, int supported)
    : super(
        'Database v$version requires a newer build (supports v$supported).',
      );
}

/// A surviving upgrade image may be the last copy of the learner's records.
/// Do not initialize an empty library or install that image automatically.
final class DatabaseRecoveryRequired implements Exception {
  const DatabaseRecoveryRequired();

  @override
  String toString() => 'Cannot safely open the existing library.';
}

/// Executes ordered, append-only schema migrations.
///
/// The migrator is intentionally independent of [AppDatabase] so that migration
/// chains can be unit-tested without opening the production database.
class SchemaMigrator {
  final Map<int, SchemaMigration> migrations;

  const SchemaMigrator(this.migrations);

  Future<void> migrate(Database db, int fromVersion, int toVersion) async {
    if (toVersion < fromVersion) {
      throw DatabaseVersionTooNew(fromVersion, toVersion);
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
  static const int schemaVersion = 6;

  /// Append-only migration registry, keyed by the version being introduced.
  static const Map<int, SchemaMigration> migrations = {
    2: _migrateToV2,
    3: _migrateToV3,
    4: _migrateToV4,
    5: RoundStorage.migrateToV5,
    6: RoundStorage.migrateToV6,
  };

  /// Shared with `BackupService`, which upgrades older backups in staging.
  static const SchemaMigrator migrator = SchemaMigrator(migrations);

  /// A filesystem copy may fail before SQLite has begun its upgrade.
  /// Keep the original exception and stack available to the caller.
  static bool isStorageFull(Object error) {
    if (error is DatabaseException) {
      // SQLite's low byte is the primary result code (SQLITE_FULL).
      return ((error.getResultCode() ?? 0) & 0xff) == 13;
    }
    if (error is! FileSystemException) return false;
    final code = error.osError?.errorCode;
    if (Platform.isWindows) {
      return code == 39 || code == 112; // HANDLE_DISK_FULL, DISK_FULL
    }
    // POSIX ENOSPC and EDQUOT (Darwin and Linux use different quota codes).
    return code == 28 ||
        code == (Platform.isIOS || Platform.isMacOS ? 69 : 122);
  }

  /// Dropped child-first so foreign-key cascades never fire during a reset.
  static const List<String> tablesInDropOrder = [
    'practice_round_items',
    'answer_attempts',
    'practice_rounds',
    'ai_chat_history',
    'ai_chat_sessions',
    'starred_questions',
    'test_questions',
    'study_sessions',
    'user_answers',
    'questions',
    'nodes',
    'books',
  ];

  final DatabaseFactory? factory;
  final String? path;
  Database? _db;
  bool _suspended = false;

  /// Opens [path] through [factory].
  ///
  /// The factory is injected rather than mutated globally so mobile
  /// (`databaseFactory` from `sqflite`) and desktop (`databaseFactoryFfi`)
  /// coexist without process-wide state.
  AppDatabase({required this.factory, required this.path});

  /// Wraps an already-open database for tests and tooling.
  AppDatabase.attach(Database db) : factory = null, path = null, _db = db;

  bool get isOpen => _db?.isOpen ?? false;

  /// File replacement requires the connection to stay closed until the owner
  /// explicitly resumes it. A failed rollback must never trigger a lazy open
  /// of a partially restored library.
  Future<void> suspend() async {
    _suspended = true;
    await close();
  }

  Future<void> resume() async {
    if (!_suspended) return;
    _db = await _initDatabase();
    _suspended = false;
  }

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
    if (!await databaseFile.exists() || await _UpgradeSnapshot(path).exists()) {
      return false;
    }
    try {
      final probe = await factory!.openDatabase(
        databaseFile.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        if (await probe.getVersion() != 22 || !await _isPreProduction(probe)) {
          return false;
        }
      } finally {
        await probe.close();
      }
    } catch (_) {
      return false;
    }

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

  // Android can create its locale table before the very first onCreate.
  static Future<Set<String>> _userTables(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT GLOB 'sqlite_*' AND name <> 'android_metadata'",
    );
    return {for (final row in tables) row['name'] as String};
  }

  /// ADR-0006 applies to one historical schema. Never infer its identity
  /// from the version number alone. Production v1 added elapsedSeconds.
  static Future<bool> _isPreProduction(Database db) async {
    const expected = {
      'books',
      'nodes',
      'questions',
      'user_answers',
      'srs_reviews',
      'ai_chat_sessions',
      'ai_chat_history',
      'collections',
      'collection_items',
      'study_sessions',
    };
    final names = await _userTables(db);
    if (names.length != expected.length || !names.containsAll(expected)) {
      return false;
    }
    final columns = await db.rawQuery('PRAGMA table_info(study_sessions)');
    return listEquals(columns.map((row) => row['name']).toList(), const [
      'id',
      'bookId',
      'mode',
      'startTime',
      'lastActiveTime',
      'currentIndex',
      'totalQuestions',
      'isCompleted',
      'isActive',
      'answersJson',
      'collectionId',
      'nodeId',
    ]);
  }

  Future<Database> get database async {
    if (_suspended) {
      throw StateError('Library maintenance has not completed.');
    }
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

    final snapshot = path == inMemoryDatabasePath
        ? null
        : _UpgradeSnapshot(path);
    // SQLite will create a missing file as soon as it opens the path.
    // Block that before it can hide an interrupted upgrade.
    await snapshot?.checkSource();
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          final version = await db.getVersion();
          // Changing journal_mode can write to the database. Reject future
          // formats before that step, even though onDowngrade also guards it.
          if (version > schemaVersion) {
            throw DatabaseVersionTooNew(version, schemaVersion);
          }
          if (version < 0 ||
              (version == 0 &&
                  (await snapshot?.exists() == true ||
                      (await _userTables(db)).isNotEmpty))) {
            throw const DatabaseRecoveryRequired();
          }
          await configureConnection(db);
          if (version > 0 && version < schemaVersion) {
            await snapshot?.capture(db);
          }
        },
        onCreate: (db, version) async {
          await createSchema(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          await migrator.migrate(db, oldVersion, newVersion);
        },
        onDowngrade: (db, oldVersion, newVersion) async {
          throw DatabaseVersionTooNew(oldVersion, newVersion);
        },
        onOpen: (db) async {
          // A process can stop between the migration commit and cleanup.
          // Validate the live database before discarding its safety copy.
          if (snapshot != null && await snapshot.exists()) {
            final present = await _userTables(db);
            final check = await db.rawQuery('PRAGMA quick_check');
            if (await db.getVersion() != schemaVersion ||
                !present.containsAll(tablesInDropOrder) ||
                check.length != 1 ||
                check.single.values.first != 'ok') {
              throw const DatabaseRecoveryRequired();
            }
            await snapshot.cleanUp();
          }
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

  /// The package directory belongs to every live book and archived attempt
  /// referencing its content hash. Treat restored paths as untrusted.
  static Future<Set<String>> referencedPackages(DatabaseExecutor db) async {
    final rows = await db.rawQuery('''
      SELECT contentHash FROM books UNION
      SELECT testPackageHash FROM study_sessions WHERE testPackageHash IS NOT NULL
    ''');
    return {
      for (final row in rows)
        if (validPackageId(row['contentHash'] as String))
          row['contentHash'] as String,
    };
  }

  static bool validPackageId(String id) =>
      RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id);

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

    // 5. ai_chat_sessions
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

    // 6. ai_chat_history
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

    // 7. starred_questions
    await _createStarredQuestions(db);

    // 8. study_sessions
    await _createStudySessions(db, 'study_sessions');
    await _indexStudySessions(db);
    await _createTestArchive(db);
    await RoundStorage.createSchema(db);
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
    String table, {
    bool legacy = false,
  }) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        bookId INTEGER ${legacy ? 'NOT NULL' : ''},
        ${legacy ? '' : 'testBookName TEXT, testPackageHash TEXT,'}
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
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE ${legacy ? "CASCADE" : "SET NULL"}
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

  static Future<void> _createTestArchive(DatabaseExecutor db) async {
    // Keep each question in a separate row to avoid reading an entire paper
    // into a single SQLite cursor cell. Order lives in answersJson.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS test_questions (
        sessionId INTEGER NOT NULL REFERENCES study_sessions(id) ON DELETE CASCADE,
        questionId INTEGER NOT NULL,
        payload TEXT NOT NULL,
        PRIMARY KEY (sessionId, questionId)
      )
    ''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS delete_book_sessions BEFORE DELETE ON books
      BEGIN
        DELETE FROM study_sessions WHERE bookId = OLD.id
          AND (mode <> 'Test' OR isCompleted = 0);
      END
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_test_package ON study_sessions(testPackageHash)
      WHERE testPackageHash IS NOT NULL
    ''');
  }

  static Future<void> _migrateToV4(DatabaseExecutor db) async {
    await _createStudySessions(db, 'study_sessions_v4');
    await db.execute('''
      INSERT INTO study_sessions_v4 (
        id, bookId, mode, startTime, lastActiveTime, currentIndex, totalQuestions,
        isCompleted, isActive, answersJson, elapsedSeconds, nodeId,
        testBookName, testPackageHash
      )
      SELECT s.id, s.bookId, s.mode, s.startTime, s.lastActiveTime, s.currentIndex,
        s.totalQuestions, s.isCompleted, s.isActive, s.answersJson, s.elapsedSeconds, s.nodeId,
        COALESCE(NULLIF(TRIM(b.name), ''), b.sourceName), b.contentHash
      FROM study_sessions s LEFT JOIN books b ON s.mode = 'Test' AND b.id = s.bookId
    ''');
    await db.execute('DROP TABLE study_sessions');
    await db.execute('ALTER TABLE study_sessions_v4 RENAME TO study_sessions');
    await _indexStudySessions(db);
    await _createTestArchive(db);

    // Legacy attempts only recorded ids. Never substitute a different book's
    // question when the original is unavailable.
    var cursor = 0;
    while (true) {
      final sessions = await db.query(
        'study_sessions',
        columns: ['id', 'bookId', 'answersJson'],
        where: "mode = 'Test' AND id > ?",
        whereArgs: [cursor],
        orderBy: 'id',
        limit: 50,
      );
      if (sessions.isEmpty) break;
      for (final session in sessions) {
        cursor = session['id'] as int;
        final ids = TestSnapshot.decode(session['answersJson'] as String?)
            .map((e) => e.questionId)
            .toSet()
            .toList();
        for (var start = 0; start < ids.length; start += 400) {
          final chunk = ids.skip(start).take(400).toList();
          final rows = await db.rawQuery(
            '''
            SELECT q.*, p.content AS parentContent FROM questions q
            LEFT JOIN questions p ON p.id = q.parentId AND p.bookId = q.bookId
            WHERE q.bookId = ? AND q.id IN (${List.filled(chunk.length, '?').join(',')})
          ''',
            [session['bookId'], ...chunk],
          );
          final batch = db.batch();
          for (final row in rows) {
            batch.insert(
              'test_questions',
              TestSnapshot.questionRow(cursor, row),
            );
          }
          await batch.commit(noResult: true);
        }
      }
    }
  }

  // SQLite drops the table's indexes with it. Practice answers and stars
  // are independent and remain the only sources of review membership.
  static Future<void> _migrateToV3(DatabaseExecutor db) =>
      db.execute('DROP TABLE IF EXISTS srs_reviews');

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
    await _createStudySessions(db, 'study_sessions_v2', legacy: true);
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
          await db.rawQuery('''
            SELECT (SELECT COUNT(*) FROM study_sessions WHERE mode = 'Test')
                   + (SELECT COUNT(*) FROM practice_rounds)
          '''),
        ) ??
        0;
    final answersCount =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${RoundStorage.effectiveAttempts}',
          ),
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
    final path = this.path;
    if (path != null && path != inMemoryDatabasePath) {
      // A reset must also remove any private copies left by a failed cleanup.
      await _UpgradeSnapshot(path).cleanUp(strict: true);
    }
    await db.transaction((txn) async {
      for (final table in tablesInDropOrder) {
        await txn.delete(table);
      }
      await txn.delete('sqlite_sequence');
    });
  }
}

/// Keep the original .pre-v5 name across upgrades so an interrupted older
/// upgrade is still detected. Only verified images graduate from .tmp.
final class _UpgradeSnapshot {
  final File source;
  final File rollback;
  final File staged;

  _UpgradeSnapshot(String path)
    : source = File(path),
      rollback = File('$path.pre-v5'),
      staged = File('$path.pre-v5.tmp');

  Future<void> checkSource() async {
    if (await source.exists() && await source.length() > 0) return;
    if (await exists()) throw const DatabaseRecoveryRequired();
    for (final suffix in ['-wal', '-journal']) {
      final journal = File('${source.path}$suffix');
      if (await journal.exists() && await journal.length() > 0) {
        throw const DatabaseRecoveryRequired();
      }
    }
  }

  Future<bool> exists() async =>
      await rollback.exists() || await staged.exists();

  Future<void> cleanUp({bool strict = false}) async {
    await _delete(staged, strict: strict);
    await _delete(rollback, strict: strict);
  }

  static Future<void> _delete(File file, {bool strict = false}) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // After commit the database is usable. Retry cleanup on the next open.
      if (strict) rethrow;
    }
  }

  Future<bool> _matches(File image) async {
    if (!await image.exists() ||
        await image.length() != await source.length()) {
      return false;
    }
    final copy = await image.open();
    try {
      // Compare bounded chunks so a large library does not have to be
      // allocated in memory or hashed twice during a cold start.
      await for (final chunk in source.openRead()) {
        if (!listEquals(chunk, await copy.read(chunk.length))) return false;
      }
      return true;
    } finally {
      await copy.close();
    }
  }

  /// During startup no app screen owns the connection yet. Fold WAL frames
  /// into the main file before copying, then hold the SQLite writer lock
  /// throughout the copy. This also works on devices without VACUUM INTO.
  /// SQLite rolls back failed upgrades. In that case keep the original image
  /// as a second recovery option and never overwrite the live database.
  Future<void> capture(Database db) async {
    // Drivers differ in how they label the three checkpoint columns. The
    // physical WAL check under the writer lock is authoritative even if this
    // SQLite build returns no status row.
    final rows = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    final status = rows.firstOrNull?.values.toList();
    if (status != null &&
        status.length == 3 &&
        (status[0] != 0 || status[1] != status[2])) {
      throw StateError('Cannot checkpoint before practice history upgrade');
    }
    try {
      await db.transaction((txn) async {
        final wal = File('${db.path}-wal');
        if (await wal.exists() && await wal.length() > 0) {
          throw StateError('Database changed during upgrade preparation');
        }
        final integrity = await txn.rawQuery('PRAGMA integrity_check');
        if (integrity.length != 1 || integrity.single.values.first != 'ok') {
          throw const DatabaseRecoveryRequired();
        }
        // A retry after an interrupted copy or a failed migration should
        // not require room for two complete snapshots. Reuse only an exact
        // match, since another app version could have written more answers.
        if (await _matches(rollback)) return;
        if (await staged.exists()) await staged.delete();
        await source.copy(staged.path);
        final copy = await staged.open(mode: FileMode.append);
        try {
          await copy.flush();
        } finally {
          await copy.close();
        }
        if (!await _matches(staged)) {
          throw StateError('Incomplete database snapshot');
        }
        await staged.rename(rollback.path);
      }, exclusive: true);
    } finally {
      // A failed cleanup must never hide the original disk or SQLite error.
      await _delete(staged);
    }
  }
}
