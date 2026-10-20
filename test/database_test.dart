import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Database & Repositories Native Test', () {
    late Database db;
    late BookRepository bookRepo;
    late QuestionRepository questionRepo;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 21,
          onConfigure: (db) async {
            await db.execute('PRAGMA foreign_keys = ON;');
          },
          onCreate: (db, version) async {
            await AppDatabase.createSchema(db);
          },
        ),
      );
      AppDatabase.setMockInstance(db);
      bookRepo = BookRepository(AppDatabase.instance);
      questionRepo = QuestionRepository(AppDatabase.instance);
    });

    tearDown(() async {
      await db.close();
    });

    test('Insert and query books', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final bookId = await bookRepo.insertBook(
        Book(
          id: 0,
          filename: 'pkg_test',
          name: 'Test Question Bank',
          createdAt: now,
          updatedAt: now,
        ),
      );

      expect(bookId, greaterThan(0));

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
      expect(books.first.displayName, 'Test Question Bank');

      final queried = await bookRepo.getBookById(bookId);
      expect(queried, isNotNull);
      expect(queried!.filename, 'pkg_test');
    });

    test('Insert and query questions', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final bookId = await bookRepo.insertBook(
        Book(
          id: 0,
          filename: 'pkg_test2',
          name: 'Math Quiz',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final qId = await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          content: 'What is 1 + 1?',
          answer: '2',
        ),
      );

      expect(qId, greaterThan(0));

      final list = await questionRepo.getQuestions(bookId);
      expect(list.length, 1);
      expect(list.first.content, 'What is 1 + 1?');
      expect(list.first.answer, '2');
    });
  });
}
