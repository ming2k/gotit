import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/domain/services/book_importer.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('BookImporter Native Import Test', () {
    late Database db;
    late BookImporter importer;
    late BookRepository bookRepo;
    late QuestionRepository questionRepo;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 21,
          onCreate: (db, version) async {
            await AppDatabase.createSchema(db);
          },
        ),
      );
      AppDatabase.setMockInstance(db);
      importer = BookImporter(AppDatabase.instance);
      bookRepo = BookRepository(AppDatabase.instance);
      questionRepo = QuestionRepository(AppDatabase.instance);
    });

    tearDown(() async {
      await db.close();
    });

    test('Imports structured package data with hierarchy and questions', () async {
      final sampleData = {
        'name': 'Sample Biology',
        'description': 'Basic Biology Quiz',
        'icon': 'science',
        'nodes': [
          {
            'title': 'Cell Structure',
            'questions': [
              {
                'content': 'What is the powerhouse of the cell?',
                'choices': [
                  {'key': 'A', 'content': 'Nucleus'},
                  {'key': 'B', 'content': 'Mitochondria'},
                  {'key': 'C', 'content': 'Ribosome'},
                ],
                'answer': 'B',
                'explanation': 'Mitochondria generate ATP.',
                'question_type': 'multiple_choice',
              },
            ],
            'children': [
              {
                'title': 'Organelles',
                'questions': [
                  {
                    'content': 'The rough ER has ribosomes attached.',
                    'choices': [
                      {'key': 'A', 'content': 'True'},
                      {'key': 'B', 'content': 'False'},
                    ],
                    'answer': 'A',
                    'question_type': 'true_false',
                  },
                ],
              },
            ],
          },
        ],
      };

      final error = await importer.importData(sampleData, 'bio_pkg_001');
      expect(error, isNull);

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
      final book = books.first;
      expect(book.name, 'Sample Biology');
      expect(book.totalQuestions, 2);
      expect(book.totalNodes, 2);

      final questions = await questionRepo.getQuestions(book.id);
      expect(questions.length, 2);
      expect(questions[0].content, 'What is the powerhouse of the cell?');
      expect(questions[0].answer, 'B');
      expect(questions[1].content, 'The rough ER has ribosomes attached.');
      expect(questions[1].answer, 'A');
    });

    test('Duplicate import is ignored gracefully', () async {
      final sampleData = {
        'name': 'Sample',
        'nodes': [],
      };

      await importer.importData(sampleData, 'duplicate_pkg');
      final error = await importer.importData(sampleData, 'duplicate_pkg');
      expect(error, isNull);

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
    });
  });
}
