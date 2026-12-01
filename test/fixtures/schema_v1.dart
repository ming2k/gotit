import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Frozen copy of the production v1 schema (`AppDatabase.createSchema` as
/// shipped in 1.0.x). Migration tests build a v1 database from it and upgrade
/// it; it must never change.
Future<void> createSchemaV1(DatabaseExecutor db) async {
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
  await db.execute('''
    CREATE TABLE IF NOT EXISTS user_answers (
      questionId INTEGER NOT NULL PRIMARY KEY,
      bookId INTEGER NOT NULL,
      response TEXT,
      isCorrect INTEGER,
      everWrong INTEGER NOT NULL DEFAULT 0,
      isMarked INTEGER NOT NULL DEFAULT 0,
      answeredAt INTEGER NOT NULL,
      FOREIGN KEY(questionId) REFERENCES questions(id) ON UPDATE NO ACTION ON DELETE CASCADE,
      FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
    );
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_user_answers_bookId ON user_answers (bookId);',
  );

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

  // 8. collections (bookId NULL => global collection)
  await db.execute('''
    CREATE TABLE IF NOT EXISTS collections (
      id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
      bookId INTEGER,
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
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_collections_bookId ON collections (bookId);',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_collections_kind ON collections (kind);',
  );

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
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_collection_items_collectionId ON collection_items (collectionId);',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_collection_items_questionId ON collection_items (questionId);',
  );
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS index_collection_items_collectionId_questionId ON collection_items (collectionId, questionId);',
  );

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
      elapsedSeconds INTEGER NOT NULL DEFAULT 0,
      collectionId INTEGER,
      nodeId TEXT,
      FOREIGN KEY(bookId) REFERENCES books(id) ON UPDATE NO ACTION ON DELETE CASCADE
    );
  ''');
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_study_sessions_bookId_mode_isActive ON study_sessions (bookId, mode, isActive);',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS index_study_sessions_bookId_startTime ON study_sessions (bookId, startTime);',
  );
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS index_study_sessions_active ON study_sessions (bookId, mode) WHERE isActive = 1;',
  );
}
