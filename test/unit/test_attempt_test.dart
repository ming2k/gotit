import 'dart:convert';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/ui/screens/test/test_attempt.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);
  final harness = AppHarness();
  late StudySessionRepository sessions;
  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
    sessions = StudySessionRepository(harness.appDb);
  });
  tearDown(harness.tearDown);

  Future<TestAttempt?> start({String? chapter}) =>
      TestAttempt.start(harness.appDb, bookId: 1, nodeId: chapter, count: 20);

  Future<TestAttempt> resume(int id) =>
      TestAttempt.resume(harness.appDb, bookId: 1, nodeId: null, sessionId: id);

  test(
    'resume uses the archived order, content, progress and elapsed time',
    () async {
      final test = (await start())!;
      test.edit(['A']);
      test.goTo(1);
      await test.save();
      final id = (await sessions.getActiveTests()).single.session.id;
      await harness.db.update('study_sessions', {'elapsedSeconds': 73});
      await harness.db.update('questions', {'content': 'edited elsewhere'});
      final restored = await resume(id);
      expect(
        restored.questions.map((q) => q.id),
        test.questions.map((q) => q.id),
      );
      expect(restored.questions.first.content, test.questions.first.content);
      expect(restored.index, 1);
      expect(restored.elapsedSeconds, 73);
      expect(restored.answers.values.single.responses, ['A']);
      restored.edit(['B']);
      await restored.save(submit: true);
      await expectLater(test.save(), throwsStateError);
      await expectLater(sessions.discardActiveTest(id), throwsStateError);
      await expectLater(resume(id), throwsStateError);
      final completed = (await sessions.getAllCompletedTests()).single;
      expect(completed.id, id);
      expect(completed.elapsedSeconds, 73);
      expect(
        TestSnapshot.decode(completed.answersJson).map((e) => e.isCorrect),
        [true, false],
      );
      expect(await harness.db.query('user_answers'), isEmpty);
    },
  );

  test('resumed drafts grade responses against the frozen paper', () async {
    final test = (await start())!;
    test.edit(['B']);
    await test.save();
    final draft = (await sessions.getActiveTests()).single.session;
    final snapshot = jsonDecode(draft.answersJson!) as List;
    snapshot.first['isCorrect'] = true;
    await harness.db.update('study_sessions', {
      'answersJson': jsonEncode(snapshot),
    });
    final restored = await resume(draft.id);
    expect(restored.answers.values.single.isCorrect, isFalse);
    await restored.save(submit: true);
    final completed = (await sessions.getAllCompletedTests()).single;
    expect(TestSnapshot.decode(completed.answersJson).first.isCorrect, isFalse);
  });

  test(
    'a second start never replaces the active paper in the same scope',
    () async {
      final original = (await start())!;
      final id = (await sessions.getActiveTests()).single.session.id;
      await expectLater(start(), throwsA(isA<DatabaseException>()));
      expect((await sessions.getActiveTests()).single.session.id, id);
      await start(chapter: 'n1');
      expect(await sessions.getActiveTests(), hasLength(2));
      await sessions.discardActiveTest(id);
      expect(await sessions.getTestQuestions(id), isEmpty);
      await expectLater(original.save(), throwsStateError);
      expect((await sessions.getActiveTests()).single.chapter, 'Atoms');
      expect(await start(), isNotNull);
    },
  );

  test(
    'a missing frozen question cannot silently generate a new test',
    () async {
      await start();
      final id = (await sessions.getActiveTests()).single.session.id;
      await harness.db.delete('test_questions', where: 'questionId = 1');
      await expectLater(resume(id), throwsStateError);
      expect((await sessions.getActiveTests()).single.session.id, id);
      expect(await sessions.getTestQuestions(id), hasLength(1));
    },
  );

  test(
    'sampling respects descendants and count and excludes ungraded questions',
    () async {
      final questions = QuestionRepository(harness.appDb);
      await harness.db.insert('nodes', {
        'id': 'child',
        'bookId': 1,
        'parentId': 'n1',
        'depth': 1,
        'sortOrder': 0,
      });
      await questions.insertQuestions([
        const Question(
          id: 3,
          bookId: 1,
          nodeId: 'child',
          questionType: QuestionType.passage,
          content: 'Passage',
        ),
        const Question(
          id: 4,
          bookId: 1,
          nodeId: 'child',
          parentId: 3,
          questionType: QuestionType.fillBlank,
          answer: ['A'],
        ),
        const Question(
          id: 5,
          bookId: 1,
          nodeId: 'child',
          questionType: QuestionType.flashcard,
        ),
      ]);
      expect(
        (await questions.drawTestPaper(1, count: 100)).map((q) => q.id),
        unorderedEquals([1, 2, 4]),
      );
      expect(
        await questions.drawTestPaper(1, nodeId: 'n1', count: 1),
        hasLength(1),
      );
      expect(await questions.drawTestPaper(2, nodeId: 'n1', count: 1), isEmpty);
      expect(
        (await start(chapter: 'n1'))!.questions.map((q) => q.id),
        unorderedEquals([1, 2, 4]),
      );
      final q = (await start(chapter: 'child'))!.questions.single;
      expect(q.id, 4);
      expect(q.parentContent, 'Passage');
      expect(await start(chapter: 'missing'), isNull);
    },
  );
}
