import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  final harness = AppHarness();
  setUpAll(useFfiSqlite);
  tearDown(harness.tearDown);

  Future<void> start(
    WidgetTester tester, {
    bool multi = false,
    bool autoAdvance = true,
    bool showAnalysis = true,
    String explanation = '',
  }) async {
    await tester.runAsync(() async {
      await harness.setUp(
        preferences: {
          SettingsRepository.keyShowAnalysis: showAnalysis,
          SettingsRepository.keyAutoAdvance: autoAdvance,
        },
      );
      await harness.seedChemistryBook();
      await harness.db.update('questions', {
        if (multi) 'answer': '["A","B"]',
        'explanation': explanation,
      });
    });
    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1, scope: QuestionIdsScope([1, 2])),
      surface: const Size(390, 844),
    );
  }

  final first = find.byKey(AppKeys.quizChoiceCard('A'));
  final check = find.byKey(AppKeys.choiceSubmitButton);

  // Start the tap in the binding's fake clock so advancing it controls the
  // navigation timer. Let SQLite finish on the real clock between frames.
  Future<void> grade(WidgetTester tester, Finder action) async {
    await tester.tap(action.hitTestable());
    final watch = Stopwatch()..start();
    do {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (tester.widget<QuizChoiceCard>(first).showAnswer) return;
    } while (watch.elapsed < const Duration(seconds: 5));
    fail('Answer was not revealed');
  }

  Future<void> waitForAdvance(WidgetTester tester, int page) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('$page / 2'), findsOneWidget);
    await harness.drain(tester);
  }

  testWidgets('uninterrupted quick practice advances exactly once', (
    tester,
  ) async {
    await start(tester);
    await grade(tester, first);
    await waitForAdvance(tester, 2);
  });

  testWidgets('touching the page during feedback keeps the current question', (
    tester,
  ) async {
    await start(tester);
    await grade(tester, first);
    await tester.tap(first);
    await waitForAdvance(tester, 1);
  });

  testWidgets('a visible explanation keeps the current question', (
    tester,
  ) async {
    await start(tester, explanation: 'Read me.');
    await grade(tester, first);
    expect(find.text('Explanation'), findsOneWidget);
    await waitForAdvance(tester, 1);
  });

  testWidgets('opening a hidden explanation cancels automatic navigation', (
    tester,
  ) async {
    await start(tester, showAnalysis: false, explanation: 'Read me.');
    await grade(tester, first);
    await tester.tap(find.byKey(AppKeys.practiceShowExplanationButton));
    await tester.pump();
    expect(find.text('Explanation'), findsOneWidget);
    await waitForAdvance(tester, 1);
  });

  testWidgets('manual mode keeps single answers on screen', (tester) async {
    await start(tester, autoAdvance: false);
    await grade(tester, first);
    await waitForAdvance(tester, 1);
  });

  testWidgets(
    'the lightbulb reveals long explanations without changing pages',
    (tester) async {
      await start(tester, explanation: 'Explanation text. ' * 100);
      await grade(tester, first);
      final title = find.text('Explanation');
      final before = tester.getTopLeft(title).dy;
      await tester.tap(find.byKey(AppKeys.practiceShowExplanationButton));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, lessThan(before));
      expect(title.hitTestable(), findsOneWidget);
      await waitForAdvance(tester, 1);
    },
  );

  testWidgets('practice restores drafts and waits after correct multi-select', (
    tester,
  ) async {
    await start(tester, multi: true);
    await tester.tap(first);
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.practiceNextButton));
    await tester.pumpAndSettle();
    expect(tester.widget<QuizChoiceCard>(first).isSelected, isFalse);
    expect(tester.widget<FilledButton>(check).onPressed, isNull);
    await tester.tap(find.byKey(AppKeys.practicePrevButton));
    await tester.pumpAndSettle();
    expect(tester.widget<QuizChoiceCard>(first).isSelected, isTrue);
    expect(tester.widget<FilledButton>(check).onPressed, isNotNull);
    expect(
      await tester.runAsync(() => harness.db.query('user_answers')),
      isEmpty,
    );
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('B')));
    await tester.pump();
    await grade(tester, check);
    expect(
      find.descendant(
        of: find.byType(QuizChoiceCard),
        matching: find.text('Correct'),
      ),
      findsNWidgets(2),
    );
    await waitForAdvance(tester, 1);
  });
}
