import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/ui/screens/book_detail/book_detail_screen.dart';
import 'package:gotit/ui/screens/practice/components/question_stem.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useWidgetSqlite);
  final harness = AppHarness();
  setUp(() async {
    await harness.setUp(
      preferences: {SettingsRepository.keyAutoAdvance: false},
    );
    await harness.seedChemistryBook();
  });
  tearDown(harness.tearDown);

  testWidgets('finish and retry are explicit and stars preserve correctness', (
    tester,
  ) async {
    Future<void> tap(Key key) => harness.tapWithIo(tester, find.byKey(key));
    final answers = UserAnswerRepository(harness.appDb);

    await harness.pump(tester, const BookDetailScreen(bookId: 1));
    await tap(AppKeys.bookDetailPracticeButton);
    await tap(AppKeys.quizChoiceCard('B'));
    await tap(AppKeys.practiceStarButton);
    await tap(AppKeys.practiceOverviewButton);
    expect(find.byKey(AppKeys.practiceSummary), findsNothing);
    expect(find.text('Wrong (1)'), findsOneWidget);
    expect(find.text('Starred (1)'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Question 1 of 2, Wrong, Starred'),
      findsOneWidget,
    );
    await tap(AppKeys.overviewCloseButton);

    await tester.tap(find.byKey(AppKeys.practiceNextButton));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    await tap(AppKeys.quizChoiceCard('A'));
    expect(find.byKey(AppKeys.practiceSummary), findsNothing);
    expect(find.text('Summary'), findsOneWidget);
    await tap(AppKeys.practiceNextButton);
    expect(find.byKey(AppKeys.practiceSummary), findsOneWidget);
    expect(find.textContaining('1/2 correct (50%)'), findsOneWidget);
    await tap(AppKeys.practiceRetryMistakes);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.byKey(AppKeys.practiceChaptersButton), findsNothing);
    expect(
      tester
          .widget<QuizChoiceCard>(find.byKey(AppKeys.quizChoiceCard('B')))
          .showAnswer,
      isFalse,
    );
    expect(
      (await tester.runAsync(() => answers.getUserAnswer(1)))!.isCorrect,
      isFalse,
    );

    await tap(AppKeys.quizChoiceCard('A'));
    await tap(AppKeys.practiceNextButton);
    expect(find.textContaining('1/1 correct (100%)'), findsOneWidget);
    expect(find.byKey(AppKeys.practiceRetryMistakes), findsNothing);
    await tap(AppKeys.practiceFinish);
    expect(find.byType(PracticeScreen), findsNothing);
    expect(find.byType(BookDetailScreen), findsOneWidget);
    expect(
      (await tester.runAsync(() => answers.getUserAnswer(1)))!.isCorrect,
      isFalse,
    );
    final latest = await tester.runAsync(() => answers.getLatestAnswers(1));
    expect(latest![1]!.isCorrect, isTrue);
    await harness.drain(tester);
  });

  testWidgets(
    'retrying two mistakes from the last page shows and grades the first',
    (tester) async {
      Future<void> tap(Key key) => harness.tapWithIo(tester, find.byKey(key));
      final answers = UserAnswerRepository(harness.appDb);
      int visibleId() =>
          tester.widget<QuestionStem>(find.byType(QuestionStem)).question.id;

      await harness.pump(tester, const PracticeScreen(bookId: 1));
      await tap(AppKeys.quizChoiceCard('B'));
      await tester.tap(find.byKey(AppKeys.practiceNextButton));
      await tester.pumpAndSettle();
      await tap(AppKeys.quizChoiceCard('B'));
      expect(visibleId(), 2);
      await tap(AppKeys.practiceNextButton);
      await tap(AppKeys.practiceRetryMistakes);

      // The paper keeps its length, so a stale viewport would still show Q2.
      expect(find.text('1 / 2'), findsOneWidget);
      expect(visibleId(), 1);
      await tap(AppKeys.quizChoiceCard('A'));
      final saved = await tester.runAsync(() => answers.getLatestAnswers(1));
      expect(saved![1]!.isCorrect, isTrue);
      expect(saved[2]!.isCorrect, isFalse);
      await tester.tap(find.byKey(AppKeys.practiceNextButton));
      await tester.pumpAndSettle();
      expect(visibleId(), 2);
      expect(find.text('2 / 2'), findsOneWidget);
      await harness.drain(tester);
    },
  );

  testWidgets(
    'fill and cloze drafts survive navigation and reset independently',
    (tester) async {
      await tester.runAsync(() async {
        await harness.db.update('questions', {
          'questionType': 'fill_blank',
          'choices': '[]',
          'answer': '["one"]',
        }, where: 'id = 1');
        await harness.db.update('questions', {
          'questionType': 'cloze',
          'content': '{{two}} and {{three}}',
          'choices': '[]',
          'answer': '["two", "three"]',
        }, where: 'id = 2');
      });
      await harness.pump(tester, const PracticeScreen(bookId: 1));
      final first = find.byKey(AppKeys.clozeInputField(0));
      final second = find.byKey(AppKeys.clozeInputField(1));
      String draft(Finder field) =>
          tester.widget<TextField>(field).controller!.text;
      Future<void> tap(Key key) async {
        await tester.tap(find.byKey(key));
        await tester.pumpAndSettle();
      }

      await tester.enterText(first, '  ungraded  ');
      await tap(AppKeys.practiceNextButton);
      expect(draft(first), isEmpty);
      await tester.enterText(second, 'three');
      await tap(AppKeys.practicePrevButton);
      expect(draft(first), '  ungraded  ');
      await tap(AppKeys.practiceMoreMenu);
      await tap(AppKeys.practiceResetButton);
      expect(draft(first), isEmpty);
      await tap(AppKeys.practiceNextButton);
      expect(draft(first), isEmpty);
      expect(draft(second), 'three');
      await tap(AppKeys.practiceOverviewButton);
      expect(find.text('Pending (2)'), findsOneWidget);
      expect(find.byKey(AppKeys.practiceSummary), findsNothing);
      await tap(AppKeys.overviewCloseButton);
      await tap(AppKeys.practicePrevButton);
      expect(draft(first), isEmpty);
      final answers = UserAnswerRepository(harness.appDb);
      final review = ReviewRepository(harness.appDb);
      expect(await tester.runAsync(() => answers.getUserAnswers(1)), isEmpty);
      final counts = await tester.runAsync(() => review.getCounts());
      expect(counts![1]!.mistakes, 0);
      await harness.drain(tester);
    },
  );

  testWidgets('detail separates viewed cards from graded answers', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final answers = UserAnswerRepository(harness.appDb);
      await harness.db.update('questions', {
        'questionType': 'flashcard',
        'choices': '[]',
      }, where: 'id = 2');
      await answers.saveUserAnswer(
        1,
        1,
        const UserAnswer(responses: ['A'], isCorrect: true, answeredAt: 0),
      );
      await answers.saveUserAnswer(1, 2, const UserAnswer(answeredAt: 0));
    });
    await harness.pump(tester, const BookDetailScreen(bookId: 1));
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Cards viewed'), findsOneWidget);
  });
}
