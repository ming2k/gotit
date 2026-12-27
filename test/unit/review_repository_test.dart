import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/database/sqlite_ids.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  late Database db;
  late AppDatabase appDb;
  late ReviewRepository reviews;
  late UserAnswerRepository answers;
  late StudySessionRepository sessions;

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    appDb = AppDatabase.attach(db);
    reviews = ReviewRepository(appDb);
    answers = UserAnswerRepository(appDb);
    sessions = StudySessionRepository(appDb);

    for (final bookId in [1, 2]) {
      await db.insert('books', {
        'id': bookId,
        'contentHash': 'book-$bookId',
        'sourceName': 'book-$bookId.ezp',
        'totalQuestions': 3,
        'createdAt': 0,
        'updatedAt': 0,
      });
    }
    await db.insert('nodes', {
      'id': 'ch1',
      'bookId': 1,
      'sortOrder': 0,
      'depth': 0,
    });
    // Inserted out of book order to prove sets come back sorted.
    await QuestionRepository(appDb).insertQuestions([
      for (final (id, order) in [(3, 2), (1, 0), (2, 1)])
        Question(id: id, bookId: 1, nodeId: 'ch1', sortOrder: order),
      const Question(id: 4, bookId: 2),
    ]);
  });

  tearDown(() => db.close());

  Future<void> answer(int questionId, bool correct, {int bookId = 1}) =>
      answers.saveUserAnswer(
        bookId,
        questionId,
        UserAnswer(responses: const ['x'], isCorrect: correct, answeredAt: 0),
      );

  List<int> ids(List<Question> questions) => [for (final q in questions) q.id];

  test('large ID filters reserve space for other SQLite arguments', () {
    final ids = [for (var i = 1; i <= 1997; i++) i, 1, 1996];
    final batches = sqliteIdBatches(ids, reserved: 1).toList();
    expect(batches.map((batch) => batch.$2.length), [998, 998, 1]);
    expect(batches.expand((batch) => batch.$2), ids.toSet().toList());
    for (final (placeholders, values) in batches) {
      expect(placeholders.split(','), everyElement('?'));
      expect(placeholders.split(','), hasLength(values.length));
    }
  });

  test(
    'library and review include matches beyond the first ID batch',
    () async {
      await answer(1, true);
      await answer(4, false, bookId: 2);
      await reviews.setStarred(2, 4, true);
      await sessions.saveSession(
        const StudySession(
          bookId: 2,
          mode: StudySessionRepository.modePractice,
          startTime: 1,
          lastActiveTime: 1,
          totalQuestions: 1,
        ),
      );
      final books = [1, for (var i = 3; i < 1100; i++) i, 2, 1];
      final counts = await reviews.getCounts(bookIds: books);
      expect(counts.keys, unorderedEquals([1, 2]));
      expect(counts[2]!.mistakes, 1);
      expect(counts[2]!.starred, 1);
      final progress = await answers.getProgressSummaries(books);
      expect(progress[1]!.accuracy, 100);
      expect(progress[2]!.accuracy, 0);
      expect((await sessions.getLatestActivePractice(books)).keys, [2]);
    },
  );

  group('review sets', () {
    test('mistakes are questions whose latest answer is wrong', () async {
      await answer(1, false);
      await answer(3, false);
      await answer(2, true);
      expect(ids(await reviews.getQuestions(1, ReviewSet.mistakes)), [1, 3]);

      // Answering correctly takes a question out of the set.
      await answer(1, true);
      expect(ids(await reviews.getQuestions(1, ReviewSet.mistakes)), [3]);
    });

    test('starring is idempotent and independent of answers', () async {
      await reviews.setStarred(1, 3, true);
      await reviews.setStarred(1, 3, true);
      await reviews.setStarred(1, 1, true);
      expect(await reviews.getStarredIds(1), {1, 3});
      expect(ids(await reviews.getQuestions(1, ReviewSet.starred)), [1, 3]);

      // A star is not an answer, so it never counts as progress.
      final progress = await answers.getProgressSummaries([1]);
      expect(progress[1], isNull);

      await answer(3, false);
      await answers.clearAnswer(3);
      await answers.clearBookProgress(1);
      expect(await reviews.getStarredIds(1), {1, 3});

      await reviews.setStarred(1, 3, false);
      expect(await reviews.getStarredIds(1), {1});
    });

    test('getCounts reports every requested book in one query', () async {
      await answer(1, false);
      await answer(4, false, bookId: 2);
      await reviews.setStarred(1, 2, true);

      final counts = await reviews.getCounts();
      expect(counts.keys, unorderedEquals([1, 2]));
      expect(counts[1]!.mistakes, 1);
      expect(counts[1]!.starred, 1);
      expect(counts[2]!.of(ReviewSet.mistakes), 1);
      expect(counts[2]!.of(ReviewSet.starred), 0);

      final onlyTwo = await reviews.getCounts(bookIds: [2]);
      expect(onlyTwo.keys, [2]);
      expect(await reviews.getCounts(bookIds: []), isEmpty);
    });

    test('deleting a book removes its stars', () async {
      await reviews.setStarred(1, 1, true);
      await db.delete('books', where: 'id = ?', whereArgs: [1]);
      expect(await reviews.getStarredIds(1), isEmpty);
    });
  });

  group('scoped practice sessions', () {
    StudySession practice({String? nodeId, int lastActive = 0}) => StudySession(
      bookId: 1,
      mode: StudySessionRepository.modePractice,
      startTime: lastActive,
      lastActiveTime: lastActive,
      totalQuestions: 3,
      nodeId: nodeId,
    );

    test('a chapter session never retires the whole-book session', () async {
      final bookSession = await sessions.saveSession(practice(lastActive: 1));
      final chapterSession = await sessions.saveSession(
        practice(nodeId: 'ch1', lastActive: 2),
      );

      expect((await sessions.findActive(1, 'Practice'))?.id, bookSession);
      expect(
        (await sessions.findActive(1, 'Practice', nodeId: 'ch1'))?.id,
        chapterSession,
      );

      // Restarting the chapter retires only the old chapter session.
      final restarted = await sessions.saveSession(
        practice(nodeId: 'ch1', lastActive: 3),
      );
      expect((await sessions.findActive(1, 'Practice'))?.id, bookSession);
      expect(
        (await sessions.findActive(1, 'Practice', nodeId: 'ch1'))?.id,
        restarted,
      );
    });

    test('latest active practice is the most recently touched scope', () async {
      await sessions.saveSession(practice(lastActive: 5));
      await sessions.saveSession(practice(nodeId: 'ch1', lastActive: 9));

      final latest = await sessions.getLatestActivePractice([1, 2]);
      expect(latest.keys, [1]);
      expect(latest[1]!.scope, const ChapterScope('ch1'));
    });

    test('completed tests are listed newest first', () async {
      for (final (time, completed) in [(1, true), (3, true), (2, false)]) {
        await sessions.saveSession(
          StudySession(
            bookId: 1,
            mode: StudySessionRepository.modeTest,
            startTime: time,
            lastActiveTime: time,
            totalQuestions: 3,
            isCompleted: completed,
            isActive: false,
          ),
          paper: List.generate(3, (i) => Question(id: i + 1, bookId: 1)),
        );
      }
      final tests = await sessions.getAllCompletedTests();
      expect(tests.map((t) => t.lastActiveTime), [3, 1]);
    });
  });
}
