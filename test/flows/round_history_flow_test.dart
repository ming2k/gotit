import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/practice_round.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/book_detail/book_detail_screen.dart';
import 'package:gotit/ui/screens/practice/components/answer_history.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);
  final harness = AppHarness();
  late PracticeRoundRepository repo;
  late ReviewRepository review;
  const starred = ReviewScope(ReviewSet.starred);

  setUp(() async {
    await harness.setUp(
      preferences: {SettingsRepository.keyAutoAdvance: false},
    );
    await harness.seedChemistryBook();
    repo = PracticeRoundRepository(harness.appDb);
    review = ReviewRepository(harness.appDb);
    for (final id in [1, 2]) {
      await review.setStarred(1, id, true);
    }
  });
  tearDown(harness.tearDown);

  Future<PracticeRound> complete({required bool firstCorrect}) async {
    final paper = (await repo.open(1, starred))!;
    for (final id in paper.questionIds) {
      final correct = id == 1 ? firstCorrect : !firstCorrect;
      await repo.submit(
        paper.round.id,
        UserAnswer(
          bookId: 1,
          questionId: id,
          responses: [correct ? 'A' : 'B'],
          isCorrect: correct,
          answeredAt: 100 + id,
        ),
      );
    }
    return (await repo.read(paper.round.id)).round;
  }

  Future<void> tap(WidgetTester tester, Key key) async {
    final target = find.byKey(key);
    if (target.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        target,
        180,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'Compare, review and repeat the same saved paper at 2x ($locale)',
      (tester) async {
        final first = await complete(firstCorrect: false);
        final second = await complete(firstCorrect: true);
        await review.setStarred(1, 2, false);
        await harness.pump(
          tester,
          const BookDetailScreen(bookId: 1),
          locale: locale,
          surface: compactPhoneSize,
          textScale: maxSupportedTextScale,
        );
        final strings = tester
            .element(find.byKey(AppKeys.bookDetailHistoryTab))
            .l10n;
        await tap(tester, AppKeys.bookDetailHistoryTab);
        await tap(tester, AppKeys.roundTile(second.id));
        expect(find.text(strings.practiceScoreChange(50, 50)), findsOneWidget);
        expect(find.text(strings.roundRegressed), findsOneWidget);
        expect(find.text(strings.roundRecovered), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(tester, AppKeys.roundTile(first.id));
        final reviewButton = find.byKey(AppKeys.roundReview);
        await tester.ensureVisible(reviewButton);
        await tester.pumpAndSettle();
        await harness.tapWithIo(tester, reviewButton);
        expect(find.byType(PracticeScreen), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);
        final comparison = tester.widget<AnswerComparison>(
          find.byKey(AppKeys.practiceComparison),
        );
        expect(comparison.answer.responses, ['B']);
        expect((await repo.list()).length, 2);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(tester, AppKeys.roundTile(first.id));
        final repeat = find.byKey(AppKeys.roundRepeat);
        await tester.ensureVisible(repeat);
        await tester.pumpAndSettle();
        await harness.tapWithIo(tester, repeat);
        expect(find.text('1 / 2'), findsOneWidget);
        expect(
          tester
              .widget<QuizChoiceCard>(find.byKey(AppKeys.quizChoiceCard('B')))
              .showAnswer,
          isFalse,
        );
        final next = (await repo.mostRecentActive())!;
        expect(next.parentRoundId, first.id);
        expect(next.number, 3);
        expect(next.progress.studiedCount, 0);
        expect((await repo.read(next.id)).questionIds, [1, 2]);
        expect((await repo.read(second.id)).answers[1]!.responses, ['A']);
        await harness.drain(tester);
      },
    );
  }

  testWidgets(
    'When the live set empties an active repeat paper can only continue or end',
    (tester) async {
      final first = await complete(firstCorrect: true);
      final repeat = (await repo.open(
        1,
        starred,
        fresh: true,
        parentRoundId: first.id,
        questionIds: const [1, 2],
      ))!;
      for (final id in repeat.questionIds) {
        await review.setStarred(1, id, false);
      }
      await harness.pump(tester, const BookDetailScreen(bookId: 1));
      await tap(tester, AppKeys.roundActions(repeat.round.id));
      expect(find.byKey(AppKeys.roundNew), findsNothing);
      expect(find.byKey(AppKeys.roundEnd), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.roundTile(repeat.round.id)), findsOneWidget);
      expect((await repo.mostRecentActive())!.id, repeat.round.id);
      await harness.drain(tester);
    },
  );

  testWidgets(
    'When the live set empties a live review round completes with answered work or clears when untouched',
    (tester) async {
      final untouched = (await repo.open(1, starred))!;
      for (final id in untouched.questionIds) {
        await review.setStarred(1, id, false);
      }
      await harness.pump(tester, const BookDetailScreen(bookId: 1));
      expect(find.byKey(AppKeys.roundTile(untouched.round.id)), findsNothing);
      expect(await repo.list(bookId: 1), isEmpty);

      for (final id in [1, 2]) {
        await review.setStarred(1, id, true);
      }
      final partial = (await repo.open(1, starred))!;
      await repo.submit(
        partial.round.id,
        const UserAnswer(
          bookId: 1,
          questionId: 1,
          responses: ['A'],
          isCorrect: true,
          answeredAt: 1,
        ),
      );
      for (final id in partial.questionIds) {
        await review.setStarred(1, id, false);
      }
      await harness.pump(
        tester,
        const BookDetailScreen(key: ValueKey('partial'), bookId: 1),
      );
      expect(find.byKey(AppKeys.roundTile(partial.round.id)), findsNothing);
      await tap(tester, AppKeys.bookDetailHistoryTab);
      expect(find.byKey(AppKeys.roundTile(partial.round.id)), findsOneWidget);
      final finished = await repo.read(partial.round.id);
      expect(finished.round.isCompleted, isTrue);
      expect(finished.questionIds, [1]);
      await harness.drain(tester);
    },
  );

  testWidgets('Correcting a mistake keeps the ordinary bank accuracy intact', (
    tester,
  ) async {
    final bank = (await repo.open(1, const BookScope()))!;
    const miss = UserAnswer(
      bookId: 1,
      questionId: 1,
      responses: ['B'],
      isCorrect: false,
      answeredAt: 1,
    );
    await repo.submit(bank.round.id, miss);
    final retest = (await repo.open(1, const ReviewScope(ReviewSet.mistakes)))!;
    await repo.submit(
      retest.round.id,
      miss.copyWith(isCorrect: true, responses: ['A'], answeredAt: 2),
    );
    await harness.pump(tester, const BookDetailScreen(bookId: 1));
    await tester.scrollUntilVisible(
      find.text('0%'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0%'), findsOneWidget);
    expect((await repo.read(retest.round.id)).round.progress.accuracy, 100);
    expect((await review.getCounts())[1]!.mistakes, 0);
    await harness.drain(tester);
  });

  testWidgets('A kept-alive detail page picks up work from the Test tab', (
    tester,
  ) async {
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    await harness.pump(
      tester,
      BookDetailScreen(bookId: 1, refreshSignal: refresh),
    );
    final paper = (await repo.open(
      1,
      const QuestionIdsScope([1, 2]),
      selectedOrigin: SelectedOrigin.testMistakes,
    ))!;
    expect(find.byKey(AppKeys.roundTile(paper.round.id)), findsNothing);
    refresh.value++;
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.roundTile(paper.round.id)), findsOneWidget);
    await harness.drain(tester);
  });

  testWidgets('Ending a partial round keeps the history and its stars', (
    tester,
  ) async {
    final paper = (await repo.open(1, starred))!;
    await repo.submit(
      paper.round.id,
      const UserAnswer(
        bookId: 1,
        questionId: 1,
        answeredAt: 1,
        isCorrect: false,
        responses: ['B'],
      ),
    );
    await harness.pump(tester, const BookDetailScreen(bookId: 1));
    for (final confirm in [false, true]) {
      await tap(tester, AppKeys.roundActions(paper.round.id));
      await tap(tester, AppKeys.roundEnd);
      await tap(
        tester,
        confirm ? AppKeys.dialogConfirmButton : AppKeys.dialogCancelButton,
      );
      expect((await repo.list(active: true)).length, confirm ? 0 : 1);
    }
    await tap(tester, AppKeys.bookDetailHistoryTab);
    await tap(tester, AppKeys.roundTile(paper.round.id));
    expect(find.byKey(AppKeys.roundRetry), findsOneWidget);
    expect((await repo.read(paper.round.id)).answers[1]!.responses, ['B']);
    expect(await review.getStarredIds(1), {1, 2});
    await harness.drain(tester);
  });
}
