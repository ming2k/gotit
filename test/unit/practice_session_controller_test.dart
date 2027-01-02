import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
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

  Future<PracticeSessionController> open({
    bool preview = false,
    PracticeScope scope = const BookScope(),
    int? roundId,
    bool fresh = false,
  }) async {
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
    await session.load(scope, roundId: roundId, fresh: fresh);
    return session;
  }

  test(
    'drafts survive reopening but stay isolated by round and scope',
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
      expect(session.responses(session.current), isEmpty);
      expect(session.responses(session.questions[1]), isEmpty);
      session.edit(session.current, ['D']);
      await session.load(const BookScope());
      expect(session.responses(session.current), ['A']);
      expect(session.responses(session.questions[1]), ['B']);
      expect(session.status(0), QuestionStatus.unanswered);
      expect(await answers.getUserAnswers(1), isEmpty);

      final reopened = await open();
      expect(reopened.responses(reopened.current), ['A']);
      final chapter = await open(scope: const ChapterScope('n1'));
      expect(chapter.responses(chapter.current), ['D']);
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
    expect(session.visibleAnswers, isEmpty);
    expect(await answers.getUserAnswer(q.id), isNull);
    final reopened = await open();
    expect(reopened.responses(reopened.current), isEmpty);
    expect(reopened.status(0), QuestionStatus.unanswered);
    expect(reopened.previous(reopened.current), isNull);
    await reopened.submit(reopened.current, ['B']);
    expect(reopened.previous(reopened.current), isNull);
  });

  test(
    'same-round resets cannot earn recovery or change the summary',
    () async {
      final session = await open(scope: const QuestionIdsScope([1]));
      final q = session.current;
      await session.submit(q, ['A']);
      await session.reset();
      expect(await session.submit(q, ['A', 'C']), (
        correct: true,
        recovered: false,
      ));
      expect(session.previous(q), isNull);
      expect(await session.changes(), isNull);
      await session.reset();
      await session.reset();
      final resumed = await open(roundId: session.round!.id);
      expect(resumed.responses(resumed.current), isEmpty);
      await resumed.submit(resumed.current, ['A', 'C']);
      expect(resumed.previous(resumed.current), isNull);
      expect(await resumed.changes(), isNull);

      final preview = await open(preview: true);
      final history = await preview.history(q);
      expect(history.single.answer.responses, ['A', 'C']);
      expect(history.single.round!.id, session.round!.id);
    },
  );

  test('withdrawn comparisons cannot reward a paper already open', () async {
    final bank = await open();
    await bank.submit(bank.current, ['B']);
    final selected = await open(scope: const QuestionIdsScope([1]));
    await bank.reset();
    expect(await selected.submit(selected.current, ['A', 'C']), (
      correct: true,
      recovered: false,
    ));
    expect(selected.previous(selected.current), isNull);
    expect(await selected.changes(), isNull);
  });

  test('resets preserve previous grades before and after a reload', () async {
    final first = await open();
    await first.submit(first.current, ['B']);
    await first.changePage(1);
    await first.submit(first.current, ['A', 'C']);
    final second = await open(fresh: true);
    final q = second.current;
    await second.submit(q, ['A', 'C']);
    await second.reset();
    expect(second.previous(q), isNull);
    expect(await second.submit(q, ['A', 'C']), (
      correct: true,
      recovered: true,
    ));
    expect(second.previous(q)!.responses, ['B']);
    await second.changePage(1);
    await second.submit(second.current, ['A']);
    await second.reset();
    final resumed = await open();
    expect(await resumed.submit(resumed.current, ['A', 'C']), (
      correct: true,
      recovered: false,
    ));
    expect(resumed.previous(resumed.current)!.responses, ['A', 'C']);
    await resumed.changePage(2);
    await resumed.submit(resumed.current, []);
    expect(await resumed.changes(), (corrected: 1, regressed: 0, before: null));
  });

  test(
    'a failed reset keeps the committed grade and feedback intact',
    () async {
      final session = await open();
      final q = session.current;
      await session.submit(q, ['A', 'C']);
      await PracticeRoundRepository(harness.appDb).end(session.round!.id);
      await expectLater(session.reset(), throwsStateError);
      expect(session.busy(q), isFalse);
      expect(session.resetCount(q), 0);
      expect(session.status(0), QuestionStatus.correct);
      expect(session.streak, 1);
      expect(session.responses(q), ['A', 'C']);
      final resumed = await open(roundId: session.round!.id, preview: true);
      expect(resumed.status(0), QuestionStatus.correct);
      expect(resumed.streak, 0);
      expect(resumed.responses(resumed.current), ['A', 'C']);
    },
  );

  test('the streak follows committed grades in submission order', () async {
    final session = await open();
    await session.changePage(1);
    await session.submit(session.current, ['A', 'C']);
    await session.changePage(0);
    await session.submit(session.current, ['B']);
    expect(session.streak, 0);
    await session.reset();
    expect(session.streak, 1);
    await session.submit(session.current, ['A', 'C']);
    await session.changePage(2);
    await session.submit(session.current, []);
    expect(session.streak, 2);
    await session.changePage(1);
    await session.reset();
    expect(session.streak, 1);
    await session.load(const BookScope(), fresh: true);
    expect(session.streak, 0);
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
      final prior = await open();
      await prior.submit(prior.current, ['B']);
      final session = await open(fresh: true);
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
      expect((await answers.getUserAnswer(q.id))!.responses, ['B']);
      final persisted = await PracticeRoundRepository(harness.appDb)
          .read(session.round!.id);
      expect(persisted.drafts[q.id], ['A', 'C']);
      expect(persisted.answers, isEmpty);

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

  test(
    'summary includes earlier visits and retries keep original grades',
    () async {
      final first = await open();
      await first.submit(first.current, ['A']);
      final session = await open();
      expect(session.roundComplete, isFalse);
      expect(session.roundProgress.studiedCount, 1);
      await session.changePage(1);
      await session.submit(session.current, ['B']);
      expect(await session.retryMistakes(), isNull);
      await session.changePage(2);
      await session.submit(session.current, []);
      expect(session.roundProgress.studiedCount, 3);
      expect(session.roundProgress.wrongCount, 2);
      expect(await session.retryMistakes(), const QuestionIdsScope([1, 2]));
      expect(session.round!.parentRoundId, first.round!.id);
      expect(session.roundComplete, isFalse);
      expect(session.status(0), QuestionStatus.unanswered);
      expect(session.responses(session.current), isEmpty);
      expect(session.previous(session.current), isNull);
      await session.reset();
      expect((await answers.getUserAnswer(1))!.isCorrect, isFalse);
      await session.changePage(1);
      final resumed = await open(roundId: session.round!.id);
      expect(resumed.index, 1);
      expect(resumed.status(1), QuestionStatus.unanswered);
      expect(resumed.roundComplete, isFalse);
      expect(await resumed.submit(resumed.current, ['A', 'C']), (
        correct: true,
        recovered: true,
      ));
      expect(resumed.previous(resumed.current)!.responses, ['B']);
      expect(resumed.roundProgress.accuracy, 100);
      expect(await resumed.retryMistakes(), isNull);
      expect((await answers.getUserAnswer(2))!.isCorrect, isFalse);
      expect((await answers.getLatestAnswers(1))[2]!.isCorrect, isTrue);
      final source = await open(roundId: first.round!.id, preview: true);
      expect(source.status(1), QuestionStatus.wrong);
      expect(source.roundProgress.accuracy, 0);
    },
  );

  test(
    'selected papers preserve order across resumable child rounds',
    () async {
      final session = await open(scope: const QuestionIdsScope([2, 1]));
      await session.changePage(1);
      await session.submit(session.current, ['A']);
      await session.changePage(0);
      await session.submit(session.current, ['B']);
      expect(await session.retryMistakes(), const QuestionIdsScope([2, 1]));
      expect(session.current.id, 2);
      expect(session.roundProgress.studiedCount, 0);
      await session.submit(session.current, ['A', 'C']);
      await session.changePage(1);
      final child = await open(roundId: session.round!.id);
      expect(child.current.id, 1);
      await child.submit(child.current, ['B']);
      expect(await child.changes(), (corrected: 1, regressed: 0, before: null));
      expect(await harness.db.query('study_sessions'), isEmpty);
      expect(await harness.db.query('practice_rounds'), hasLength(2));
      expect(await answers.getUserAnswers(1), isEmpty);
    },
  );

  test('a completed round resumes at the question reopened by reset', () async {
    final session = await open();
    await session.submit(session.current, ['A']);
    await session.changePage(1);
    await session.submit(session.current, ['B']);
    await session.changePage(2);
    await session.submit(session.current, []);
    expect(session.roundComplete, isTrue);
    await session.changePage(0);
    await session.reset();

    final resumed = await open();
    expect(resumed.round!.id, session.round!.id);
    expect(resumed.index, 0);
    expect(resumed.status(0), QuestionStatus.unanswered);
    expect(resumed.status(1), QuestionStatus.wrong);
    expect(resumed.status(2), QuestionStatus.viewed);
  });

  test('completed book rounds compare identical sets across visits', () async {
    final first = await open();
    await first.submit(first.current, ['A']);
    await first.changePage(1);
    await first.submit(first.current, ['A', 'C']);
    await first.changePage(2);
    await first.submit(first.current, []);
    expect(await first.changes(), isNull);

    final second = await open();
    expect(second.round!.number, 2);
    expect(second.roundProgress.studiedCount, 0);
    await second.submit(second.current, ['A', 'C']);
    await second.changePage(1);
    final resumed = await open();
    await resumed.submit(resumed.current, ['A', 'C']);
    await resumed.changePage(2);
    await resumed.submit(resumed.current, []);
    expect(resumed.roundProgress.accuracy, 100);
    expect(await resumed.changes(), (corrected: 1, regressed: 0, before: 50));
  });

  test(
    'mistake preview includes corrected questions and leaves active work alone',
    () async {
      const scope = ReviewScope(ReviewSet.mistakes);
      final session = await open();
      await session.submit(session.current, ['A']);
      await session.changePage(1);
      await session.submit(session.current, ['B']);
      final round = await open(scope: scope);
      final repo = PracticeRoundRepository(harness.appDb);
      expect(round.questions.map((q) => q.id), [1, 2]);
      await round.submit(round.current, ['A', 'C']);
      await round.changePage(1);
      round.edit(round.current, ['C']);
      await round.load(scope);
      final before = await repo.read(round.round!.id);
      final preview = await open(scope: scope, preview: true);
      expect(preview.questions.map((q) => q.id), [1, 2]);
      expect(preview.status(0), QuestionStatus.correct);
      final history = await preview.history(preview.current);
      expect(history.map((a) => a.answer.isCorrect), [true, false]);
      await preview.changePage(1);
      expect(preview.responses(preview.current), ['B']);
      expect(preview.round, isNull);
      final after = await repo.read(before.round.id);
      expect(after.round.lastActiveAt, before.round.lastActiveAt);
      expect(after.drafts[2], ['C']);
      expect(after.round.progress.studiedCount, 1);
      expect(await repo.list(), hasLength(2));

      final resumed = await open(scope: scope);
      expect(resumed.index, 1);
      expect(resumed.questions.map((q) => q.id), [1, 2]);
      expect(resumed.responses(resumed.current), ['C']);
      final fresh = await open(scope: scope, fresh: true);
      expect(fresh.questions.map((q) => q.id), [2]);
      expect(fresh.responses(fresh.current), isEmpty);
      expect(fresh.round!.number, 2);
      final archived = await open(roundId: resumed.round!.id);
      expect(archived.isPreview, isTrue);
      expect(archived.status(1), QuestionStatus.unanswered);
      expect(archived.responses(archived.questions.last), isEmpty);
      expect(await archived.history(archived.current), isEmpty);
      await archived.reset();
      expect((await repo.read(archived.round!.id)).drafts[2], ['C']);
    },
  );

  test(
    'star changes affect the next paper, including unseen and ungraded items',
    () async {
      const scope = ReviewScope(ReviewSet.starred);
      final session = await open();
      await session.toggleStar();
      await session.changePage(2);
      await session.toggleStar();
      final starred = await open(scope: scope);
      expect(starred.questions, hasLength(2));
      await starred.toggleStar();
      await starred.submit(starred.current, ['A']);
      await starred.changePage(1);
      final resumed = await open(scope: scope);
      expect(resumed.index, 1);
      expect(resumed.questions, hasLength(2));
      await resumed.submit(resumed.current, []);
      expect(resumed.roundComplete, isTrue);
      expect(resumed.roundProgress.gradedCount, 1);
      expect(resumed.roundProgress.viewedCount, 1);
      final next = await open(scope: scope);
      expect(next.questions, hasLength(1));
      expect(next.round!.number, 2);
      expect(next.responses(next.current), isEmpty);
      expect(await answers.getUserAnswers(1), isEmpty);
    },
  );

  test(
    'active review session stays stable mid-visit and syncs changes on reopen',
    () async {
      const scope = ReviewScope(ReviewSet.starred);
      final bank = await open();
      await bank.toggleStar(); // star Q1
      await bank.changePage(1);
      await bank.toggleStar(); // star Q2

      final starred = await open(scope: scope);
      expect(starred.questions.map((q) => q.id), [1, 2]);
      // Unstarring Q1 mid-session leaves Q1 on screen so it can still be
      // answered or re-starred without shifting pages.
      await starred.toggleStar();
      expect(starred.starred(starred.current), isFalse);
      expect(starred.questions.map((q) => q.id), [1, 2]);
      await starred.submit(starred.current, ['A', 'C']);

      // Unstar untouched Q2 mid-session and leave without answering it, then
      // star Q3 in whole-bank practice.
      await starred.changePage(1);
      await starred.toggleStar();
      expect(starred.questions.map((q) => q.id), [1, 2]);

      await bank.changePage(2);
      final thirdId = bank.current.id;
      await bank.toggleStar(); // star third question (flashcard)

      final resumed = await open(scope: scope);
      expect(resumed.round!.id, starred.round!.id);
      expect(resumed.questions.map((q) => q.id), [1, thirdId]);
      expect(resumed.index, 1);
      expect(resumed.current.id, thirdId);
      expect(resumed.status(0), QuestionStatus.correct);
      expect(resumed.status(1), QuestionStatus.unanswered);
    },
  );
}
