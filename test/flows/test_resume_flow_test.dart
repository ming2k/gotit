import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/test_snapshot.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/ui/screens/test/test_attempt.dart';
import 'package:gotit/ui/screens/test/test_hub_screen.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:gotit/ui/screens/test/test_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);
  final harness = AppHarness();
  late StudySessionRepository sessions;

  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
    await harness.db.update('questions', {
      'questionType': 'fill_blank',
      'choices': '[]',
    });
    sessions = StudySessionRepository(harness.appDb);
  });
  tearDown(harness.tearDown);

  Widget hub() => TestHubScreen(
    bookRepository: BookRepository(harness.appDb),
    sessionRepository: sessions,
  );

  Finder field([int index = 0]) => find.byKey(AppKeys.clozeInputField(index));
  String text(WidgetTester tester, [int index = 0]) =>
      tester.widget<TextField>(field(index)).controller!.text;

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) =>
      harness.tapWithIo(tester, find.byKey(AppKeys.dialogConfirmButton));

  testWidgets(
    'text survives navigation, exit and resume, and last edit wins on submission',
    (tester) async {
      await harness.pump(tester, hub());
      await harness.tapWithIo(tester, find.byKey(AppKeys.testHubStartButton));
      expect(find.byKey(AppKeys.clozeSubmitButton), findsNothing);
      await tester.enterText(field(), 'B');
      await tap(tester, AppKeys.testNextButton);
      expect(text(tester), isEmpty);
      await tester.enterText(field(), 'two');
      await tap(tester, AppKeys.testQuestionMapButton);
      await tap(tester, AppKeys.testQuestionMapItem(0));
      expect(text(tester), 'B');
      await tap(tester, AppKeys.testNextButton);
      expect(text(tester), 'two');
      await tester.enterText(field(), '');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, AppKeys.dialogCancelButton);
      expect(find.byType(TestScreen), findsOneWidget);
      await tap(tester, AppKeys.testExitButton);
      await confirm(tester);
      expect(find.byType(TestScreen), findsNothing);
      final session = (await tester.runAsync(sessions.getActiveTests))!
          .single
          .session;
      final entries = TestSnapshot.decode(session.answersJson);
      expect(entries.first.responses, ['B']);
      expect(entries.last.isAnswered, isFalse);
      expect(session.currentIndex, 1);
      expect(find.byKey(AppKeys.testDraftCard(session.id)), findsOneWidget);
      expect(find.byKey(AppKeys.testHubStartButton), findsNothing);
      await harness.tapWithIo(
        tester,
        find.byKey(AppKeys.testResumeButton(session.id)),
      );
      expect(
        find.byKey(AppKeys.testQuestionBody(entries.last.questionId)),
        findsOneWidget,
      );
      expect(text(tester), isEmpty);
      await tap(tester, AppKeys.testPrevButton);
      expect(
        find.byKey(AppKeys.testQuestionBody(entries.first.questionId)),
        findsOneWidget,
      );
      expect(text(tester), 'B');
      await tester.enterText(field(), 'A');
      await tap(tester, AppKeys.testSubmitTopButton);
      await confirm(tester);
      final result = tester.widget<TestResultView>(find.byType(TestResultView));
      expect(result.answers.values.single.responses, ['A']);
      expect(result.answers.values.single.isCorrect, isTrue);
      expect(await tester.runAsync(sessions.getActiveTests), isEmpty);
      final completed = (await tester.runAsync(sessions.getAllCompletedTests))!
          .single;
      expect(completed.id, session.id);
      expect(TestSnapshot.decode(completed.answersJson).first.responses, ['A']);
    },
  );

  testWidgets(
    'background flushes typed multi-blank drafts and clearing removes an answer',
    (tester) async {
      await tester.runAsync(
        () => harness.db.update('questions', {'answer': '["A","B"]'}),
      );
      await harness.pump(tester, const TestScreen(bookId: 1, questionCount: 1));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.enterText(field(), 'a ');
      await tester.enterText(field(1), 'b');
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await Future<void>.delayed(Duration.zero);
      });
      final draft = (await tester.runAsync(sessions.getActiveTests))!
          .single
          .session;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(TestSnapshot.decode(draft.answersJson).single.responses, [
        'a ',
        'b',
      ]);
      await tester.enterText(field(1), '');
      await tester.enterText(field(), '');
      await tap(tester, AppKeys.testNextButton);
      await confirm(tester);
      expect(
        tester.widget<TestResultView>(find.byType(TestResultView)).answers,
        isEmpty,
      );
    },
  );

  testWidgets('a failed exit keeps the paper editable until saving succeeds', (
    tester,
  ) async {
    await harness.pump(tester, hub());
    await harness.tapWithIo(tester, find.byKey(AppKeys.testHubStartButton));
    await tester.runAsync(
      () => harness.db.execute('''
      CREATE TRIGGER fail_save BEFORE UPDATE OF answersJson ON study_sessions
      BEGIN
        SELECT RAISE(ABORT, 'simulated failure');
      END
    '''),
    );
    await tester.enterText(field(), 'A');
    await tap(tester, AppKeys.testExitButton);
    await confirm(tester);
    expect(find.byType(TestScreen), findsOneWidget);
    expect(text(tester), 'A');
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.runAsync(() => harness.db.execute('DROP TRIGGER fail_save'));
    await tap(tester, AppKeys.testExitButton);
    await confirm(tester);
    expect(find.byType(TestScreen), findsNothing);
    final session = (await tester.runAsync(sessions.getActiveTests))!
        .single
        .session;
    expect(TestSnapshot.decode(session.answersJson).first.responses, ['A']);
  });

  for (final locale in const [Locale('en'), Locale('zh')]) {
    testWidgets('compact text answers leave room for the keyboard ($locale)', (
      tester,
    ) async {
      await harness.pump(
        tester,
        const TestScreen(bookId: 1, questionCount: 1),
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
        locale: locale,
      );
      await tester.enterText(field(), 'A');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.ensureVisible(field());
      await tester.pumpAndSettle();
      expect(field().hitTestable(), findsOneWidget);
      expect(find.byKey(AppKeys.testNextButton).hitTestable(), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tap(tester, AppKeys.testExitButton);
      expect(find.byKey(AppKeys.dialogConfirmButton), findsOneWidget);
      await harness.drain(tester);
    });

    testWidgets('compact draft cards and protected discard ($locale)', (
      tester,
    ) async {
      final id = await tester.runAsync(() async {
        await TestAttempt.start(
          harness.appDb,
          bookId: 1,
          nodeId: 'n1',
          count: 2,
        );
        return (await sessions.getActiveTests()).single.session.id;
      });
      await harness.pump(
        tester,
        hub(),
        surface: compactPhoneSize,
        locale: locale,
        textScale: maxSupportedTextScale,
      );
      expect(find.textContaining('Atoms'), findsOneWidget);
      final discard = AppKeys.testDiscardButton(id!);
      for (final key in [AppKeys.testResumeButton(id), discard]) {
        final target = find.byKey(key);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }
      await tap(tester, discard);
      await tap(tester, AppKeys.dialogCancelButton);
      expect(find.byKey(discard), findsOneWidget);
      await tap(tester, discard);
      await confirm(tester);
      expect(find.byKey(discard), findsNothing);
      expect(await tester.runAsync(sessions.getActiveTests), isEmpty);
      expect(
        await tester.runAsync(() => sessions.getTestQuestions(id)),
        isEmpty,
      );
    });
  }
}
