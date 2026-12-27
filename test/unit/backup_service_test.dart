import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/backup_manifest.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fixtures/schema_v1.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test(
    'exports and restores a database snapshot with package assets',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);

      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      final exported = await fixture.service.exportTo(backup);

      expect(await backup.exists(), isTrue);
      expect(exported.manifest.bookCount, 1);
      expect(exported.manifest.questionCount, 1);

      await fixture.liveDb.delete('books');
      expect(await _bookCount(fixture.liveDb), 0);

      final restored = await fixture.service.restoreFrom(backup);
      expect(restored.manifest.bookCount, 1);
      expect(await _bookCount(fixture.liveDb), 1);
      expect(await _questionCount(fixture.liveDb), 1);

      final asset = File(
        p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
      );
      expect(await asset.exists(), isTrue);
      expect(await asset.readAsString(), 'image-bytes');
    },
  );

  test(
    'legacy SQLite snapshot includes WAL writes and restores assets',
    () async {
      final fixture = await _BackupFixture.create(legacy: true);
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'legacy.gotitbackup'));
      await fixture.liveDb.update('books', {'name': 'Last change'});
      final original = fixture.liveDb;
      await fixture.service.exportTo(backup);
      expect(original.isOpen, isFalse);
      expect(fixture.liveDb.isOpen, isTrue);
      await fixture.liveDb.delete('books');
      await fixture.packagesRoot.delete(recursive: true);
      await fixture.service.restoreFrom(backup);
      expect(
        (await fixture.liveDb.query('books')).single['name'],
        'Last change',
      );
      expect(await fixture.asset.readAsString(), 'image-bytes');
    },
  );

  test('cancelling publication keeps the previous export', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await backup.writeAsString('previous backup');
    await expectLater(
      fixture.service.exportTo(
        backup,
        onProgress: (phase, _) {
          if (phase == BackupPhase.complete) {
            throw const BackupException(
              'Cancelled',
              kind: BackupFailure.cancelled,
            );
          }
        },
      ),
      throwsA(_failure(BackupFailure.cancelled)),
    );
    expect(await backup.readAsString(), 'previous backup');
    expect(await fixture.service.workRoot.list().isEmpty, isTrue);
    expect(
      await fixture.root.list().any(
        (file) => file.path.contains('gotit-output-'),
      ),
      isFalse,
    );
  });

  test(
    'cancelling immediately before install leaves the live connection intact',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      await fixture.service.exportTo(backup);
      await fixture.liveDb.update('books', {'name': 'Keep'});
      final original = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(
          backup,
          onProgress: (phase, _) {
            if (phase == BackupPhase.installingBackup) {
              throw const BackupException(
                'Cancelled',
                kind: BackupFailure.cancelled,
              );
            }
          },
        ),
        throwsA(_failure(BackupFailure.cancelled)),
      );
      expect(original.isOpen, isTrue);
      expect((await original.query('books')).single['name'], 'Keep');
      expect(await fixture.marker.exists(), isFalse);
    },
  );

  test('a failed reopen rolls both roots back, including an absent packages directory', () async {
    var attempts = 0;
    final fixture = await _BackupFixture.create(
      beforeReopen: () async {
        if (++attempts == 1) throw StateError('simulated reopen failure');
      },
    );
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await fixture.service.exportTo(backup);
    await fixture.liveDb.update('books', {'name': 'Keep'});
    await fixture.packagesRoot.delete(recursive: true);
    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(_failure(BackupFailure.installFailed)),
    );
    expect(attempts, 2);
    expect((await fixture.liveDb.query('books')).single['name'], 'Keep');
    expect(await fixture.asset.exists(), isFalse);
    expect(await fixture.marker.exists(), isFalse);
    expect(await fixture.previousDatabase.exists(), isFalse);
  });

  test('cleanup failure after commit preserves the new database and package assets', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
    await fixture.service.exportTo(backup);
    await fixture.liveDb.delete('books');
    await fixture.asset.writeAsString('old image');
    final fault = _FailCleanup(fixture.previousPackages.path);
    await IOOverrides.runWithIOOverrides(
      () => fixture.service.restoreFrom(backup),
      fault,
    );
    expect(fault.attempts, 1);
    expect(await fixture.marker.exists(), isFalse);
    expect(await fixture.previousDatabase.exists(), isFalse);
    expect(await fixture.previousPackages.exists(), isTrue);
    expect(await _bookCount(fixture.liveDb), 1);
    expect(await fixture.asset.readAsString(), 'image-bytes');

    // A stale directory must never become part of another transaction.
    await IOOverrides.runWithIOOverrides(
      () => expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.installFailed)),
      ),
      fault,
    );
    expect(fault.attempts, 2);
    expect(await fixture.marker.exists(), isFalse);
    expect(await _bookCount(fixture.liveDb), 1);
    await fixture.liveDb.close();
    await fixture.service.recoverInterruptedRestore();
    expect(await fixture.previousPackages.exists(), isFalse);
    expect(await fixture.asset.readAsString(), 'image-bytes');
  });

  test(
    'interrupted rollback leaves the journal for a safe startup retry',
    () async {
      late final _BackupFixture fixture;
      fixture = await _BackupFixture.create(
        beforeReopen: () async {
          // A directory in place of the new file prevents the rollback rename.
          await File(fixture.databasePath).delete();
          await Directory(fixture.databasePath).create();
          throw StateError('simulated installation failure');
        },
      );
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'library.gotitbackup'));
      await fixture.service.exportTo(backup);
      await fixture.liveDb.update('books', {'name': 'Before restore'});
      await fixture.asset.writeAsString('original');
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );
      expect(await fixture.marker.exists(), isTrue);
      expect(await fixture.previousDatabase.exists(), isTrue);
      expect(await fixture.previousPackages.exists(), isTrue);
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );

      await Directory(fixture.databasePath).delete();
      await File('${fixture.databasePath}-wal').writeAsString('discarded');
      await fixture.service.recoverInterruptedRestore();
      await fixture.service.recoverInterruptedRestore();
      expect(await File('${fixture.databasePath}-wal').exists(), isFalse);
      expect(await fixture.marker.exists(), isFalse);
      final reopened = await databaseFactoryFfi.openDatabase(
        fixture.databasePath,
      );
      addTearDown(reopened.close);
      expect((await reopened.query('books')).single['name'], 'Before restore');
      expect(await fixture.asset.readAsString(), 'original');
    },
  );

  test('AppDatabase blocks lazy opening while suspended', () async {
    final root = await Directory.systemTemp.createTemp('gotit_suspended_');
    addTearDown(() => root.delete(recursive: true));
    final paths = DirectoryAppPaths(root);
    final app = AppDatabase(
      factory: databaseFactoryFfi,
      path: await paths.databaseFile(),
    );
    addTearDown(app.close);
    await app.database;
    await app.suspend();
    await expectLater(app.database, throwsStateError);
    expect(app.isOpen, isFalse);
    await app.resume();
    expect(app.isOpen, isTrue);
  });

  test('archive-only assets survive cleanup and restore until the last test is deleted', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    AppDatabase app() => AppDatabase.attach(fixture.liveDb);
    PackageService packages() => PackageService(
      paths: DirectoryAppPaths(fixture.root),
      database: app(),
      rootDirectory: fixture.root,
    );
    final repo = StudySessionRepository(app());
    final questions = await QuestionRepository(app()).getQuestions(1);
    for (var i = 0; i < 2; i++) {
      final id = await repo.saveSession(
        StudySession(
          bookId: 1,
          mode: 'Test',
          startTime: i,
          lastActiveTime: i,
          totalQuestions: 1,
        ),
        paper: questions,
      );
      await repo.saveTestSnapshot(
        sessionId: id,
        bookId: 1,
        answers: {},
        currentIndex: 0,
        elapsedSeconds: 10,
        submit: true,
      );
    }
    await fixture.liveDb.delete('books');
    await packages().deletePackage('hash-1');
    await packages().reconcilePendingImports();
    final asset = File(
      p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
    );
    expect(await asset.exists(), isTrue);
    final backup = File(p.join(fixture.root.path, 'archive.gotitbackup'));
    await fixture.service.exportTo(backup);
    await asset.delete();
    await fixture.service.restoreFrom(backup);
    final restored = StudySessionRepository(app());
    final history = await restored.getAllCompletedTests();
    expect(history, hasLength(2));
    expect(
      (await restored.getTestQuestions(history.first.id)).values.single.content,
      'Question',
    );
    await restored.deleteSession(history.first.id);
    await packages().deletePackage('hash-1');
    expect(await asset.readAsString(), 'image-bytes');
    await restored.deleteSession(history.last.id);
    await packages().deletePackage('hash-1');
    expect(await asset.exists(), isFalse);
  });

  test('promotes the rollback database after an interrupted restore', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    await fixture.liveDb.close();
    final live = File(fixture.databasePath);
    await live.copy('${fixture.databasePath}.pre-restore');
    await live.delete();
    expect(await live.exists(), isFalse);

    await fixture.service.recoverInterruptedRestore();

    expect(await live.exists(), isTrue);
    expect(await File('${fixture.databasePath}.pre-restore').exists(), isFalse);
    final reopened = await databaseFactoryFfi.openDatabase(
      fixture.databasePath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    addTearDown(reopened.close);
    expect(await _bookCount(reopened), 1);
  });

  test(
    'startup preserves both copies when the committed database is unreadable',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      await fixture.liveDb.close();
      final live = File(fixture.databasePath);
      await live.rename(fixture.previousDatabase.path);
      await live.writeAsString('cannot read this database');
      await expectLater(
        fixture.service.recoverInterruptedRestore(),
        throwsA(_failure(BackupFailure.recoveryRequired)),
      );
      expect(await live.readAsString(), 'cannot read this database');
      final previous = await databaseFactoryFfi.openDatabase(
        fixture.previousDatabase.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      addTearDown(previous.close);
      expect(await _bookCount(previous), 1);
    },
  );

  test('rolls back both roots when a restore marker exists', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    await fixture.liveDb.close();
    final live = File(fixture.databasePath);
    await live.copy('${fixture.databasePath}.pre-restore');
    await live.delete();

    await fixture.packagesRoot.rename(
      '${fixture.packagesRoot.path}.pre-restore',
    );
    await fixture.packagesRoot.create(recursive: true);
    await File(p.join(fixture.packagesRoot.path, 'partial.txt'))
        .writeAsString('partial');
    await File('${fixture.databasePath}.restore-marker').writeAsString('{}');

    await fixture.service.recoverInterruptedRestore();

    expect(await live.exists(), isTrue);
    expect(
      await File('${fixture.databasePath}.restore-marker').exists(),
      isFalse,
    );
    expect(
      await File(
        p.join(fixture.packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
      ).exists(),
      isTrue,
    );
    expect(
      await File(p.join(fixture.packagesRoot.path, 'partial.txt')).exists(),
      isFalse,
    );

    final reopened = await databaseFactoryFfi.openDatabase(
      fixture.databasePath,
      options: OpenDatabaseOptions(readOnly: true),
    );
    addTearDown(reopened.close);
    expect(await _bookCount(reopened), 1);
  });

  test('rejects a backup whose database digest does not match', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'tampered.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: List.filled(64, '0').join(),
      bookCount: 1,
      questionCount: 1,
    );
    await _writeArchive(backup, manifest, dbBytes);

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('digest'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  test('rejects archive entries that escape the staging root', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'traversal.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: sha256.convert(dbBytes).toString(),
      bookCount: 1,
      questionCount: 1,
    );
    final archive = Archive()
      ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest.toJson())))
      ..add(ArchiveFile('quiz.db', dbBytes.length, dbBytes))
      ..add(ArchiveFile.string('../escape.txt', 'nope'));
    await backup.writeAsBytes(ZipEncoder().encode(archive));

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('unsafe path'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  test('rejects a damaged image before closing the live library', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);
    final backup = File(p.join(fixture.root.path, 'damaged.gotitbackup'));
    await fixture.service.exportTo(backup);
    const marker = 'uncompressed asset payload';
    final archive = ZipDecoder().decodeBytes(await backup.readAsBytes());
    archive.add(
      ArchiveFile.string('packages/hash-1/images/extra.png', marker)
        ..compression = CompressionType.none,
    );
    final bytes = ZipEncoder().encode(archive);
    final offset = latin1.decode(bytes).indexOf(marker);
    expect(offset, isNonNegative);
    bytes[offset] ^= 1;
    await backup.writeAsBytes(bytes);

    final original = fixture.liveDb;
    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(_failure(BackupFailure.invalidArchive)),
    );
    expect(original.isOpen, isTrue);
    expect(await _bookCount(original), 1);
    expect(await fixture.asset.readAsString(), 'image-bytes');
    expect(await fixture.marker.exists(), isFalse);
  });

  for (final path in ['quiz.db-wal', 'packages/.pending/hash-1']) {
    test('rejects journals in the archive ($path)', () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final backup = File(p.join(fixture.root.path, 'extra.gotitbackup'));
      await fixture.service.exportTo(backup);
      final archive = ZipDecoder().decodeBytes(await backup.readAsBytes())
        ..add(ArchiveFile.string(path, 'unexpected'));
      await backup.writeAsBytes(ZipEncoder().encode(archive));
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(await fixture.marker.exists(), isFalse);
      expect(await _bookCount(fixture.liveDb), 1);
    });
  }

  test(
    'rejects an incomplete schema before installing a valid SQLite file',
    () async {
      final fixture = await _BackupFixture.create();
      addTearDown(fixture.dispose);
      final path = p.join(fixture.root.path, 'incomplete.db');
      final db = await databaseFactoryFfi.openDatabase(path);
      await db.setVersion(AppDatabase.schemaVersion);
      await db.close();
      final bytes = await File(path).readAsBytes();
      final backup = File(p.join(fixture.root.path, 'incomplete.gotitbackup'));
      await _writeArchive(
        backup,
        BackupManifest(
          schemaVersion: AppDatabase.schemaVersion,
          appVersion: 'test',
          createdAt: 1,
          databaseSha256: sha256.convert(bytes).toString(),
          bookCount: 0,
          questionCount: 0,
        ),
        bytes,
      );
      final original = fixture.liveDb;
      await expectLater(
        fixture.service.restoreFrom(backup),
        throwsA(_failure(BackupFailure.invalidArchive)),
      );
      expect(original.isOpen, isTrue);
      expect(await _bookCount(original), 1);
    },
  );

  test('rejects a backup from a newer schema version', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final backup = File(p.join(fixture.root.path, 'schema.gotitbackup'));
    final dbBytes = await File(fixture.databasePath).readAsBytes();
    final manifest = BackupManifest(
      schemaVersion: AppDatabase.schemaVersion + 1,
      appVersion: '1.0.0+1',
      createdAt: 1,
      databaseSha256: sha256.convert(dbBytes).toString(),
      bookCount: 1,
      questionCount: 1,
    );
    await _writeArchive(backup, manifest, dbBytes);

    await expectLater(
      fixture.service.restoreFrom(backup),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          contains('schema'),
        ),
      ),
    );
    expect(await _bookCount(fixture.liveDb), 1);
  });

  test('upgrades a v1 backup in staging before installing it', () async {
    final fixture = await _BackupFixture.create();
    addTearDown(fixture.dispose);

    final v1Path = p.join(fixture.root.path, 'v1.db');
    final v1 = await databaseFactoryFfi.openDatabase(
      v1Path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) => createSchemaV1(db),
      ),
    );
    await v1.insert('books', {
      'id': 7,
      'contentHash': 'hash-v1',
      'sourceName': 'v1.ezp',
      'createdAt': 1,
      'updatedAt': 1,
    });
    await v1.insert('questions', {
      'id': 70,
      'bookId': 7,
      'content': 'Q',
      'questionType': 'fill_blank',
    });
    await v1.insert('user_answers', {
      'questionId': 70,
      'bookId': 7,
      'response': '["A"]',
      'isCorrect': 0,
      'isMarked': 1,
      'answeredAt': 5,
    });
    await v1.close();

    final dbBytes = await File(v1Path).readAsBytes();
    final backup = File(p.join(fixture.root.path, 'v1.gotitbackup'));
    await _writeArchive(
      backup,
      BackupManifest(
        schemaVersion: 1,
        appVersion: '1.0.1+2',
        createdAt: 1,
        databaseSha256: sha256.convert(dbBytes).toString(),
        bookCount: 1,
        questionCount: 1,
      ),
      dbBytes,
    );

    await fixture.service.restoreFrom(backup);

    final live = fixture.liveDb;
    expect(await live.getVersion(), AppDatabase.schemaVersion);
    expect(
      await live.rawQuery(
        "SELECT name FROM sqlite_master WHERE tbl_name = 'srs_reviews'",
      ),
      isEmpty,
    );
    expect(await live.query('starred_questions'), [
      {'questionId': 70, 'bookId': 7, 'starredAt': 5},
    ]);
    final answer = (await live.query('user_answers')).single;
    expect(answer['isCorrect'], 0);
    expect(answer.keys, isNot(contains('isMarked')));
    final tables = await live.rawQuery(
      "SELECT name FROM sqlite_master WHERE name = 'collections'",
    );
    expect(tables, isEmpty);
  });
}

