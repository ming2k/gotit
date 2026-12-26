import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/errors/crash_reporter.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('AppPaths', () {
    test(
      'desktop policy keeps every mutable root under one directory',
      () async {
        final root = await Directory.systemTemp.createTemp('gotit_paths_');
        addTearDown(() => root.delete(recursive: true));
        final paths = DirectoryAppPaths(root);

        expect(
          await paths.databaseFile(),
          p.join(root.path, 'db', AppDatabase.databaseName),
        );
        expect(
          (await paths.packagesRoot()).path,
          p.join(root.path, 'packages'),
        );
        expect((await paths.workRoot()).path, p.join(root.path, 'work'));
        expect(
          (await paths.diagnosticsRoot()).path,
          p.join(root.path, 'diagnostics'),
        );

        final reporter = LocalCrashReporter(
          const CrashContext(
            appVersion: '1.2.1',
            buildNumber: '7',
            schemaVersion: AppDatabase.schemaVersion,
            platform: 'test',
          ),
          paths: paths,
        );
        await reporter.initialize();
        reporter.recordError(StateError('boom'), null, operation: 'test');
        final logFile = await reporter.diagnosticsFile();
        expect(logFile?.path, p.join(root.path, 'diagnostics', 'crash.log'));
        expect(await logFile!.readAsString(), contains('boom'));
        await reporter.dispose();
      },
    );

    test('capability sets describe real platform affordances', () {
      expect(AppCapabilities.mobile.haptics, isTrue);
      expect(AppCapabilities.mobile.shareSheet, isTrue);
      expect(AppCapabilities.mobile.desktopWindow, isFalse);
      expect(AppCapabilities.mobile.systemChrome, isTrue);

      expect(AppCapabilities.desktop.haptics, isFalse);
      expect(AppCapabilities.desktop.shareSheet, isFalse);
      expect(AppCapabilities.desktop.saveFileDialog, isTrue);
      expect(AppCapabilities.desktop.desktopWindow, isTrue);
      expect(AppCapabilities.desktop.probeSecureStorage, isTrue);
      expect(AppCapabilities.desktop.systemChrome, isFalse);
    });
  });

  group('AppDatabase on a desktop factory', () {
    late Directory root;
    late DirectoryAppPaths paths;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('gotit_db_');
      paths = DirectoryAppPaths(root);
    });

    tearDown(() async {
      if (root.existsSync()) {
        await root.delete(recursive: true);
      }
    });

    test('creates missing parent directories and enables WAL', () async {
      final path = await paths.databaseFile();
      expect(await Directory(p.dirname(path)).exists(), isFalse);

      final appDb = AppDatabase(factory: databaseFactoryFfi, path: path);
      addTearDown(appDb.close);

      final db = await appDb.database;
      final mode = await db.rawQuery('PRAGMA journal_mode;');
      expect(
        (mode.first.values.first as String).toLowerCase(),
        'wal',
        reason:
            'WAL is mandatory for backup snapshots and reader/writer parity.',
      );

      final foreignKeys = await db.rawQuery('PRAGMA foreign_keys;');
      expect(foreignKeys.first.values.first, 1);
    });

    test('persists data across close and reopen', () async {
      final path = await paths.databaseFile();
      final now = DateTime.now().millisecondsSinceEpoch;

      final first = AppDatabase(factory: databaseFactoryFfi, path: path);
      final repo = BookRepository(first);
      await repo.insertBook(
        Book(
          id: 0,
          contentHash: 'desktop_persist',
          sourceName: 'desktop.ezp',
          name: 'Desktop Bank',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await first.close();
      expect(first.isOpen, isFalse);

      final reopened = AppDatabase(factory: databaseFactoryFfi, path: path);
      addTearDown(reopened.close);
      final books = await BookRepository(reopened).getBooks();
      expect(books.single.name, 'Desktop Bank');
    });

    test('attached test databases refuse to reopen without a file', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onCreate: (db, version) => AppDatabase.createSchema(db),
        ),
      );
      addTearDown(db.close);

      final attached = AppDatabase.attach(db);
      await attached.close();
      expect(attached.database, throwsStateError);
    });
  });
}
