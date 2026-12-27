import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/ui/screens/practice/practice_session_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/app_harness.dart';
import '../support/fixtures.dart';
import '../support/sqlite.dart';

void main() {
  final harness = AppHarness();
  late UserAnswerRepository answers;

  setUpAll(useFfiSqlite);
  setUp(() async {
    await harness.setUp();
    answers = UserAnswerRepository(harness.appDb);
    await harness.db.insert('books', {
      'id': 1,
      'contentHash': 'quiz',
      'sourceName': 'quiz.ezp',
      'totalQuestions': 3,
      'createdAt': 0,
      'updatedAt': 0,
    });
    await harness.db.insert('nodes', {
      'id': 'n1',
      'bookId': 1,
      'sortOrder': 0,
      'depth': 0,
    });
    await QuestionRepository(harness.appDb).insertQuestions([
      multiSelectQuestion.copyWith(id: 1, sortOrder: 0),
      multiSelectQuestion.copyWith(id: 2, sortOrder: 1),
      flashcardQuestion.copyWith(nodeId: 'n1', sortOrder: 2),
    ]);
  });
  tearDown(harness.tearDown);

  Future<PracticeSessionController> open({bool preview = false}) async {
    final session = PracticeSessionController(
      bookId: 1,
      mode: preview
          ? StudySessionRepository.modePreview
          : StudySessionRepository.modePractice,
      database: harness.appDb,
      packages: PackageService(
        database: harness.appDb,
        paths: DirectoryAppPaths(harness.tmp),
      ),
    );
    addTearDown(session.dispose);
    await session.load(const BookScope());
    return session;
  }

  test(
    'drafts survive navigation and chapter reload without grading',
    () async {
      final session = await open();
      final first = session.current;
      final keys = ['A'];
      session.edit(first, keys);
      keys.clear();

      await session.changePage(1);
      expect(session.responses(session.current), isEmpty);
      // A callback from the old page must not affect either question.
      session.edit(first, ['C']);
      expect(await session.submit(first, ['C']), isNull);
      session.edit(session.current, ['B']);
      await session.changePage(0);
      expect(session.responses(first), ['A']);
      await session.load(const ChapterScope('n1'));
      expect(session.responses(session.current), ['A']);
      expect(session.responses(session.questions[1]), ['B']);
      expect(session.status(0), QuestionStatus.unanswered);
      expect(await answers.getUserAnswers(1), isEmpty);

      final reopened = await open();
      expect(reopened.responses(reopened.current), isEmpty);
    },
  );

  test(
    'deselecting every choice and reset both clear only the current draft',
    () async {
      final session = await open();
      session.edit(session.current, ['A']);
      await session.changePage(1);
      final second = session.current;
      session.edit(second, ['B']);
      session.edit(second, []);
      expect(session.responses(second), isEmpty);
      expect(await session.submit(second, []), isNull);

      session.edit(second, ['C']);
      await session.reset();
      expect(session.responses(second), isEmpty);
      expect(session.resetCount(second), 1);
      expect(session.responses(session.questions.first), ['A']);
      expect(await answers.getUserAnswers(1), isEmpty);
    },
  );

  test('only the first submission is graded and locked until reset', () async {
    final session = await open();
    final q = session.current;
    session.edit(q, ['A', 'C']);
    final pending = session.submit(q, session.responses(q));
    expect(session.busy(q), isTrue);
    expect(session.answer(q), isNull);
    expect(await session.submit(q, ['B']), isNull);
    expect(await pending, (correct: true, recovered: false));
    expect(session.busy(q), isFalse);
    expect(session.status(0), QuestionStatus.correct);
    session.edit(q, ['B']);
    expect(await session.submit(q, ['B']), isNull);
    expect(session.responses(q), ['A', 'C']);
    expect((await answers.getUserAnswer(q.id))!.responses, ['A', 'C']);

    await session.reset();
    expect(session.responses(q), isEmpty);
    expect(session.status(0), QuestionStatus.unanswered);
    expect(await answers.getUserAnswer(q.id), isNull);
  });

  test(
    'preview rejects edits, submissions and resets of saved answers',
    () async {
      final practice = await open();
      await practice.submit(practice.current, ['A']);
      final preview = await open(preview: true);
      await preview.reset();
      expect(preview.resetCount(preview.current), 0);
      expect(preview.status(0), QuestionStatus.wrong);
      await preview.changePage(1);
      preview.edit(preview.current, ['A']);
      expect(preview.responses(preview.current), isEmpty);
      expect(await preview.submit(preview.current, ['A', 'C']), isNull);
      final saved = await answers.getUserAnswers(1);
      expect(saved.keys, [practice.current.id]);
      expect(saved[practice.current.id]!.responses, ['A']);
    },
  );

  test(
    'a failed write keeps the draft and recovery credit for retry',
    () async {
      final session = await open();
      final q = session.current;
      expect(await session.submit(q, ['A']), (
        correct: false,
        recovered: false,
      ));
      await session.reset();
      session.edit(q, ['A', 'C']);
      await harness.db.execute('''
        CREATE TRIGGER fail_submit BEFORE INSERT ON user_answers
        BEGIN
          SELECT RAISE(ABORT, 'simulated answer write failure');
        END
      ''');
      await expectLater(
        session.submit(q, session.responses(q)),
        throwsA(isA<DatabaseException>()),
      );
      expect(session.isSaving, isFalse);
      expect(session.answer(q), isNull);
      expect(session.responses(q), ['A', 'C']);
      expect(session.status(0), QuestionStatus.unanswered);
      expect(await answers.getUserAnswer(q.id), isNull);

      await harness.db.execute('DROP TRIGGER fail_submit');
      expect(await session.submit(q, session.responses(q)), (
        correct: true,
        recovered: true,
      ));
      expect((await answers.getUserAnswer(q.id))!.isCorrect, isTrue);
    },
  );

  test(
    'revealing a flashcard saves an ungraded answer without a mistake',
    () async {
      final session = await open();
      await session.changePage(2);
      final q = session.current;
      expect(await session.submit(q, []), (correct: null, recovered: false));
      expect((await answers.getUserAnswer(q.id))!.isCorrect, isNull);
      expect(session.status(2), QuestionStatus.viewed);
      expect(
        await ReviewRepository(harness.appDb)
            .getQuestions(1, ReviewSet.mistakes),
        isEmpty,
      );
    },
  );

  test('stars and flashcards do not change graded accuracy', () async {
    final session = await open();
    await session.changePage(2);
    await session.submit(session.current, []);
    await session.toggleStar();
    final cards = (await answers.getProgressSummaries([1]))[1]!;
    expect(cards.accuracy, isNull);
    expect(cards.studiedCount, 1);
    expect(cards.viewedCount, 1);
    expect(session.status(2), QuestionStatus.viewed);

    await session.changePage(0);
    await session.submit(session.current, ['A', 'C']);
    final mixed = (await answers.getProgressSummaries([1]))[1]!;
    expect(mixed.accuracy, 100);
    expect(mixed.studiedCount, 2);
    expect(mixed.gradedCount, 1);

    await session.changePage(1);
    await session.submit(session.current, ['A']);
    await session.toggleStar();
    expect(session.status(1), QuestionStatus.wrong);
    expect(session.roundComplete, isTrue);
    final all = (await answers.getProgressSummaries([1]))[1]!;
    for (final progress in [all, session.roundProgress]) {
      expect(progress.viewedCount, 1);
      expect(progress.correctCount, 1);
      expect(progress.wrongCount, 1);
      expect(progress.accuracy, 50);
    }
    await session.reset();
    expect(session.roundComplete, isFalse);
    expect(session.roundProgress.accuracy, 100);
    expect(session.starred(session.current), isTrue);
    expect(session.status(1), QuestionStatus.unanswered);
  });

  test('a resumed round excludes old answers and retries preserve the original grade', () async {
    final first = await open();
    await first.submit(first.current, ['A']);
    final session = await open();
    expect(session.roundComplete, isFalse);
    expect(session.roundProgress.studiedCount, 0);
    await session.changePage(1);
    await session.submit(session.current, ['B']);
    expect(session.retryMistakes(), isNull);
    await session.changePage(2);
    await session.submit(session.current, []);
    expect(session.roundProgress.studiedCount, 2);
    expect(session.roundProgress.wrongCount, 1);
    expect(session.retryMistakes(), const QuestionIdsScope([2]));
    expect(session.roundComplete, isFalse);
    expect(session.status(0), QuestionStatus.unanswered);
    expect(session.responses(session.current), isEmpty);
    await session.reset();
    expect((await answers.getUserAnswer(2))!.isCorrect, isFalse);
    await session.savePosition();
    final resumed = await open();
    expect(resumed.index, 2);
    expect(resumed.status(1), QuestionStatus.wrong);
    expect(resumed.roundComplete, isFalse);

    expect(await session.submit(session.current, ['A', 'C']), (
      correct: true,
      recovered: true,
    ));
    expect(session.roundProgress.accuracy, 100);
    expect(session.retryMistakes(), isNull);
    expect((await answers.getUserAnswer(1))!.isCorrect, isFalse);
    expect((await answers.getUserAnswer(2))!.isCorrect, isTrue);
  });

  test(
    'retries respect transient paper order and never create sessions',
    () async {
      final session = await open();
      await session.load(const QuestionIdsScope([2, 1]));
      await session.changePage(1);
      await session.submit(session.current, ['A']);
      await session.changePage(0);
      await session.submit(session.current, ['B']);
      expect(session.retryMistakes(), const QuestionIdsScope([2, 1]));
      expect(session.current.id, 2);
      expect(session.roundProgress.studiedCount, 0);
      await session.changePage(1);
      expect(session.current.id, 1);
      final rows = await harness.db.query('study_sessions');
      expect(rows, hasLength(1));
      expect(rows.single['currentIndex'], 0);
    },
  );
}
