import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/study_result_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'persists answers, SRS state, and session snapshot atomically',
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

      final now = DateTime.now().millisecondsSinceEpoch;
      final bookId = await db.insert('books', {
        'contentHash': 'result-book',
        'sourceName': 'results.ezp',
        'name': 'Results',
        'totalQuestions': 2,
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

      AppDatabase.setMockInstance(db);
      final sessionRepo = StudySessionRepository(AppDatabase.instance);
      final sessionId = await sessionRepo.saveSession(
        StudySession(
          bookId: bookId,
          mode: 'Test',
          startTime: now,
          lastActiveTime: now,
          totalQuestions: 2,
        ),
      );

      final results = StudyResultRepository(AppDatabase.instance);
      await results.persistTestResults(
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
        currentIndex: 1,
        totalQuestions: 2,
        elapsedSeconds: 42,
      );

      final answers = await db.query('user_answers', orderBy: 'questionId');
      expect(answers, hasLength(2));
      expect(answers.first['everWrong'], 0);
      expect(answers.last['everWrong'], 1);

      final srs = await db.query('srs_reviews', orderBy: 'questionId');
      expect(srs, hasLength(2));

      final session = await db.query(
        'study_sessions',
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      expect(session.single['isCompleted'], 1);
      expect(session.single['isActive'], 0);
      expect(session.single['elapsedSeconds'], 42);
      final snapshot =
          jsonDecode(session.single['answersJson'] as String) as List;
      expect(snapshot, hasLength(2));
    },
  );
}