Matcher _failure(BackupFailure kind) =>
    isA<BackupException>().having((error) => error.kind, 'kind', kind);

/// Only the version report is simulated. The fallback runs against on-disk
/// SQLite with WAL enabled, including checkpoint, close and compaction.
class _LegacyDatabase extends Fake implements Database {
  final Database _delegate;

  _LegacyDatabase(this._delegate);

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    if (sql == 'SELECT sqlite_version()') {
      return Future.value([
        {'sqlite_version()': '3.18.0'},
      ]);
    }
    return _delegate.rawQuery(sql, arguments);
  }
}

/// Deterministically reject just the obsolete directory deletion, including
/// on CI hosts that can write through read-only directory permissions.
final class _FailCleanup extends IOOverrides {
  final String path;
  int attempts = 0;

  _FailCleanup(this.path);

  @override
  Directory createDirectory(String path) {
    final directory = super.createDirectory(path);
    if (path != this.path) return directory;
    return _UndeletableDirectory(directory, () => attempts++);
  }
}

class _UndeletableDirectory extends Fake implements Directory {
  final Directory directory;
  final void Function() onDelete;

  _UndeletableDirectory(this.directory, this.onDelete);

  @override
  String get path => directory.path;

  @override
  Future<bool> exists() => directory.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    onDelete();
    throw FileSystemException('Simulated cleanup failure', path);
  }
}

