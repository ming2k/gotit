import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  test(
    'persists completed test snapshot without mutating practice answers',
    () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppDatabase.schemaVersion,
          onConfigure: AppDatabase.configureConnection,
          onCreate: (db, version) => AppDatabase.createSchema(db),
        ),
      );
      addTearDown(db.close);
      final appDb = AppDatabase.attach(db);

      final now = DateTime.now().millisecondsSinceEpoch;
      final bookId = await db.insert('books', {
        'contentHash': 'result-book',
        'sourceName': 'results.ezp',
        'name': 'Results',
        'totalQuestions': 3,
        'totalNodes': 0,
        'sortOrder': 0,
        'createdAt': now,
        'updatedAt': now,
      });
      final correctId = await db.insert('questions', {
        'bookId': bookId,
        'content': 'Correct',
        'choices': '[]',
        'answer': '["A"]',
        'questionType': 'fill_blank',
        'sortOrder': 0,
      });
      final wrongId = await db.insert('questions', {
        'bookId': bookId,
        'content': 'Wrong',
        'choices': '[]',
        'answer': '["B"]',
        'questionType': 'fill_blank',
        'sortOrder': 1,
      });
      final skippedId = await db.insert('questions', {
        'bookId': bookId,
        'content': 'Skipped',
        'choices': '[]',
        'answer': '["C"]',
        'questionType': 'fill_blank',
        'sortOrder': 2,
      });
      Question question(int id) => Question(
        id: id,
        bookId: bookId,
        questionType: QuestionType.fillBlank,
        content: 'Original $id',
        parentContent: 'Passage',
        explanation: 'Explanation',
        answer: const ['A'],
      );

      final sessionRepo = StudySessionRepository(appDb);
      final sessionId = await sessionRepo.saveSession(
        StudySession(
          bookId: bookId,
          mode: 'Test',
          startTime: now,
          lastActiveTime: now,
          totalQuestions: 3,
        ),
        paper: [question(correctId), question(wrongId), question(skippedId)],
      );

      Future<void> save(int id, int book, {required bool submit}) =>
          sessionRepo.saveTestSnapshot(
            sessionId: id,
            bookId: book,

            answers: {},
            currentIndex: 0,
            elapsedSeconds: 1,
            submit: submit,
          );

      final practiceId = await sessionRepo.saveSession(
        StudySession(
          bookId: bookId,
          mode: StudySessionRepository.modePractice,
          startTime: now,
          lastActiveTime: now,
        ),
      );
      await expectLater(
        save(practiceId, bookId, submit: true),
        throwsStateError,
      );
      await expectLater(
        save(sessionId, bookId + 1, submit: true),
        throwsStateError,
      );
      await save(sessionId, bookId, submit: false);
      expect(
        (await sessionRepo.getSessionById(sessionId))!.isCompleted,
        isFalse,
      );

      await sessionRepo.saveTestSnapshot(
        sessionId: sessionId,
        bookId: bookId,
        answers: {
          correctId: UserAnswer(
            questionId: correctId,
            bookId: bookId,
            responses: const ['A'],
            isCorrect: true,
            answeredAt: now,
          ),
          wrongId: UserAnswer(
            questionId: wrongId,
            bookId: bookId,
            responses: const ['C'],
            isCorrect: false,
            answeredAt: now,
          ),
        },
        currentIndex: 2,
        submit: true,
        elapsedSeconds: 42,
      );

      await expectLater(
        save(sessionId, bookId, submit: false),
        throwsStateError,
      );
      await expectLater(
        save(sessionId, bookId, submit: true),
        throwsStateError,
      );
      await sessionRepo.updatePracticePosition(sessionId, 0, 1);

      final answers = await db.query('user_answers', orderBy: 'questionId');
      expect(answers, isEmpty);

      final session = await db.query(
        'study_sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      expect(session.single['totalQuestions'], 3);
      expect(session.single['isCompleted'], 1);
      expect(session.single['isActive'], 0);
      expect(session.single['elapsedSeconds'], 42);
      final snapshot = TestSnapshot.decode(
        session.single['answersJson'] as String,
      );
      expect(snapshot.map((e) => e.questionId), [
        correctId,
        wrongId,
        skippedId,
      ]);
      expect(snapshot.map((e) => e.isCorrect), [true, false, null]);
      await db.delete('books');
      expect(await sessionRepo.getSessionById(practiceId), isNull);
      final history = (await sessionRepo.getAllCompletedTests()).single;
      expect(history.bookId, isNull);
      expect(history.testBookName, 'Results');
      expect(history.testPackageHash, 'result-book');
      final paper = await sessionRepo.getTestQuestions(history.id);
      expect(paper, hasLength(3));
      expect(paper[correctId]!.content, 'Original $correctId');
      expect(paper[correctId]!.parentContent, 'Passage');
      expect(paper[correctId]!.answer, ['A']);
      expect(paper[correctId]!.explanation, 'Explanation');
      await sessionRepo.deleteSession(history.id);
      expect(await sessionRepo.getTestQuestions(history.id), isEmpty);
    },
  );
}
