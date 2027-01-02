import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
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
        onCreate: (db, version) async {
          // v22 immediately preceded the production v1 schema.
          await createSchemaV1(db);
          await db.execute(
            'ALTER TABLE study_sessions DROP COLUMN elapsedSeconds',
          );
        },
      ),
    );
    await legacy.close();

    final app = AppDatabase(factory: databaseFactoryFfi, path: legacyPath);
    final image = await File(legacyPath).copy('$legacyPath.pre-v5');
    expect(await app.discardPreProductionDatabase(), isFalse);
    expect(await File(legacyPath).exists(), isTrue);
    await image.delete();
    expect(await app.discardPreProductionDatabase(), isTrue);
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

    test('a newer release is rejected before journal mode changes', () async {
      final newer = await databaseFactory.openDatabase(path);
      await newer.rawQuery('PRAGMA journal_mode = DELETE');
      await newer.execute('CREATE TABLE future_data (id INTEGER)');
      await newer.insert('future_data', {'id': 7});
      await newer.setVersion(AppDatabase.schemaVersion + 1);
      await newer.close();
      final before = await File(path).readAsBytes();
      final app = AppDatabase(factory: databaseFactoryFfi, path: path);
      expect(await app.discardPreProductionDatabase(), isFalse);
      await expectLater(app.database, throwsA(isA<DatabaseVersionTooNew>()));
      expect(app.isOpen, isFalse);
      expect(await File(path).readAsBytes(), before);
      expect(await File('$path.pre-v5').exists(), isFalse);
    });

    test(
      'a production database reporting version 22 is never discarded',
      () async {
        await seedV1();
        final old = await databaseFactory.openDatabase(path);
        await old.setVersion(22);
        await old.close();
        final app = AppDatabase(factory: databaseFactoryFfi, path: path);
        expect(await app.discardPreProductionDatabase(), isFalse);
        await expectLater(app.database, throwsA(isA<DatabaseVersionTooNew>()));
        final db = await databaseFactory.openDatabase(path);
        addTearDown(db.close);
        expect(await db.query('user_answers'), hasLength(4));
      },
    );

    test(
      'an orphaned WAL cannot be overwritten by a new empty library',
      () async {
        final wal = await File('$path-wal').writeAsBytes([1, 2, 3]);
        await expectLater(
          openCurrent(),
          throwsA(isA<DatabaseRecoveryRequired>()),
        );
        expect(await File(path).exists(), isFalse);
        expect(await wal.readAsBytes(), [1, 2, 3]);
      },
    );

    test('Android locale metadata permits first-time initialization', () async {
      final locale = await databaseFactory.openDatabase(path);
      await locale.execute('CREATE TABLE android_metadata (locale TEXT)');
      await locale.insert('android_metadata', {'locale': 'zh_CN'});
      await locale.close();
      final db = await openCurrent();
      addTearDown(db.close);
      expect(await db.getVersion(), AppDatabase.schemaVersion);
      expect(await _tableNames(db), containsAll(AppDatabase.tablesInDropOrder));
      expect((await db.query('android_metadata')).single['locale'], 'zh_CN');
    });

    test('never replaces an unversioned library with a fresh schema', () async {
      await seedV1();
      final unversioned = await databaseFactory.openDatabase(path);
      await unversioned.setVersion(0);
      await unversioned.close();
      await expectLater(
        openCurrent(),
        throwsA(isA<DatabaseRecoveryRequired>()),
      );
      final db = await databaseFactory.openDatabase(path);
      addTearDown(db.close);
      expect(await db.getVersion(), 0);
      expect(await db.query('user_answers'), hasLength(4));
      expect(await _tableNames(db), isNot(contains('practice_rounds')));
    });

    test(
      'a missing or empty live file never displaces the only backup',
      () async {
        await seedV1();
        final image = await File(path).rename('$path.pre-v5');
        final bytes = await image.readAsBytes();
        await expectLater(
          openCurrent(),
          throwsA(isA<DatabaseRecoveryRequired>()),
        );
        expect(await File(path).exists(), isFalse);
        await File(path).create();
        await expectLater(
          openCurrent(),
          throwsA(isA<DatabaseRecoveryRequired>()),
        );
        expect(await File(path).length(), 0);
        expect(await image.readAsBytes(), bytes);
      },
    );

    test(
      'interrupted cleanup only removes private images after a valid open',
      () async {
        await seedV1();
        final bytes = await File(path).readAsBytes();
        final db = await openCurrent();
        await db.close();
        final image = await File('$path.pre-v5').writeAsBytes(bytes);
        final partial = await File('$path.pre-v5.tmp').writeAsBytes([1]);
        final app = AppDatabase(factory: databaseFactoryFfi, path: path);
        addTearDown(app.close);
        final reopened = await app.database;
        expect(await reopened.query('answer_attempts'), hasLength(3));
        expect(await image.exists(), isFalse);
        expect(await partial.exists(), isFalse);

        // Simulate a previous cleanup that failed while files were in use.
        await image.writeAsBytes(bytes);
        await partial.writeAsBytes([1]);
        await app.clearAll();
        expect(await image.exists(), isFalse);
        expect(await partial.exists(), isFalse);
        await app.close();
        expect(await (await app.database).query('books'), isEmpty);
      },
    );

    test('an incomplete v5 schema cannot retire the previous image', () async {
      await seedV1();
      final image = await File(path).copy('$path.pre-v5');
      final db = await databaseFactory.openDatabase(path);
      await db.setVersion(AppDatabase.schemaVersion);
      await db.close();
      await expectLater(
        openCurrent(),
        throwsA(isA<DatabaseRecoveryRequired>()),
      );
      expect(await image.exists(), isTrue);
    });

    test('interrupted v4 WAL is checkpointed into the recovery copy', () async {
      await seedV1();
      final old = await openVersion(4);
      await old.rawQuery('PRAGMA wal_autocheckpoint = 0');
      await old.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await old.update('user_answers', {
        'answeredAt': 999,
      }, where: 'questionId = 1');
      await old.execute('CREATE TABLE practice_round_items (invalid INTEGER)');
      // Capture only the durable main + WAL files before closing the writer.
      // A new process must rebuild its own shared-memory index.
      final main = await File(path).readAsBytes();
      final wal = await File('$path-wal').readAsBytes();
      expect(wal, isNotEmpty);
      await old.close();
      await File(path).writeAsBytes(main);
      await File('$path-wal').writeAsBytes(wal);
      await File('$path.pre-v5.tmp').writeAsBytes([1, 2]);
      await expectLater(openCurrent(), throwsA(isA<DatabaseException>()));
      expect(await File('$path.pre-v5.tmp').exists(), isFalse);
      for (final name in ['$path.pre-v5', path]) {
        final original = await databaseFactory.openDatabase(name);
        expect(await original.getVersion(), 4);
        final rows = await original.query(
          'user_answers',
          where: 'questionId = 1',
        );
        expect(rows.single['answeredAt'], 999);
        if (name == path) {
          await original.execute('DROP TABLE practice_round_items');
        }
        await original.close();
      }
      final upgraded = await openCurrent();
      addTearDown(upgraded.close);
      final attempts = await upgraded.query(
        'answer_attempts',
        where: 'questionId = 1',
      );
      expect(attempts.single['answeredAt'], 999);
      expect(await File('$path.pre-v5').exists(), isFalse);
    });

    test(
      'an interrupted copy preserves the last good image and live answers',
      () async {
        await seedV1();
        final old = await openVersion(4);
        await old.close();
        final image = await File(path).copy('$path.pre-v5');
        final original = await image.readAsBytes();
        final updated = await openVersion(4);
        await updated.update('user_answers', {
          'response': '["C"]',
        }, where: 'questionId = 1');
        await updated.close();
        expect(await File(path).length(), original.length);
        final app = AppDatabase(factory: databaseFactoryFfi, path: path);
        addTearDown(app.close);
        await expectLater(
          IOOverrides.runWithIOOverrides(() => app.database, _FullDisk(path)),
          throwsA(
            isA<FileSystemException>().having(
              AppDatabase.isStorageFull,
              'storage full',
              isTrue,
            ),
          ),
        );
        expect(app.isOpen, isFalse);
        expect(await image.readAsBytes(), original);
        expect(await File('$path.pre-v5.tmp').exists(), isFalse);
        final live = await databaseFactory.openDatabase(path);
        expect(await live.getVersion(), 4);
        expect(await _tableNames(live), isNot(contains('practice_rounds')));
        expect(
          (await live.query(
            'user_answers',
            where: 'questionId = 1',
          )).single['response'],
          '["C"]',
        );
        await live.close();
        final db = await app.database;
        expect(
          (await db.query(
            'answer_attempts',
            where: 'questionId = 1',
          )).single['response'],
          '["C"]',
        );
        expect(await image.exists(), isFalse);
      },
    );

    test(
      'retries with an identical image do not need another full copy',
      () async {
        await seedV1();
        final old = await openVersion(4);
        await old.close();
        await File(path).copy('$path.pre-v5');
        final db = await IOOverrides.runWithIOOverrides(
          openCurrent,
          _FullDisk(path),
        );
        addTearDown(db.close);
        expect(await db.query('answer_attempts'), hasLength(3));
        expect(await File('$path.pre-v5').exists(), isFalse);
      },
    );

    test(
      'SQLite full is distinguishable from unrelated I/O failures',
      () async {
        final db = await databaseFactory.openDatabase(path);
        addTearDown(db.close);
        await db.execute('CREATE TABLE payload (bytes BLOB)');
        await db.rawQuery('PRAGMA max_page_count = 2');
        await expectLater(
          db.rawInsert('INSERT INTO payload VALUES (zeroblob(1048576))'),
          throwsA(
            isA<DatabaseException>().having(
              AppDatabase.isStorageFull,
              'storage full',
              isTrue,
            ),
          ),
        );
        expect(
          AppDatabase.isStorageFull(const FileSystemException('denied')),
          isFalse,
        );
      },
    );

    test('failure at v5 rolls the whole chain back to v1', () async {
      await seedV1();
      final old = await databaseFactory.openDatabase(path);
      final answers = await old.query('user_answers', orderBy: 'questionId');
      await old.execute('CREATE TABLE practice_round_items (invalid INTEGER)');
      await old.close();
      await expectLater(openCurrent(), throwsA(isA<DatabaseException>()));
      final live = await databaseFactory.openDatabase(path);
      expect(await live.getVersion(), 1);
      expect(await live.query('user_answers', orderBy: 'questionId'), answers);
      expect(await live.query('collection_items'), hasLength(2));
      expect(await _tableNames(live), isNot(contains('starred_questions')));
      await live.execute('DROP TABLE practice_round_items');
      await live.close();
      final db = await openCurrent();
      addTearDown(db.close);
      expect(await db.query('answer_attempts'), hasLength(3));
      expect(await db.query('starred_questions'), hasLength(3));
    });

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

    test('v4 copies each saved answer exactly once, including overlapping bookmarks', () async {
      await seedV1();
      final old = await openVersion(4);
      await old.insert('nodes', {
        'id': 'section',
        'bookId': 1,
        'sortOrder': 0,
        'depth': 0,
      });
      await old.update('questions', {
        'nodeId': 'section',
      }, where: 'id IN (1, 3)');
      await old.update('questions', {
        'questionType': 'flashcard',
      }, where: 'id = 4');
      await old.update('user_answers', {
        'response': null,
      }, where: 'questionId = 4');
      await old.update('study_sessions', {
        'isActive': 1,
        'currentIndex': 3,
      }, where: 'id = 1');
      await old.update('study_sessions', {
        'isActive': 1,
        'nodeId': 'section',
        'currentIndex': 1,
        'totalQuestions': 2,
      }, where: 'id = 2');
      final before = {
        for (final table in await _tableNames(old))
          table: await old.query(table, orderBy: 'rowid'),
      };
      await old.close();

      final db = await openCurrent();
      addTearDown(db.close);
      for (final entry in before.entries) {
        expect(
          await db.query(entry.key, orderBy: 'rowid'),
          entry.value,
          reason: entry.key,
        );
      }
      final history = await db.query(
        'answer_attempts',
        columns: [
          'questionId',
          'bookId',
          'response',
          'isCorrect',
          'answeredAt',
        ],
        orderBy: 'questionId',
      );
      expect(history, before['user_answers']);
      final app = AppDatabase.attach(db);
      final repo = PracticeRoundRepository(app);
      final migrated = await repo.list();
      expect(migrated, hasLength(2));
      expect(migrated.every((r) => r.isLegacy), isTrue);
      expect(migrated.map((r) => r.number), [1, 1]);
      expect(await repo.lastNumbers(), {(1, const BookScope()): 1});
      expect((await repo.history(1)).single.round, isNull);
      final chapter = await repo.read(migrated.first.id);
      expect(chapter.round.scope, const ChapterScope('section'));
      expect(chapter.round.currentIndex, 1);
      expect(chapter.questionIds, [1, 3]);
      expect(chapter.answers.keys, [1]);
      final whole = await repo.read(migrated.last.id);
      expect(whole.round.currentIndex, 3);
      expect(whole.round.progress.accuracy, 50);
      expect(whole.round.progress.viewedCount, 1);
      expect(whole.questionIds, [2, 4, 5, 1, 3]);
      final counts = (await ReviewRepository(app).getCounts())[1]!;
      expect(counts.mistakes, 1);
      expect(counts.starred, 3);
      // Only this bookmark is reset. Its shared, unscoped source has no
      // identifiable owner and must survive for the other bookmark.
      await repo.reset(chapter.round.id, 1);
      final reset = await repo.read(chapter.round.id);
      expect(reset.answers, isEmpty);
      expect(reset.previous, isEmpty);
      expect((await repo.read(whole.round.id)).answers[1]!.responses, ['A']);
      expect((await repo.history(1)).single.round, isNull);
      expect((await UserAnswerRepository(app).getUserAnswer(1))!.responses, [
        'A',
      ]);
      final next = await repo.open(1, const BookScope(), fresh: true);
      expect(next!.round.number, 2);
      expect(next.round.isLegacy, isFalse);
      expect(next.answers, isEmpty);
      expect(next.previous.keys, unorderedEquals([1, 2, 4]));
      expect(
        (await repo.open(1, const ChapterScope('section')))!.round.number,
        1,
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(await File('$path.pre-v5').exists(), isFalse);
    });

    test('v6 rolls back and retries interleaved v5 resets without losing original data', () async {
      await seedV1();
      final old = await openVersion(5);
      // The old book pointer was overwritten twice. In between, another
      // scope committed a result. Timestamps deliberately run backwards.
      await old.execute('''
        INSERT INTO practice_rounds
          (id, bookId, scopeType, number, status, startedAt, lastActiveAt, totalQuestions)
        VALUES (1, 1, 'book', 1, 'active', 1, 5, 3),
               (2, 1, 'starred', 1, 'active', 2, 3, 2)
      ''');
      await old.execute('''
        INSERT INTO answer_attempts
          (id, roundId, questionId, bookId, response, isCorrect, answeredAt)
        VALUES (10, 1, 1, 1, '["first"]', 0, 40),
               (11, 2, 1, 1, '["interleaved"]', 1, 30),
               (12, 1, 1, 1, '["second"]', 0, 20),
               (13, 1, 3, 1, '["only"]', 0, 10),
               (14, 1, 5, 1, '["other"]', 0, 5)
      ''');
      await old.execute('''
        INSERT INTO practice_round_items
          (roundId, questionId, position, previousAttemptId, attemptId, draft)
        VALUES (1, 1, 0, 12, NULL, '["partial"]'),
               (1, 3, 1, 13, NULL, NULL),
               (1, 5, 2, 14, NULL, NULL),
               (2, 1, 0, 10, 11, NULL),
               (2, 3, 1, 13, NULL, NULL)
      ''');
      await old.execute('''
        INSERT OR REPLACE INTO user_answers
          (questionId, bookId, response, isCorrect, answeredAt)
        VALUES (1, 1, '["second"]', 0, 20), (3, 1, '["only"]', 0, 10),
               (5, 1, '["unmatched"]', 0, 5)
      ''');
      final before = {
        for (final table in [
          'user_answers',
          'answer_attempts',
          'practice_round_items',
        ])
          table: await old.query(table, orderBy: 'rowid'),
      };
      await old.execute('''
        CREATE TRIGGER interrupt_repair BEFORE DELETE ON user_answers
        BEGIN SELECT RAISE(ABORT, 'interrupted'); END
      ''');
      await old.close();
      await expectLater(openCurrent(), throwsA(isA<DatabaseException>()));
      for (final file in ['$path.pre-v5', path]) {
        final original = await databaseFactory.openDatabase(file);
        expect(await original.getVersion(), 5);
        for (final entry in before.entries) {
          expect(
            await original.query(entry.key, orderBy: 'rowid'),
            entry.value,
          );
        }
        if (file == path) {
          await original.execute('DROP TRIGGER interrupt_repair');
        }
        await original.close();
      }
      final db = await openCurrent();
      addTearDown(db.close);
      expect(await db.getVersion(), AppDatabase.schemaVersion);
      expect(
        await db.query('answer_attempts', orderBy: 'rowid'),
        before['answer_attempts'],
      );
      final app = AppDatabase.attach(db);
      final repo = PracticeRoundRepository(app);
      final paper = await repo.read(1);
      expect(paper.drafts[1], ['partial']);
      expect(paper.previous.keys, [1]);
      expect(paper.previous[1]!.responses, ['A']);
      final other = await repo.read(2);
      expect(other.previous.keys, [1]);
      expect(other.previous[1]!.responses, ['A']);
      expect(other.answers[1]!.responses, ['interleaved']);
      final answers = UserAnswerRepository(app);
      expect((await answers.getUserAnswer(1))!.responses, ['A']);
      expect(await answers.getUserAnswer(3), isNull);
      expect((await answers.getUserAnswer(5))!.responses, ['unmatched']);
      expect((await answers.getLatestAnswers(1))[1]!.responses, [
        'interleaved',
      ]);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(await File('$path.pre-v5').exists(), isFalse);
    });

    test('failed v5 upgrade preserves a consistent offline snapshot and retries cleanly', () async {
      await seedV1();
      final old = await openVersion(4);
      final before = await old.query('user_answers', orderBy: 'questionId');
      // Force a DDL failure after the new parent tables have been created.
      await old.execute('CREATE TABLE practice_round_items (invalid INTEGER)');
      await old.close();
      await expectLater(openCurrent(), throwsA(isA<DatabaseException>()));

      for (final file in ['$path.pre-v5', path]) {
        final original = await databaseFactory.openDatabase(file);
        expect(await original.getVersion(), 4);
        expect(
          await original.query('user_answers', orderBy: 'questionId'),
          before,
        );
        expect(await _tableNames(original), isNot(contains('practice_rounds')));
        expect(
          (await original.rawQuery('PRAGMA integrity_check'))
              .single
              .values
              .first,
          'ok',
        );
        if (file == path) {
          await original.execute('DROP TABLE practice_round_items');
        }
        await original.close();
      }
      final db = await openCurrent();
      addTearDown(db.close);
      expect(await db.query('answer_attempts'), hasLength(before.length));
      expect(await db.query('practice_rounds'), isEmpty);
      expect(await File('$path.pre-v5').exists(), isFalse);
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

/// Inject a partial filesystem copy without filling the test device.
final class _FullDisk extends IOOverrides {
  _FullDisk(this.path);

  final String path;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path == this.path ? _FailingCopy(file) : file;
  }
}

class _FailingCopy extends Fake implements File {
  _FailingCopy(this.source);

  final File source;

  @override
  Future<bool> exists() => source.exists();

  @override
  Future<int> length() => source.length();

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) =>
      source.open(mode: mode);

  @override
  Stream<List<int>> openRead([int? start, int? end]) =>
      source.openRead(start, end);

  @override
  Future<File> copy(String newPath) async {
    await File(newPath).writeAsBytes([1, 2, 3]);
    throw FileSystemException(
      'Copy failed',
      newPath,
      OSError('Disk full', Platform.isWindows ? 112 : 28),
    );
  }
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
