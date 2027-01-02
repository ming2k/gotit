import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  final harness = AppHarness();
  setUpAll(useWidgetSqlite);
  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
  });
  tearDown(harness.tearDown);

  final first = find.byKey(AppKeys.quizChoiceCard('A'));
  final next = find.byKey(AppKeys.practiceNextButton);

  testWidgets('reset only clears the displayed answer after commit', (
    tester,
  ) async {
    await harness.settings.setShowAnalysis(false);
    await harness.settings.setAutoAdvance(false);
    await harness.db.update('questions', {'explanation': 'A hint.'});
    await harness.pump(tester, const PracticeScreen(bookId: 1));
    final strings = tester.element(next).l10n;
    Future<void> tap(Key key) async {
      await tester.tap(find.byKey(key).hitTestable());
      await tester.pumpAndSettle();
    }

    Future<void> reset() async {
      await tap(AppKeys.practiceMoreMenu);
      await tap(AppKeys.practiceResetButton);
    }

    await tap(AppKeys.quizChoiceCard('B'));
    await tap(AppKeys.practiceShowExplanationButton);
    expect(find.text(strings.explanation), findsOneWidget);
    await harness.db.execute('''
      CREATE TRIGGER fail_reset BEFORE UPDATE OF attemptId ON practice_round_items
      WHEN NEW.attemptId IS NULL
      BEGIN
        SELECT RAISE(ABORT, 'simulated reset failure');
      END
    ''');
    await reset();
    expect(find.text(strings.practiceUpdateFailed), findsOneWidget);
    expect(tester.widget<QuizChoiceCard>(first).showAnswer, isTrue);
    expect(find.text(strings.explanation), findsOneWidget);
    await harness.db.execute('DROP TRIGGER fail_reset');

    await reset();
    expect(tester.widget<QuizChoiceCard>(first).showAnswer, isFalse);
    expect(find.text(strings.explanation), findsNothing);
    await tap(AppKeys.quizChoiceCard('A'));
    expect(find.text(strings.explanation), findsNothing);
    expect(find.byKey(AppKeys.practiceComparison), findsNothing);
    await harness.drain(tester);

    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1, mode: StudySessionRepository.modePreview),
    );
    expect(find.text('A · ${strings.correct}'), findsOneWidget);
    expect(find.text('B · ${strings.wrong}'), findsNothing);
    expect(find.byKey(AppKeys.practiceAttempt('1_1')), findsNothing);
    await harness.drain(tester);
  });

  testWidgets(
    'a choice accepts a tap immediately after moving within a chapter',
    (tester) async {
      await harness.pump(
        tester,
        const PracticeScreen(bookId: 1, scope: ChapterScope('n1')),
      );
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(first.hitTestable(), findsOneWidget);
      await tester.tap(first);
      await tester.pumpAndSettle();
      final repo = PracticeRoundRepository(harness.appDb);
      expect(await repo.history(1), isEmpty);
      expect((await repo.history(2)).single.answer.responses, ['A']);
      await harness.drain(tester);
    },
  );

  testWidgets(
    'fill drafts and position survive leaving the page and reopening',
    (tester) async {
      await harness.db.update('questions', {
        'questionType': 'fill_blank',
        'choices': '[]',
        'answer': '["Oxygen"]',
      }, where: 'id = 2');
      await harness.pump(tester, const PracticeScreen(bookId: 1));
      await tester.tap(next);
      await tester.pumpAndSettle();
      final field = find.byKey(AppKeys.clozeInputField(0));
      await tester.enterText(field, 'Oxy');
      await tester.enterText(field, 'Oxyg');
      await tester.pumpAndSettle();
      await harness.drain(tester);
      await harness.pump(tester, const PracticeScreen(bookId: 1));
      expect(find.text('2 / 2'), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, 'Oxyg');
      expect(await harness.db.query('answer_attempts'), isEmpty);
      await harness.drain(tester);
    },
  );

  testWidgets(
    'summary compares completed rounds and counts work from before exit',
    (tester) async {
      final rounds = PracticeRoundRepository(harness.appDb);
      final previous = (await rounds.open(1, const BookScope()))!;
      for (final id in previous.questionIds) {
        await rounds.submit(
          previous.round.id,
          UserAnswer(
            bookId: 1,
            questionId: id,
            answeredAt: 1,
            responses: [id == 1 ? 'A' : 'B'],
            isCorrect: id == 1,
          ),
        );
      }
      await harness.pump(tester, const PracticeScreen(bookId: 1));
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
      await harness.drain(tester);

      await harness.pump(tester, const PracticeScreen(bookId: 1));
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('1/2'), findsNothing);
      final strings = tester.element(next).l10n;
      expect(
        find.bySemanticsLabel(strings.studiedProgress(1, 2)),
        findsOneWidget,
      );
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(strings.gradedAccuracy(2, 2, 100)),
        findsOneWidget,
      );
      expect(find.text(strings.practiceScoreChange(50, 100)), findsOneWidget);
      expect(find.text(strings.practiceChanges(1, 0)), findsOneWidget);
      await harness.drain(tester);
    },
  );

  testWidgets('retry after a question load error reopens the committed round', (
    tester,
  ) async {
    // Fail during decoding, after opening the new paper has already committed.
    final rounds = PracticeRoundRepository(harness.appDb);
    await harness.db.update('questions', {
      'sortOrder': 'invalid',
    }, where: 'id = 1');
    await harness.pump(tester, const PracticeScreen(bookId: 1, fresh: true));
    final id = (await rounds.list()).single.id;
    await harness.db.update('questions', {'sortOrder': 1}, where: 'id = 1');
    await harness.tapWithIo(tester, find.byKey(AppKeys.errorRetryButton));
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect((await rounds.list()).map((r) => r.id), [id]);
    await harness.drain(tester);
  });

  testWidgets(
    'feedback for a previously unseen starred item waits for the reader',
    (tester) async {
      final stars = ReviewRepository(harness.appDb);
      for (final id in [1, 2]) {
        await stars.setStarred(1, id, true);
      }
      await harness.pump(
        tester,
        const PracticeScreen(bookId: 1, scope: ReviewScope(ReviewSet.starred)),
      );
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceComparison), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      await harness.drain(tester);
    },
  );

  for (final locale in [const Locale('en'), const Locale('zh')]) {
    testWidgets(
      'mistake review hides prior answers until submission and previews history ($locale)',
      (tester) async {
        final answers = UserAnswerRepository(harness.appDb);
        final repo = PracticeRoundRepository(harness.appDb);
        for (final id in [1, 2]) {
          await answers.saveUserAnswer(
            1,
            id,
            const UserAnswer(responses: ['B'], isCorrect: false, answeredAt: 0),
          );
        }
        const scope = ReviewScope(ReviewSet.mistakes);
        Future<void> open({bool preview = false, int? id}) => harness.pump(
          tester,
          PracticeScreen(
            bookId: 1,
            scope: scope,
            roundId: id,
            mode: preview
                ? StudySessionRepository.modePreview
                : StudySessionRepository.modePractice,
          ),
          locale: locale,
          textScale: 2,
          surface: const Size(320, 568),
        );
        await open();
        final strings = tester.element(next).l10n;
        final id = (await repo.list()).single.id;
        expect(find.byKey(AppKeys.practiceComparison), findsNothing);
        expect(find.byKey(AppKeys.practiceHistory), findsNothing);
        expect(tester.widget<QuizChoiceCard>(first).showAnswer, isFalse);
        await tester.ensureVisible(first);
        await tester.pumpAndSettle();
        await tester.tap(first.hitTestable());
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        // Even with auto-advance enabled, the comparison stays put for reading.
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.byKey(AppKeys.practiceComparison), findsOneWidget);
        expect(
          find.textContaining('${strings.practiceLastAnswer}  B'),
          findsOneWidget,
        );
        expect(
          find.textContaining('${strings.practiceThisAnswer}  A'),
          findsOneWidget,
        );
        expect(
          find.textContaining('${strings.correctAnswerLabel}  A'),
          findsOneWidget,
        );
        await harness.drain(tester);

        // Later work must appear in live history only, never in the saved paper.
        await answers.saveUserAnswer(
          1,
          1,
          const UserAnswer(responses: ['B'], isCorrect: false, answeredAt: 0),
        );
        final activity = (await repo.read(id)).round.lastActiveAt;
        await open(preview: true, id: id);
        expect(find.byKey(AppKeys.practiceHistory), findsNothing);
        expect(find.byKey(AppKeys.practiceMoreMenu), findsNothing);
        expect(
          find.textContaining('${strings.practiceThisAnswer}  A'),
          findsOneWidget,
        );
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.practiceComparison), findsNothing);
        expect((await repo.read(id)).round.currentIndex, 0);
        await harness.drain(tester);

        await open(preview: true);
        expect(find.text(strings.practiceAnswers), findsOneWidget);
        expect(find.byKey(AppKeys.practiceAttempt('1_2')), findsOneWidget);
        expect(find.text('B · ${strings.wrong}'), findsNWidgets(2));
        expect(find.text('A · ${strings.correct}'), findsOneWidget);
        expect((await repo.read(id)).round.lastActiveAt, activity);
        expect(await repo.list(), hasLength(1));
        await harness.drain(tester);
      },
    );
  }
}
