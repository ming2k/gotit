import 'package:ezp/ezp.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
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
    await harness.db.insert('nodes', {
      'id': 'n2',
      'bookId': 1,
      'parentId': null,
      'title': 'Organic Reactions',
      'questionCount': 2,
      'sortOrder': 1,
      'depth': 0,
    });
    await harness.db.insert(
      'questions',
      const Question(
        id: 3,
        bookId: 1,
        nodeId: 'n1',
        sortOrder: 3,
        content: 'Which are noble gases?',
        choices: [
          QuestionChoice(key: 'A', content: 'Helium'),
          QuestionChoice(key: 'B', content: 'Neon'),
          QuestionChoice(key: 'C', content: 'Oxygen'),
        ],
        answer: ['A', 'B'],
        explanation: 'Helium and Neon have full outer electron shells.',
      ).toMap(),
    );
    await harness.db.insert(
      'questions',
      const Question(
        id: 4,
        bookId: 1,
        nodeId: 'n2',
        sortOrder: 4,
        content: 'Which alkane has formula CH4?',
        choices: [
          QuestionChoice(key: 'A', content: 'Methane'),
          QuestionChoice(key: 'B', content: 'Ethane'),
        ],
        answer: ['A'],
        explanation: 'Methane is the simplest saturated hydrocarbon (100% single bonds).',
      ).toMap(),
    );
    await harness.db.insert(
      'questions',
      const Question(
        id: 5,
        bookId: 1,
        nodeId: 'n2',
        sortOrder: 5,
        questionType: QuestionType.fillBlank,
        content: 'State the chemical symbol for gold.',
        answer: ['Au'],
        explanation: 'Derived from Latin aurum.',
      ).toMap(),
    );
    await harness.db.update('books', {
      'totalQuestions': 5,
      'totalNodes': 2,
    }, where: 'id = 1');
  });

  tearDown(harness.tearDown);

  testWidgets('search fits content above the keyboard and shrinks on clear', (
    tester,
  ) async {
    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1),
      surface: const Size(400, 800),
    );
    await tester.tap(find.byKey(AppKeys.practiceSearchButton));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final sheet = find.byKey(AppKeys.practiceSearchSheet);
    final field = find.byKey(AppKeys.practiceSearchField);
    double visibleHeight() => 500 - tester.getTopLeft(sheet).dy;
    final initial = visibleHeight();
    expect(initial, lessThan(250));
    expect(find.text('Search or jump to #'), findsOneWidget);
    expect(
      find.text('Enter a number from 1 to 5').hitTestable(),
      findsOneWidget,
    );

    await tester.enterText(field, 'Which');
    await tester.pumpAndSettle();
    final expanded = visibleHeight();
    expect(expanded, greaterThan(initial));
    expect(expanded, lessThanOrEqualTo(350));
    expect(find.byKey(AppKeys.practiceSearchResult(3)), findsOneWidget);

    await tester.enterText(field, 'xyzzy');
    await tester.pumpAndSettle();
    expect(visibleHeight(), lessThan(expanded));
    expect(
      find.byKey(AppKeys.questionSearchIncludeExplanation).hitTestable(),
      findsOneWidget,
    );

    await tester.tap(find.byKey(AppKeys.practiceClearSearchButton));
    await tester.pumpAndSettle();
    expect(visibleHeight(), closeTo(initial, 1));
    await harness.drain(tester);
  });

  testWidgets(
    'search respects the status bar and jumps within the active queue',
    (tester) async {
      await harness.pump(
        tester,
        const PracticeScreen(bookId: 1, scope: ChapterScope('n1')),
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
      );
      expect(find.textContaining('Round 1'), findsNothing);
      final field = find.byKey(AppKeys.practiceSearchField);
      final jump = find.byKey(AppKeys.practiceSearchJumpButton);
      for (final submit in [false, true]) {
        await tester.tap(find.byKey(AppKeys.practiceSearchButton));
        await tester.pumpAndSettle();
        tester.view
          ..viewPadding = const FakeViewPadding(top: 44)
          ..padding = const FakeViewPadding(top: 44)
          ..viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(AppKeys.practiceSearchSheet)).dy,
          greaterThanOrEqualTo(44),
        );
        await tester.enterText(field, '4');
        await tester.pumpAndSettle();
        expect(jump, findsNothing);
        expect(find.text('Enter a number from 1 to 3'), findsOneWidget);
        await tester.enterText(field, submit ? '#1' : '3');
        await tester.pumpAndSettle();
        expect(jump.hitTestable(), findsOneWidget);
        if (submit) {
          await tester.testTextInput.receiveAction(TextInputAction.go);
        } else {
          await tester.tap(jump);
        }
        tester.view.viewInsets = const FakeViewPadding();
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        expect(find.text(submit ? '1 / 3' : '3 / 3'), findsOneWidget);
      }
      await harness.drain(tester);
    },
  );

  testWidgets(
    'in-practice search scopes default off explanations, quick-peeks across chapters without losing draft, and jumps inside queue',
    (tester) async {
      // A grade from an older round must not reveal Q1 in this paper.
      await UserAnswerRepository(harness.appDb).saveUserAnswer(
        1,
        1,
        const UserAnswer(
          questionId: 1,
          bookId: 1,
          responses: ['A'],
          isCorrect: true,
          answeredAt: 100,
        ),
      );

      // Start practicing Chapter n1 only (Q1, Q2, Q3). Jump to Q3 and stage a draft.
      await harness.pump(
        tester,
        const PracticeScreen(bookId: 1, scope: ChapterScope('n1')),
      );
      await tester.tap(find.byKey(AppKeys.practiceNextButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.practiceNextButton));
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);

      // Select one multi-select choice as an unsaved draft on Q3.
      await tester.tap(find.byKey(AppKeys.quizChoiceCard('A')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceQuestionView>(find.byType(ChoiceQuestionView))
            .responses,
        ['A'],
      );

      // Open search sheet from Practice AppBar.
      await tester.tap(find.byKey(AppKeys.practiceSearchButton));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchSheet), findsOneWidget);

      // Verify default scope: stem + choices on, explanation off.
      expect(
        tester
            .widget<FilterChip>(find.byKey(AppKeys.questionSearchScope('stem')))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(AppKeys.questionSearchScope('choices')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(AppKeys.questionSearchScope('explanation')),
            )
            .selected,
        isFalse,
      );

      // Searching explanation-only keyword returns empty + CTA to include explanations.
      await tester.enterText(find.byKey(AppKeys.practiceSearchField), 'aurum');
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchResult(5)), findsNothing);
      await tester.tap(find.byKey(AppKeys.questionSearchIncludeExplanation));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchResult(5)), findsOneWidget);

      // Search out-of-chapter Q4 by choice text "Ethane".
      await tester.enterText(find.byKey(AppKeys.practiceSearchField), 'Ethane');
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchResult(4)), findsOneWidget);

      // Tap Q4 -> Quick Peek opens with answer hidden (unanswered) and no jump button.
      await tester.tap(find.byKey(AppKeys.practiceSearchResult(4)));
      await tester.pumpAndSettle();
      expect(find.text('Outside current practice set'), findsOneWidget);
      expect(find.byKey(AppKeys.practiceSearchPeekJumpButton), findsNothing);
      expect(
        find.byKey(AppKeys.practiceSearchPeekRevealButton),
        findsOneWidget,
      );
      expect(find.textContaining('simplest saturated'), findsNothing);

      // Toggle "Show answer" -> reveals explanation, then "Hide answer" hides it again.
      await tester.tap(find.byKey(AppKeys.practiceSearchPeekRevealButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('simplest saturated'), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.practiceSearchPeekRevealButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('simplest saturated'), findsNothing);

      // Back to results preserves query & results.
      await tester.tap(find.byKey(AppKeys.practiceSearchPeekBackButton));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchResult(4)), findsOneWidget);

      // Close sheet -> still on Q3 with draft ['A'] completely intact!
      await tester.tap(find.byKey(AppKeys.practiceSearchCloseButton));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchSheet), findsNothing);
      expect(find.text('3 / 3'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceQuestionView>(find.byType(ChoiceQuestionView))
            .responses,
        ['A'],
      );

      // Re-open via Ctrl+F shortcut and peek at previously answered Q1 (#1 in queue).
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchSheet), findsOneWidget);

      await tester.enterText(
        find.byKey(AppKeys.practiceSearchField),
        'Chem Q1',
      );
      await tester.pumpAndSettle();
      expect(find.text('#1'), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.practiceSearchResult(1)));
      await tester.pumpAndSettle();

      // The prior grade stays hidden until the learner requests a preview.
      expect(
        find.byKey(AppKeys.practiceSearchPeekRevealButton),
        findsOneWidget,
      );
      expect(find.byKey(AppKeys.practiceSearchPeekJumpButton), findsOneWidget);
      expect(find.text('Jump to #1'), findsOneWidget);

      // Pressing Escape in Quick Peek returns to results instead of closing sheet.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchResult(1)), findsOneWidget);

      // Re-enter Q1 preview and tap Jump to #1 -> closes sheet and jumps PracticeScreen.
      await tester.tap(find.byKey(AppKeys.practiceSearchResult(1)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.practiceSearchPeekJumpButton));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceSearchSheet), findsNothing);
      expect(find.text('1 / 3'), findsOneWidget);

      // Re-open via `/` shortcut and peek at the current question (#1):
      // shows "Current question" subtitle and omits redundant Jump button.
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(AppKeys.practiceSearchField),
        'Chem Q1',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.practiceSearchResult(1)));
      await tester.pumpAndSettle();
      expect(find.text('Current question'), findsOneWidget);
      expect(find.byKey(AppKeys.practiceSearchPeekJumpButton), findsNothing);
      await tester.tap(find.byKey(AppKeys.practiceSearchCloseButton));
      await tester.pumpAndSettle();

      await harness.drain(tester);
    },
  );

  testWidgets(
    'PracticeSearchSheet keeps last scope active and lays out at 2.0x text on compact phone',
    (tester) async {
      for (final locale in const [Locale('en'), Locale('zh')]) {
        await harness.pump(
          tester,
          const PracticeScreen(bookId: 1),
          surface: compactPhoneSize,
          locale: locale,
          textScale: maxSupportedTextScale,
        );

        await tester.tap(find.byKey(AppKeys.practiceSearchButton));
        await tester.pumpAndSettle();

        // Scope chips maintain >= 48dp touch target height and prevent empty scope.
        final stemFinder = find.byKey(AppKeys.questionSearchScope('stem'));
        final choicesFinder = find.byKey(
          AppKeys.questionSearchScope('choices'),
        );
        expect(tester.getSize(stemFinder).height, greaterThanOrEqualTo(48));
        await tester.tap(choicesFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(choicesFinder).selected, isFalse);

        // Tapping the only remaining chip (stem) keeps it active.
        await tester.tap(stemFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<FilterChip>(stemFinder).selected, isTrue);

        // Search and open Quick Peek at 2.0x scale with zero overflow.
        await tester.enterText(find.byKey(AppKeys.practiceSearchField), 'CH4');
        await tester.pumpAndSettle();
        final result = find.byKey(AppKeys.practiceSearchResult(4));
        await tester.ensureVisible(result);
        await tester.pumpAndSettle();
        await tester.tap(result);
        await tester.pumpAndSettle();

        for (final key in [
          AppKeys.practiceSearchPeekRevealButton,
          AppKeys.practiceSearchPeekJumpButton,
        ]) {
          final button = find.byKey(key);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        }

        await tester.tap(find.byKey(AppKeys.practiceSearchCloseButton));
        await tester.pumpAndSettle();
        await harness.drain(tester);
      }
    },
  );
}