class _DatabaseHandle {
  late Database db;
}

class _BackupFixture {
  final Directory root;
  final String databasePath;
  final Directory packagesRoot;
  final BackupService service;
  final _DatabaseHandle _handle;

  _BackupFixture({
    required this.root,
    required this.databasePath,
    required this.packagesRoot,
    required this.service,
    required this._handle,
  });

  Database get liveDb => _handle.db;

  File get asset =>
      File(p.join(packagesRoot.path, 'hash-1', 'images', 'diagram.png'));
  File get marker => File('$databasePath.restore-marker');
  File get previousDatabase => File('$databasePath.pre-restore');
  Directory get previousPackages =>
      Directory('${packagesRoot.path}.pre-restore');

  static Future<_BackupFixture> create({
    bool legacy = false,
    Future<void> Function()? beforeReopen,
  }) async {
    final root = await Directory.systemTemp.createTemp('gotit_backup_test_');
    final databasePath = p.join(root.path, 'quiz.db');
    final packagesRoot = Directory(p.join(root.path, 'packages'));
    final workRoot = Directory(p.join(root.path, 'work'))..createSync();

    Future<Database> open() => databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );

    final handle = _DatabaseHandle();
    handle.db = await open();
    final now = DateTime.now().millisecondsSinceEpoch;
    await handle.db.insert('books', {
      'contentHash': 'hash-1',
      'sourceName': 'demo.ezp',
      'name': 'Demo Bank',
      'totalQuestions': 1,
      'totalNodes': 1,
      'sortOrder': 0,
      'createdAt': now,
      'updatedAt': now,
    });
    await handle.db.insert('questions', {
      'bookId': 1,
      'content': 'Question',
      'choices': '[]',
      'answer': '["A"]',
      'questionType': 'fill_blank',
      'format': 'markdown',
      'sortOrder': 0,
    });

