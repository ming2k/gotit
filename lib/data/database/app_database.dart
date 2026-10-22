import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  static const String databaseName = 'quiz.db';
  static const int databaseVersion = 21;

  static AppDatabase? _instance;
  Database? _db;

  AppDatabase._();

  static AppDatabase get instance => _instance ??= AppDatabase._();

  /// Allows supplying an existing or mock database (e.g., in unit tests)
  static void setMockInstance(Database mockDb) {
    final appDb = AppDatabase._();
    appDb._db = mockDb;
    _instance = appDb;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final path = p.join(databasesPath, databaseName);

    return await openDatabase(
      path,
      version: databaseVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON;');
      },
      onCreate: (db, version) async {
        await createSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Full schema migration or recreate if needed
        await createSchema(db);
      },
    );
  }

  static Future<void> createSchema(DatabaseExecutor db) async {
    // 1. books
    await db.execute('''
      CREATE TABLE IF NOT EXISTS books (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        filename TEXT NOT NULL,
        name TEXT,
        description TEXT,
        totalQuestions INTEGER NOT NULL,
        totalNodes INTEGER NOT NULL,
        sortOrder INTEGER NOT NULL,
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
        questionCount INTEGER NOT NULL,
        sortOrder INTEGER NOT NULL,
        depth INTEGER NOT NULL,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_nodes_bookId ON nodes (bookId);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_nodes_parentId ON nodes (parentId);');

    // 3. questions
    await db.execute('''
      CREATE TABLE IF NOT EXISTS questions (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        bookId INTEGER NOT NULL,
        nodeId TEXT,
        parentId INTEGER,
        content TEXT,
        choices TEXT,
        answer TEXT,
        explanation TEXT,
        questionType TEXT NOT NULL,
        frontTemplate TEXT,
        backTemplate TEXT,
        format TEXT NOT NULL DEFAULT 'markdown',
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(nodeId) REFERENCES nodes(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_questions_bookId ON questions (bookId);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_questions_nodeId ON questions (nodeId);');

    // 4. user_answers
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_answers (
        questionId INTEGER NOT NULL PRIMARY KEY,
        bookId INTEGER NOT NULL,
        selected TEXT,
        isCorrect INTEGER,
        markedWrong INTEGER NOT NULL,
        isMarked INTEGER NOT NULL,
        timestamp INTEGER NOT NULL,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_user_answers_bookId ON user_answers (bookId);');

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
    await db.execute('CREATE INDEX IF NOT EXISTS index_srs_reviews_bookId ON srs_reviews (bookId);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_srs_reviews_dueDate ON srs_reviews (dueDate);');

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
    await db.execute('CREATE INDEX IF NOT EXISTS index_ai_chat_sessions_questionId ON ai_chat_sessions (questionId);');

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
    await db.execute('CREATE INDEX IF NOT EXISTS index_ai_chat_history_sessionId ON ai_chat_history (sessionId);');

    // 8. collections
    await db.execute('''
      CREATE TABLE IF NOT EXISTS collections (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        bookId INTEGER NOT NULL,
        kind TEXT NOT NULL,
        behavior TEXT NOT NULL,
        name TEXT NOT NULL,
        description TEXT,
        config TEXT,
        sortOrder INTEGER NOT NULL,
        createdAt INTEGER NOT NULL,
        updatedAt INTEGER,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_collections_bookId ON collections (bookId);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_collections_kind ON collections (kind);');

    // 9. collection_items
    await db.execute('''
      CREATE TABLE IF NOT EXISTS collection_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
        collectionId INTEGER NOT NULL,
        questionId INTEGER NOT NULL,
        position INTEGER NOT NULL,
        addedAt INTEGER NOT NULL,
        FOREIGN KEY(collectionId) REFERENCES collections(id) ON UPDATE NO ACTION ON DELETE CASCADE,
        FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_collection_items_collectionId ON collection_items (collectionId);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_collection_items_questionId ON collection_items (questionId);');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS index_collection_items_collectionId_questionId ON collection_items (collectionId, questionId);');

    // 10. study_sessions
    await db.execute('''
      CREATE TABLE IF NOT EXISTS study_sessions (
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
        collectionId INTEGER,
        nodeId TEXT,
        FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS index_study_sessions_bookId_mode_isActive ON study_sessions (bookId, mode, isActive);');
    await db.execute('CREATE INDEX IF NOT EXISTS index_study_sessions_bookId_startTime ON study_sessions (bookId, startTime);');
  }

  Future<Map<String, int>> getDatabaseStats() async {
    final db = await database;
    final booksCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM books')) ?? 0;
    final questionsCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM questions')) ?? 0;
    final sessionsCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM study_sessions')) ?? 0;
    final answersCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM user_answers')) ?? 0;
    return {
      'books': booksCount,
      'questions': questionsCount,
      'sessions': sessionsCount,
      'answers': answersCount,
    };
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('study_sessions');
      await txn.delete('collection_items');
      await txn.delete('collections');
      await txn.delete('ai_chat_history');
      await txn.delete('ai_chat_sessions');
      await txn.delete('srs_reviews');
      await txn.delete('user_answers');
      await txn.delete('questions');
      await txn.delete('nodes');
      await txn.delete('books');
    });
  }
}
