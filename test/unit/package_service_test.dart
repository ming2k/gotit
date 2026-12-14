import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/question_type.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/dev/dev_demo_seeder.dart';
import 'package:gotit/domain/services/book_importer.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _buildArchive(Map<String, dynamic> files) {
  final archive = Archive();
  files.forEach((name, content) {
    final bytes = content is String
        ? utf8.encode(content)
        : content as List<int>;
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, dynamic> _validData() => {
  'format': 'ezp',
  'version': 2,
  'name': 'Sample Bank',
  'nodes': [
    {
      'title': 'Chapter 1',
      'questions': [
        {
          'type': 'multiple_choice',
          'content': 'Pick B',
          'choices': [
            {'key': 'A', 'content': 'no'},
            {'key': 'B', 'content': 'yes'},
          ],
          'answer': 'B',
        },
      ],
    },
  ],
};

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late PackageService service;
  late BookRepository bookRepo;
  late QuestionRepository questionRepo;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('gotit_test_');
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
        onCreate: (db, version) async => AppDatabase.createSchema(db),
      ),
    );
    appDb = AppDatabase.attach(db);
    bookRepo = BookRepository(appDb);
    questionRepo = QuestionRepository(appDb);
    service = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
      importer: BookImporter(appDb),
      bookRepository: BookRepository(appDb),
      rootDirectory: tmp,
    );
  });

  tearDown(() async {
    await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<File> writePackage(String name, Map<String, dynamic> files) async {
    final file = File('${tmp.path}/$name.ezp');
    await file.writeAsBytes(_buildArchive(files));
    return file;
  }

  List<Directory> packageDirs() {
    final root = Directory('${tmp.path}/packages');
    if (!root.existsSync()) return [];
    return root.listSync().whereType<Directory>().toList();
  }

  group('Extension gate', () {
    test('Supported extension is strictly .ezp', () {
      expect(PackageService.supportedExtensions, equals(['ezp']));
    });

    test('Rejects legacy and unsupported extensions', () async {
      for (final ext in ['zip', 'mnq', 'ezq', 'quizpkg', 'rar']) {
        final result = await service.importFile(File('${tmp.path}/x.$ext'));
        expect(result.isFailure, isTrue);
        expect(result.errorMessage, contains('.ezp'));
      }
    });
  });

  group('Import pipeline', () {
    test('Imports a valid package and installs its assets', () async {
      final file = await writePackage('valid', {
        'data.json': jsonEncode(_validData()),
        'images/pic.txt': 'not really a png',
      });

      final result = await service.importFile(file);
      expect(result.isSuccess, isTrue);
      expect(result.bookId, isNotNull);

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
      expect(books.first.contentHash, isNotEmpty);

      // Assets committed under packages/<contentHash>/
      final dirs = packageDirs();
      expect(dirs.length, 1);
      expect(dirs.first.path.endsWith(books.first.contentHash), isTrue);
    });

    test('Re-importing the same archive is idempotent', () async {
      final file = await writePackage('dup', {
        'data.json': jsonEncode(_validData()),
      });

      final first = await service.importFile(file);
      expect(first.isSuccess, isTrue);

      final second = await service.importFile(file);
      expect(second.isDuplicate, isTrue);
      expect((await bookRepo.getBooks()).length, 1);
    });

    test('Rejects an unsupported package version', () async {
      final data = Map<String, dynamic>.from(_validData())..['version'] = 1;
      final file = await writePackage('old', {'data.json': jsonEncode(data)});

      final result = await service.importFile(file);
      expect(result.isFailure, isTrue);
      expect(result.errorMessage, contains('version'));
      expect(await bookRepo.getBooks(), isEmpty);
    });

    test('Rejects unknown fields', () async {
      final data = Map<String, dynamic>.from(_validData())
        ..['icon'] = 'science';
      final file = await writePackage('unknown', {
        'data.json': jsonEncode(data),
      });

      final result = await service.importFile(file);
      expect(result.isFailure, isTrue);
      expect(result.errorMessage, contains('icon'));
    });

    test('Rejects zip-slip path traversal', () async {
      final file = await writePackage('evil', {
        'data.json': jsonEncode(_validData()),
        '../evil.txt': 'pwned',
      });

      final result = await service.importFile(file);
      expect(result.isFailure, isTrue);
      expect(result.errorMessage, contains('unsafe'));
      expect(File('${tmp.path}/evil.txt').existsSync(), isFalse);
    });

    test(
      'Leaves no orphan directories when a package fails to validate',
      () async {
        final data = Map<String, dynamic>.from(_validData())..['version'] = 99;
        final file = await writePackage('bad', {
          'data.json': jsonEncode(data),
          'images/pic.txt': 'x',
        });

        final result = await service.importFile(file);
        expect(result.isFailure, isTrue);
        expect(packageDirs(), isEmpty);
      },
    );

    test('Derives cloze answers from {{...}} markers', () async {
      final data = {
        'format': 'ezp',
        'version': 2,
        'name': 'Cloze',
        'nodes': [
          {
            'title': 'Grammar',
            'questions': [
              {'type': 'cloze', 'content': 'The {{cat}} sat on the {{mat}}.'},
            ],
          },
        ],
      };
      final file = await writePackage('cloze', {'data.json': jsonEncode(data)});

      final result = await service.importFile(file);
      expect(result.isSuccess, isTrue);

      final books = await bookRepo.getBooks();
      final questions = await questionRepo.getQuestions(books.first.id);
      expect(questions.single.questionType, QuestionType.cloze);
      expect(questions.single.answer, ['cat', 'mat']);
    });
  });

  group('Bundled dev demo packages', () {
    test('every bundled demo imports cleanly', () async {
      for (final asset in DevDemoSeeder.demoPackageAssets) {
        final file = File(asset);
        expect(file.existsSync(), isTrue, reason: 'missing $asset');

        final result = await service.importFile(file);
        expect(
          result.isSuccess,
          isTrue,
          reason: '$asset failed: ${result.errorMessage}',
        );
      }
      expect(
        (await bookRepo.getBooks()).length,
        DevDemoSeeder.demoPackageAssets.length,
      );
    });
  });
}
