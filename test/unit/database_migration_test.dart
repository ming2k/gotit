import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fixtures/schema_v1.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  test('runs every migration in order and preserves existing rows', () async {
    final dir = await Directory.systemTemp.createTemp('gotit_migration_');
    final path = p.join(dir.path, 'migration.db');
    final calls = <int>[];

    var db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => createSchemaV1(db),
      ),
    );
    await db.insert('books', {
      'contentHash': 'migration-book',
      'sourceName': 'migration.ezp',
      'name': 'Migration Book',
      'totalQuestions': 0,
      'totalNodes': 0,
      'sortOrder': 0,
      'createdAt': 1,
      'updatedAt': 1,
    });
    await db.close();

    const migrator = SchemaMigrator({2: _addSecondColumn, 3: _addThirdColumn});

    db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onUpgrade: (db, oldVersion, newVersion) async {
          calls.addAll([oldVersion, newVersion]);
          await migrator.migrate(db, oldVersion, newVersion);
        },
      ),
    );

    expect(calls, [1, 3]);
    final rows = await db.query('books');
    expect(rows, hasLength(1));
    expect(rows.single['name'], 'Migration Book');
    expect(rows.single['secondColumn'], 1);
    expect(rows.single['thirdColumn'], 1);

    await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'missing migration fails instead of silently skipping a version',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) => AppDatabase.createSchema(db),
        ),
      );

      await expectLater(
        const SchemaMigrator({}).migrate(db, 1, 2),
        throwsA(isA<StateError>()),
      );

      await db.close();
    },
  );

  test('downgrade is rejected and never deletes data', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => createSchemaV1(db),
      ),
    );

    await expectLater(
      const SchemaMigrator({2: _addSecondColumn}).migrate(db, 3, 1),
      throwsA(isA<UnsupportedError>()),
    );

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'books'",
    );
    expect(tables, isNotEmpty);

    await db.close();
  });

  test('discards exactly the known pre-production v22 database', () async {
    final dir = await Directory.systemTemp.createTemp('gotit_legacy_');
    addTearDown(() => dir.delete(recursive: true));
    final legacyPath = p.join(dir.path, 'legacy.db');

    final legacy = await databaseFactory.openDatabase(
      legacyPath,
      options: OpenDatabaseOptions(
        version: 22,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    await legacy.close();

    expect(
      await AppDatabase(
        factory: databaseFactoryFfi,
        path: legacyPath,
      ).discardPreProductionDatabase(),
      isTrue,
    );
    expect(await File(legacyPath).exists(), isFalse);
  });

  test('does not discard a current production database', () async {
    final dir = await Directory.systemTemp.createTemp('gotit_current_');
    addTearDown(() => dir.delete(recursive: true));
    final currentPath = p.join(dir.path, 'current.db');

    final current = await databaseFactory.openDatabase(
      currentPath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    await current.close();

    expect(
      await AppDatabase(
        factory: databaseFactoryFfi,
        path: currentPath,
      ).discardPreProductionDatabase(),
      isFalse,
    );
    expect(await File(currentPath).exists(), isTrue);
  });

  test('baseline schema includes every required table', () async {
    final db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );

    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((row) => row['name'] as String).toSet();

    for (final table in AppDatabase.tablesInDropOrder) {
      expect(names, contains(table), reason: 'missing table $table');
    }

    await db.close();
  });

  group('production schema upgrades', () {
    late Directory dir;
    late String path;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('gotit_upgrade_');
      path = p.join(dir.path, 'quiz.db');
    });

    tearDown(() => dir.delete(recursive: true));

    Future<void> seedV1() async {
      final db = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onConfigure: AppDatabase.configureConnection,
          onCreate: (db, version) => createSchemaV1(db),
        ),
      );
      await db.insert('books', {
        'id': 1,
        'contentHash': 'v1-book',
        'sourceName': 'v1.ezp',
        'totalQuestions': 5,
        'createdAt': 1,
        'updatedAt': 1,
      });
      for (var id = 1; id <= 5; id++) {
        await db.insert('questions', {
          'id': id,
          'bookId': 1,
          'content': 'Q$id',
          'questionType': 'fill_blank',
        });
      }
      Future<void> answer(
        int questionId, {
        required String response,
        int? isCorrect,
        int isMarked = 0,
        int everWrong = 0,
        required int at,
      }) => db.insert('user_answers', {
        'questionId': questionId,
        'bookId': 1,
        'response': response,
        'isCorrect': isCorrect,
        'everWrong': everWrong,
        'isMarked': isMarked,
        'answeredAt': at,
      });
      await answer(1, response: '["A"]', isCorrect: 1, at: 10);
      await answer(2, response: '["B"]', isCorrect: 0, isMarked: 1, at: 200);
      // Bookmark-only row: no response, ungraded.
      await answer(3, response: '[]', isMarked: 1, at: 300);
      // Revealed flashcard: also ungraded, but not bookmarked.
      await answer(4, response: '[]', at: 400);

      await db.insert('collections', {
        'id': 1,
        'bookId': 1,
        'kind': 'custom',
        'behavior': 'manual',
        'name': 'Hard ones',
        'sortOrder': 0,
        'createdAt': 1,
      });
      await db.insert('collection_items', {
        'collectionId': 1,
        'questionId': 5,
        'position': 0,
        'addedAt': 500,
      });
      await db.insert('collection_items', {
        'collectionId': 1,
        'questionId': 2,
        'position': 1,
        'addedAt': 100,
      });

      Map<String, Object?> session(
        int id, {
        required String mode,
        required int isActive,
        int? collectionId,
        String? answersJson,
      }) => {
        'id': id,
        'bookId': 1,
        'mode': mode,
        'startTime': id,
        'lastActiveTime': id,
        'currentIndex': 0,
        'totalQuestions': 5,
        'isCompleted': answersJson == null ? 0 : 1,
        'isActive': isActive,
        'answersJson': answersJson,
        'elapsedSeconds': 7,
        'collectionId': collectionId,
      };
      await db.insert(
        'study_sessions',
        session(1, mode: 'Practice', isActive: 0),
      );
      await db.insert(
        'study_sessions',
        session(2, mode: 'Practice', isActive: 1, collectionId: 1),
      );
      await db.insert(
        'study_sessions',
        session(3, mode: 'Test', isActive: 0, answersJson: '[]'),
      );
      await db.close();
    }

    Future<Database> openCurrent() =>
        AppDatabase(factory: databaseFactoryFfi, path: path).database;

    Future<Database> openVersion(int version) => databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: AppDatabase.configureConnection,
        onUpgrade: AppDatabase.migrator.migrate,
      ),
    );

    test('v2 to v3 drops only schedules and their indexes', () async {
      await seedV1();
      final old = await openVersion(2);
      await old.insert('srs_reviews', {
        'questionId': 1,
        'bookId': 1,
        'intervalDays': 1,
        'easeFactor': 2.5,
        'repetitions': 1,
        'lapses': 0,
        'reviewState': 2,
      });
      final tables = await _tableNames(old);
      expect(tables.remove('srs_reviews'), isTrue);
      final before = {
        for (final table in tables)
          table: await old.query(table, orderBy: 'rowid'),
      };
      await old.close();

      final db = await openVersion(3);
      addTearDown(db.close);
      expect(await _tableNames(db), tables);
      expect(
        await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE tbl_name = 'srs_reviews'",
        ),
        isEmpty,
      );
      for (final table in tables) {
        expect(
          await db.query(table, orderBy: 'rowid'),
          before[table],
          reason: table,
        );
      }
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });

    test('v3 archives submitted papers before the source book can be removed', () async {
      await seedV1();
      final old = await openVersion(3);
      await old.update('questions', {'parentId': 1}, where: 'id = 2');
      const answers =
          '[{"questionId":2,"responses":["A"],"isCorrect":true},{"questionId":4}]';
      await old.update('study_sessions', {
        'answersJson': answers,
        'totalQuestions': 2,
      }, where: 'id = 3');
      await old.close();
      final db = await openCurrent();
      addTearDown(db.close);
      await db.delete('books');
      final repo = StudySessionRepository(AppDatabase.attach(db));
      final session = (await repo.getAllCompletedTests()).single;
      expect(session.answersJson, answers);
      expect(session.testBookName, 'v1.ezp');
      expect(session.testPackageHash, 'v1-book');
      final paper = await repo.getTestQuestions(session.id);
      expect(paper[2]!.content, 'Q2');
      expect(paper[2]!.parentContent, 'Q1');
      expect(paper[4]!.content, 'Q4');
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    });

    test('moves bookmarks and collections into starred_questions', () async {
      await seedV1();
      final db = await openCurrent();
      addTearDown(db.close);

      expect(await db.getVersion(), AppDatabase.schemaVersion);
      final stars = await db.query('starred_questions', orderBy: 'questionId');
      expect(
        {for (final r in stars) r['questionId']: r['starredAt']},
        {2: 100, 3: 300, 5: 500},
      );
      expect(stars.every((r) => r['bookId'] == 1), isTrue);

      final tables = await _tableNames(db);
      expect(tables, isNot(contains('collections')));
      expect(tables, isNot(contains('collection_items')));
    });

    test('drops bookmark-only answers and the mark columns', () async {
      await seedV1();
      final db = await openCurrent();
      addTearDown(db.close);

      final answers = await db.query('user_answers', orderBy: 'questionId');
      expect(answers.map((r) => r['questionId']), [1, 2, 4]);
      expect(answers.map((r) => r['isCorrect']), [1, 0, null]);
      expect(answers.first.keys, isNot(contains('isMarked')));
      expect(answers.first.keys, isNot(contains('everWrong')));
    });

    test('keeps sessions but retires collection-scoped ones', () async {
      await seedV1();
      final db = await openCurrent();
      addTearDown(db.close);

      final sessions = await db.query('study_sessions', orderBy: 'id');
      expect(sessions.map((r) => r['id']), [1, 2, 3]);
      expect(sessions.map((r) => r['isActive']), [0, 0, 0]);
      expect(sessions[2]['answersJson'], '[]');
      expect(sessions[2]['elapsedSeconds'], 7);
      expect(sessions.first.keys, isNot(contains('collectionId')));

      // AUTOINCREMENT continues after the rebuild.
      final next = await db.insert('study_sessions', {
        'bookId': 1,
        'mode': 'Practice',
        'startTime': 9,
        'lastActiveTime': 9,
        'currentIndex': 0,
        'totalQuestions': 5,
        'isCompleted': 0,
        'isActive': 1,
      });
      expect(next, greaterThan(3));
    });

    test('active sessions are unique per book, mode, and chapter', () async {
      await seedV1();
      final db = await openCurrent();
      addTearDown(db.close);
      await db.insert('nodes', {
        'id': 'ch1',
        'bookId': 1,
        'sortOrder': 0,
        'depth': 0,
      });

      Map<String, Object?> active(String? nodeId) => {
        'bookId': 1,
        'mode': 'Practice',
        'startTime': 1,
        'lastActiveTime': 1,
        'currentIndex': 0,
        'totalQuestions': 5,
        'isCompleted': 0,
        'isActive': 1,
        'nodeId': nodeId,
      };
      await db.insert('study_sessions', active(null));
      await db.insert('study_sessions', active('ch1'));
      await expectLater(
        db.insert('study_sessions', active(null)),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.insert('study_sessions', active('ch1')),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('upgraded schema matches a clean install', () async {
      await seedV1();
      final upgraded = await openCurrent();
      addTearDown(upgraded.close);
      final fresh = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onConfigure: AppDatabase.configureConnection,
          onCreate: (db, version) => AppDatabase.createSchema(db),
        ),
      );
      addTearDown(fresh.close);

      expect(await _describeSchema(upgraded), await _describeSchema(fresh));
      expect((await upgraded.rawQuery('PRAGMA foreign_key_check')), isEmpty);
    });
  });
}

