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

  static Future<_BackupFixture> create() async {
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
      liveDatabase: () async => handle.db,
      closeDatabase: () async {
        await handle.db.close();
      },
      reopenDatabase: () async {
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
