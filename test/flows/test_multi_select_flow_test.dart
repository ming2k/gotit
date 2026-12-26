import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:gotit/ui/screens/test/test_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);
  final harness = AppHarness();

  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
    // The paper is shuffled. Both questions have the same correct keys.
    await harness.db.update('questions', {'answer': '["A","B"]'});
  });
  tearDown(harness.tearDown);

  Finder choice(String key) => find.byKey(AppKeys.quizChoiceCard(key));

  Future<List<TestSnapshotEntry>> draft(WidgetTester tester) async {
    final session = await tester.runAsync(
      () =>
          StudySessionRepository(harness.appDb)
              .findActive(1, StudySessionRepository.modeTest),
    );
    return TestSnapshot.decode(session!.answersJson);
  }

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testWidgets('Multi-select stays tappable on a compact phone ($locale)', (
      tester,
    ) async {
      await harness.pump(
        tester,
        const TestScreen(bookId: 1, questionCount: 2),
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
        locale: locale,
      );
      await tester.ensureVisible(choice('B'));
      await tester.pumpAndSettle();
      expect(tester.getSize(choice('B')).height, greaterThanOrEqualTo(48));
      await harness.tapWithIo(tester, choice('B').hitTestable());
      expect(tester.widget<QuizChoiceCard>(choice('B')).isSelected, isTrue);
      expect(find.byKey(AppKeys.testNextButton).hitTestable(), findsOneWidget);
      await harness.drain(tester);
    });
  }

  testWidgets(
    'Exam toggles survive navigation and clearing restores unanswered',
    (tester) async {
      await harness.pump(tester, const TestScreen(bookId: 1, questionCount: 2));
      expect(find.byKey(AppKeys.choiceSubmitButton), findsNothing);
      await harness.tapWithIo(tester, choice('B'));
      expect((await draft(tester)).first.responses, ['B']);
      expect(tester.widget<QuizChoiceCard>(choice('B')).showAnswer, isFalse);

      await tester.tap(find.byKey(AppKeys.testNextButton));
      await tester.pumpAndSettle();
      expect(tester.widget<QuizChoiceCard>(choice('B')).isSelected, isFalse);
      await tester.tap(find.byKey(AppKeys.testPrevButton));
      await tester.pumpAndSettle();
      expect(tester.widget<QuizChoiceCard>(choice('B')).isSelected, isTrue);
      expect(tester.widget<QuizChoiceCard>(choice('A')).isSelected, isFalse);

      await harness.tapWithIo(tester, choice('B'));
      final cleared = (await draft(tester)).first;
      expect(cleared.isAnswered, isFalse);
      expect(cleared.responses, isEmpty);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0,
      );
      await harness.drain(tester);
    },
  );

  testWidgets('Rapid edits are submitted in choice order without checking', (
    tester,
  ) async {
    await harness.pump(tester, const TestScreen(bookId: 1, questionCount: 2));
    await tester.runAsync(() async {
      for (final key in ['A', 'B', 'A', 'A']) {
        await tester.tap(choice(key));
      }
      await tester.tap(find.byKey(AppKeys.testSubmitTopButton));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.confirmationDialog), findsOneWidget);
    await harness.tapWithIo(tester, find.byKey(AppKeys.dialogConfirmButton));

    final result = tester.widget<TestResultView>(find.byType(TestResultView));
    expect(result.answers.values.single.responses, ['A', 'B']);
    expect(result.answers.values.single.isCorrect, isTrue);
    final history = await tester.runAsync(
      StudySessionRepository(harness.appDb).getAllCompletedTests,
    );
    final snapshot = TestSnapshot.decode(history!.single.answersJson);
    expect(snapshot.first.responses, ['A', 'B']);
    expect(snapshot.first.isCorrect, isTrue);
    expect(snapshot.last.isAnswered, isFalse);
    expect(
      await tester.runAsync(() => harness.db.query('user_answers')),
      isEmpty,
    );
  });

  testWidgets('A failed draft does not block the next toggle or submission', (
    tester,
  ) async {
    await harness.pump(tester, const TestScreen(bookId: 1, questionCount: 1));
    await tester.runAsync(
      () => harness.db.execute('''
      CREATE TRIGGER fail_draft BEFORE UPDATE OF answersJson ON study_sessions
      BEGIN
        SELECT RAISE(ABORT, 'simulated draft write failure');
      END
    '''),
    );
    await harness.tapWithIo(tester, choice('B'));
    expect(find.byType(SnackBar), findsOneWidget);
    expect((await draft(tester)).single.isAnswered, isFalse);
    await tester.runAsync(() => harness.db.execute('DROP TRIGGER fail_draft'));
    await harness.tapWithIo(tester, choice('A'));
    expect((await draft(tester)).single.responses, ['A', 'B']);
    expect(find.byType(SnackBar), findsNothing);
    await harness.tapWithIo(tester, find.byKey(AppKeys.testNextButton));
    await harness.tapWithIo(tester, find.byKey(AppKeys.dialogConfirmButton));
    expect(find.byType(TestResultView), findsOneWidget);
  });

  testWidgets('a missed choice is identified only in the submitted review', (
    tester,
  ) async {
    await harness.pump(tester, const TestScreen(bookId: 1, questionCount: 1));
    await harness.tapWithIo(tester, choice('A'));
    expect(find.text('Missed'), findsNothing);
    await harness.tapWithIo(tester, find.byKey(AppKeys.testNextButton));
    await harness.tapWithIo(tester, find.byKey(AppKeys.dialogConfirmButton));
    final result = tester.widget<TestResultView>(find.byType(TestResultView));
    final tile = find.byKey(AppKeys.testReviewItem(result.questions.single.id));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Missed B'), findsOneWidget);
    expect(find.text('Missed'), findsOneWidget);
    expect(tester.widget<QuizChoiceCard>(choice('B')).onTap, isNull);
    await harness.drain(tester);
  });
}