Future<Set<String>> _tableNames(Database db) async {
  final rows = await db.rawQuery(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT LIKE 'sqlite_%'",
  );
  return {for (final row in rows) row['name'] as String};
}

/// Columns, indexes, and foreign keys of every table, independent of the DDL
/// text (a renamed table keeps a quoted name in `sqlite_master.sql`).
Future<Map<String, Object>> _describeSchema(Database db) async {
  final schema = <String, Object>{};
  for (final table in (await _tableNames(db)).toList()..sort()) {
    final indexes = await db.rawQuery('PRAGMA index_list("$table")');
    schema[table] = {
      'columns': [
        for (final c in await db.rawQuery('PRAGMA table_info("$table")'))
          '${c['name']} ${c['type']} notnull=${c['notnull']} '
              'default=${c['dflt_value']} pk=${c['pk']}',
      ],
      'indexes': {
        for (final i in indexes)
          if (!(i['name'] as String).startsWith('sqlite_autoindex'))
            '${i['name']} unique=${i['unique']} partial=${i['partial']}',
      },
      'foreignKeys': {
        for (final f in await db.rawQuery('PRAGMA foreign_key_list("$table")'))
          '${f['from']}->${f['table']}.${f['to']} ${f['on_delete']}',
      },
    };
  }
  return schema;
}

Future<void> _addSecondColumn(DatabaseExecutor db) async {
  await db.execute(
    'ALTER TABLE books ADD COLUMN secondColumn INTEGER NOT NULL DEFAULT 1;',
  );
}

Future<void> _addThirdColumn(DatabaseExecutor db) async {
  await db.execute(
    'ALTER TABLE books ADD COLUMN thirdColumn INTEGER NOT NULL DEFAULT 1;',
  );
}
