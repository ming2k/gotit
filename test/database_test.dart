import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/node.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/question_type.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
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
    late UserAnswerRepository answerRepo;
    late StudySessionRepository sessionRepo;

    setUp(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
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
      answerRepo = UserAnswerRepository(AppDatabase.instance);
      sessionRepo = StudySessionRepository(AppDatabase.instance);
    });

    tearDown(() async {
      await db.close();
    });

    Future<int> insertBook(String hash) {
      final now = DateTime.now().millisecondsSinceEpoch;
      return bookRepo.insertBook(
        Book(
          id: 0,
          contentHash: hash,
          sourceName: '$hash.ezp',
          name: 'Test Question Bank',
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    test('Insert and query books', () async {
      final bookId = await insertBook('pkg_test');
      expect(bookId, greaterThan(0));

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
      expect(books.first.displayName, 'Test Question Bank');

      final queried = await bookRepo.getBookById(bookId);
      expect(queried, isNotNull);
      expect(queried!.contentHash, 'pkg_test');
    });

    test('contentHash is unique (dedup identity)', () async {
      await insertBook('dup_hash');
      expect(() => insertBook('dup_hash'), throwsA(isA<DatabaseException>()));
    });

    test('Insert and query questions', () async {
      final bookId = await insertBook('pkg_test2');
      final qId = await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          content: 'What is 1 + 1?',
          answer: const ['2'],
        ),
      );
      expect(qId, greaterThan(0));

      final list = await questionRepo.getQuestions(bookId);
      expect(list.length, 1);
      expect(list.first.content, 'What is 1 + 1?');
      expect(list.first.answer, ['2']);
    });

    test('Deleting a book cascades to nodes, questions and answers', () async {
      final bookId = await insertBook('cascade_book');

      await db.insert(
        'nodes',
        Node(
          id: '$bookId/n0',
          bookId: bookId,
          title: 'Chapter',
          sortOrder: 0,
          depth: 0,
        ).toMap(),
      );

      final parentId = await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          nodeId: '$bookId/n0',
          content: 'Parent',
          questionType: QuestionType.passage,
        ),
      );
      final childId = await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          nodeId: '$bookId/n0',
          parentId: parentId,
          content: 'Child',
          answer: const ['A'],
        ),
      );
      await answerRepo.saveUserAnswer(
        bookId,
        childId,
        UserAnswer(bookId: bookId, questionId: childId, answeredAt: 1),
      );

      await bookRepo.deleteBook(bookId);

      expect(await questionRepo.getQuestions(bookId), isEmpty);
      expect(await db.query('nodes'), isEmpty);
      expect(await db.query('user_answers'), isEmpty);
    });

    test('Deleting a parent question cascades to its sub-questions', () async {
      final bookId = await insertBook('parent_cascade');
      final parentId = await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          content: 'Passage',
          questionType: QuestionType.passage,
        ),
      );
      await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          parentId: parentId,
          content: 'Sub A',
          answer: const ['A'],
        ),
      );
      await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          parentId: parentId,
          content: 'Sub B',
          answer: const ['B'],
        ),
      );

      expect((await questionRepo.getQuestions(bookId)).length, 3);

      await db.delete('questions', where: 'id = ?', whereArgs: [parentId]);

      // The parent and both of its sub-questions are removed together.
      expect((await questionRepo.getQuestions(bookId)), isEmpty);
    });

    test('keeps a single active session per book and mode', () async {
      final bookId = await insertBook('session_book');
      final now = DateTime.now().millisecondsSinceEpoch;

      final firstId = await sessionRepo.saveSession(
        StudySession(
          bookId: bookId,
          mode: 'Practice',
          startTime: now,
          lastActiveTime: now,
          totalQuestions: 10,
        ),
      );
      final secondId = await sessionRepo.saveSession(
        StudySession(
          bookId: bookId,
          mode: 'Practice',
          startTime: now,
          lastActiveTime: now,
          totalQuestions: 20,
        ),
      );

      expect(secondId, isNot(firstId));
      final active = await sessionRepo.getActiveSessionsPerMode([bookId]);
      expect(active[bookId]?['Practice']?.id, secondId);
    });

    test('getQuestionsByNode includes descendant chapters', () async {
      final bookId = await insertBook('subtree_book');
      await db.insert(
        'nodes',
        Node(
          id: 'root',
          bookId: bookId,
          title: 'Root',
          sortOrder: 0,
          depth: 0,
        ).toMap(),
      );
      await db.insert(
        'nodes',
        Node(
          id: 'child',
          bookId: bookId,
          parentId: 'root',
          title: 'Child',
          sortOrder: 0,
          depth: 1,
        ).toMap(),
      );
      await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          nodeId: 'root',
          content: 'R',
          answer: const ['A'],
          questionType: QuestionType.fillBlank,
        ),
      );
      await questionRepo.insertQuestion(
        Question(
          bookId: bookId,
          nodeId: 'child',
          content: 'C',
          answer: const ['B'],
          questionType: QuestionType.fillBlank,
        ),
      );

      final rootQuestions = await questionRepo.getQuestionsByNode('root');
      expect(rootQuestions.map((q) => q.content).toSet(), {'R', 'C'});

      final directOnly = await questionRepo.getQuestionsByNode(
        'root',
        includeDescendants: false,
      );
      expect(directOnly.map((q) => q.content).toList(), ['R']);
    });
  });
}
