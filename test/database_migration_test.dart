import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('runs every migration in order and preserves existing rows', () async {
    final dir = await Directory.systemTemp.createTemp('gotit_migration_');
    final path = p.join(dir.path, 'migration.db');
    final calls = <int>[];

    var db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => AppDatabase.createSchema(db),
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
        onCreate: (db, version) => AppDatabase.createSchema(db),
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
