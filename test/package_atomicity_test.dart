import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/question_type.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/domain/import/package_preparer.dart';
import 'package:gotit/domain/import/parsed_package.dart';
import 'package:gotit/domain/services/book_importer.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  test('deletes the book when the final asset rename fails', () async {
    final fixture = await _AtomicityFixture.create();
    addTearDown(fixture.dispose);

    // Occupy the destination path with a file so Directory.rename fails.
    final blocker = File(p.join(fixture.packagesRoot.path, 'hash-atomic'));
    await blocker.writeAsString('blocker');

    final result = await fixture.service.importFile(fixture.archiveFile);

    expect(result.isFailure, isTrue);
    expect(await fixture.bookRepo.getBookByContentHash('hash-atomic'), isNull);
    expect(await fixture.bookRepo.getBooks(), isEmpty);
    expect(
      await Directory(p.join(fixture.packagesRoot.path, '.staging')).exists(),
      isFalse,
    );
  });

  test(
    'reconciliation deletes a book whose assets were never committed',
    () async {
      final fixture = await _AtomicityFixture.create();
      addTearDown(fixture.dispose);

      await fixture.insertBook('interrupted');
      final pending = Directory(p.join(fixture.packagesRoot.path, '.pending'));
      await pending.create(recursive: true);
      await File(p.join(pending.path, 'interrupted')).writeAsString('{}');

      await fixture.service.reconcilePendingImports();

      expect(
        await fixture.bookRepo.getBookByContentHash('interrupted'),
        isNull,
      );
      expect(await pending.exists(), isFalse);
    },
  );

  test(
    'reconciliation keeps a completed import and removes its marker',
    () async {
      final fixture = await _AtomicityFixture.create();
      addTearDown(fixture.dispose);

      await fixture.insertBook('completed');
      final assets = Directory(p.join(fixture.packagesRoot.path, 'completed'));
      await assets.create(recursive: true);
      await File(p.join(assets.path, 'image.png')).writeAsString('image');
      final pending = Directory(p.join(fixture.packagesRoot.path, '.pending'));
      await pending.create(recursive: true);
      await File(p.join(pending.path, 'completed')).writeAsString('{}');

      await fixture.service.reconcilePendingImports();

      expect(
        await fixture.bookRepo.getBookByContentHash('completed'),
        isNotNull,
      );
      expect(await assets.exists(), isTrue);
      expect(await pending.exists(), isFalse);
    },
  );

  test('reconciliation removes orphan asset directories', () async {
    final fixture = await _AtomicityFixture.create();
    addTearDown(fixture.dispose);

    final orphan = Directory(p.join(fixture.packagesRoot.path, 'orphan'));
    await orphan.create(recursive: true);
    await File(p.join(orphan.path, 'image.png')).writeAsString('image');

    await fixture.service.reconcilePendingImports();

    expect(await orphan.exists(), isFalse);
  });
}

class _AtomicityFixture {
  final Directory root;
  final Directory packagesRoot;
  final File archiveFile;
  final BookRepository bookRepo;
  final PackageService service;
  late final Database db;

  _AtomicityFixture({
    required this.root,
    required this.packagesRoot,
    required this.archiveFile,
    required this.bookRepo,
    required this.service,
    required this.db,
  });

  static Future<_AtomicityFixture> create() async {
    final root = await Directory.systemTemp.createTemp('gotit_atomic_');
    final packagesRoot = Directory(p.join(root.path, 'packages'));
    await packagesRoot.create(recursive: true);
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    final appDb = AppDatabase.attach(db);
    final bookRepo = BookRepository(appDb);
    final archive = File(p.join(root.path, 'dummy.ezp'));
    await archive.writeAsBytes([1, 2, 3]);

    final service = PackageService(
      paths: DirectoryAppPaths(root),
      database: appDb,
      importer: BookImporter(appDb),
      bookRepository: bookRepo,
      rootDirectory: root,
      preparer: _FakePreparer(root),
    );

    return _AtomicityFixture(
      root: root,
      packagesRoot: packagesRoot,
      archiveFile: archive,
      bookRepo: bookRepo,
      service: service,
      db: db,
    );
  }

  Future<void> insertBook(String hash) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.insert('books', {
      'contentHash': hash,
      'sourceName': '$hash.ezp',
      'name': hash,
      'totalQuestions': 0,
      'totalNodes': 0,
      'sortOrder': 0,
      'createdAt': now,
      'updatedAt': now,
    });
  }

  Future<void> dispose() async {
    await db.close();
    await root.delete(recursive: true);
  }
}

class _FakePreparer extends PackagePreparer {
  final Directory root;

  _FakePreparer(this.root);

  @override
  Future<PackagePreparationResult> prepare({
    required Uint8List bytes,
    required Directory packagesRoot,
  }) async {
    final staging = Directory(p.join(root.path, '.staging', 'hash-atomic'));
    await staging.create(recursive: true);
    await File(p.join(staging.path, 'image.png')).writeAsString('image');
    return PackagePreparationResult.success(
      PreparedImport(
        contentHash: 'hash-atomic',
        package: const ParsedPackage(
          name: 'Atomic',
          nodes: [
            ParsedNode(
              title: 'Chapter',
              questions: [
                ParsedQuestion(
                  type: QuestionType.fillBlank,
                  content: 'Question',
                  answer: ['A'],
                ),
              ],
            ),
          ],
        ),
        stagingPath: staging.path,
        hasAssets: true,
      ),
    );
  }
}