    final asset = File(
      p.join(packagesRoot.path, 'hash-1', 'images', 'diagram.png'),
    );
    await asset.parent.create(recursive: true);
    await asset.writeAsString('image-bytes');

    final service = BackupService(
      databasePath: databasePath,
      packagesRoot: packagesRoot,
      workRoot: workRoot,
      liveDatabase: () async => legacy ? _LegacyDatabase(handle.db) : handle.db,
      closeDatabase: () async {
        await handle.db.close();
      },
      reopenDatabase: () async {
        await beforeReopen?.call();
        handle.db = await open();
      },
      appVersion: '1.0.0+1',
      schemaVersion: AppDatabase.schemaVersion,
      factory: databaseFactoryFfi,
    );

    return _BackupFixture(
      root: root,
      databasePath: databasePath,
      packagesRoot: packagesRoot,
      service: service,
      handle: handle,
    );
  }

  Future<void> dispose() async {
    try {
      await liveDb.close();
    } catch (_) {}
    await root.delete(recursive: true);
  }
}

Future<int> _bookCount(Database db) async =>
    Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM books')) ?? 0;

Future<int> _questionCount(Database db) async =>
    Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM questions'),
    ) ??
    0;

Future<void> _writeArchive(
  File file,
  BackupManifest manifest,
  List<int> databaseBytes,
) async {
  final archive = Archive()
    ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest.toJson())))
    ..add(ArchiveFile('quiz.db', databaseBytes.length, databaseBytes));
  await file.writeAsBytes(ZipEncoder().encode(archive));
}
