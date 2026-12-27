import 'package:ezp/ezp.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/common/dopamine_progress_bar.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/components/flashcard_view.dart';
import 'package:gotit/ui/screens/practice/components/question_stem.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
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
    const question = Question(
      id: 1,
      bookId: 1,
      nodeId: 'n1',
      sortOrder: 1,
      content: 'Which are prime?',
      choices: [
        QuestionChoice(key: 'A', content: '2'),
        QuestionChoice(key: 'B', content: '9'),
        QuestionChoice(key: 'C', content: '11'),
        QuestionChoice(key: 'D', content: '15'),
      ],
      answer: ['A', 'C'],
      explanation: 'Only 2 and 11 have exactly two positive divisors.',
    );
    await harness.db.update('questions', question.toMap(), where: 'id = 1');
  });
  tearDown(harness.tearDown);

  Finder choice(String key) => find.byKey(AppKeys.quizChoiceCard(key));
  final check = find.byKey(AppKeys.choiceSubmitButton);
  final next = find.byKey(AppKeys.practiceNextButton);

  Future<void> startKeyboardPractice(WidgetTester tester) async {
    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1, scope: QuestionIdsScope([1, 2])),
    );
  }

  ChoiceQuestionView currentView(WidgetTester tester) =>
      tester.widget<ChoiceQuestionView>(find.byType(ChoiceQuestionView));

  testWidgets('mobile keyboard selects by position and waits after mistakes', (
    tester,
  ) async {
    await harness.db.update('questions', {'answer': '["A"]'}, where: 'id = 1');
    await startKeyboardPractice(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(currentView(tester).responses, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(currentView(tester).responses, ['D']);
    expect(currentView(tester).showAnswer, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(currentView(tester).question.id, 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    expect(currentView(tester).responses, ['B']);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.overviewCloseButton), findsOneWidget);
    await harness.drain(tester);
  });

  testWidgets('multi-select combines taps and shortcuts in choice order', (
    tester,
  ) async {
    await startKeyboardPractice(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.tap(choice('B'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(currentView(tester).responses, ['A', 'C']);
    expect(currentView(tester).showAnswer, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(currentView(tester).showAnswer, isTrue);
    expect(currentView(tester).responses, ['A', 'C']);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(currentView(tester).question.id, 2);
    await harness.drain(tester);
  });

  testWidgets('overview blocks keys and a correct H advances once', (
    tester,
  ) async {
    await harness.db.update('questions', {
      'answer': '["A"]',
      'explanation': '',
    }, where: 'id = 1');
    await startKeyboardPractice(tester);
    await tester.tap(find.byKey(AppKeys.practiceOverviewButton));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.tap(find.byKey(AppKeys.overviewCloseButton));
    await tester.pumpAndSettle();
    expect(currentView(tester).responses, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(currentView(tester).question.id, 2);
    expect(currentView(tester).responses, isEmpty);
    await harness.drain(tester);
  });

  testWidgets(
    'space reveals a flashcard then advances and leaves typing alone',
    (tester) async {
      await harness.db.update('questions', {
        'questionType': 'flashcard',
        'choices': '[]',
      }, where: 'id = 1');
      await harness.db.update('questions', {
        'questionType': 'fill_blank',
        'choices': '[]',
      }, where: 'id = 2');
      await startKeyboardPractice(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        tester.widget<FlashcardView>(find.byType(FlashcardView)).revealed,
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      final field = find.byKey(AppKeys.clozeInputField(0));
      await tester.enterText(field, 'hjkl');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).enabled, isNot(false));
      expect(await harness.db.query('user_answers'), hasLength(1));
      await harness.drain(tester);
    },
  );

  testWidgets('left hand keys select, reset, star, navigate and reveal', (
    tester,
  ) async {
    await harness.settings.setShowAnalysis(false);
    await startKeyboardPractice(tester);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.keyA);
    await press(LogicalKeyboardKey.keyS);
    await press(LogicalKeyboardKey.keyD);
    await press(LogicalKeyboardKey.keyF);
    expect(currentView(tester).responses, ['A', 'B', 'C', 'D']);
    await press(LogicalKeyboardKey.space);
    expect(find.text('Explanation'), findsNothing);
    await press(LogicalKeyboardKey.keyZ);
    expect(find.text('Explanation'), findsOneWidget);
    await press(LogicalKeyboardKey.keyR);
    expect(currentView(tester).responses, isEmpty);
    expect(currentView(tester).showAnswer, isFalse);
    await press(LogicalKeyboardKey.keyW);
    expect(find.byTooltip('Remove star'), findsOneWidget);
    await press(LogicalKeyboardKey.keyE);
    expect(currentView(tester).question.id, 2);
    await press(LogicalKeyboardKey.keyQ);
    expect(currentView(tester).question.id, 1);
    await harness.drain(tester);
  });

  void expectTouchTarget(WidgetTester tester, Finder target) {
    final size = tester.getSize(target);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  }

  void expectReadingFlow(WidgetTester tester, double top) {
    final stem = tester.getRect(find.byType(QuestionStem));
    final body = tester.getRect(find.byType(ChoiceQuestionView));
    expect(stem.top, top);
    expect(body.top - stem.bottom, inInclusiveRange(24, 72));
  }

  const fiveChoices = Question(
    id: 3,
    bookId: 1,
    nodeId: 'n1',
    sortOrder: 3,
    content: 'Choose one.',
    choices: [
      QuestionChoice(key: 'A', content: '2'),
      QuestionChoice(key: 'B', content: '9'),
      QuestionChoice(key: 'C', content: '11'),
      QuestionChoice(key: 'D', content: '15'),
      QuestionChoice(key: 'E', content: '21'),
    ],
    answer: ['A'],
  );

  for (final (surface, locale) in const [
    (Size(390, 844), Locale('en')),
    (Size(430, 932), Locale('zh')),
  ]) {
    testWidgets(
      'practice groups prompts and choices above fixed actions ($surface, $locale)',
      (tester) async {
        await tester.runAsync(
          () => harness.db.insert('questions', fiveChoices.toMap()),
        );
        await harness.pump(
          tester,
          const PracticeScreen(bookId: 1),
          surface: surface,
          locale: locale,
        );
        final stem = find.byType(QuestionStem);
        final stemTop = tester.getTopLeft(stem).dy;
        final action = tester.getRect(check);
        final progress = find.byType(DopamineProgressBar);
        expect(stemTop - tester.getBottomLeft(progress).dy, 20);
        expect(action.center.dy, greaterThan(surface.height * .85));

        void expectAnchors(int questionId, String lastKey, Finder button) {
          final view = tester.widget<ChoiceQuestionView>(
            find.byType(ChoiceQuestionView),
          );
          expect(view.question.id, questionId);
          expectReadingFlow(tester, stemTop);
          expect(tester.getRect(button.hitTestable()), action);
          final bottom = tester.getBottomLeft(choice(lastKey).hitTestable()).dy;
          expect(bottom, lessThan(action.top));
          expectTouchTarget(tester, choice(lastKey));
        }

        expectAnchors(1, 'D', check);
        final rows = <String, Rect>{};
        for (final key in ['A', 'B', 'C', 'D']) {
          expectTouchTarget(tester, choice(key).hitTestable());
          rows[key] = tester.getRect(choice(key));
          expect(tester.getSize(choice(key)).height, 56);
        }
        for (final key in ['A', 'C']) {
          await tester.tap(choice(key).hitTestable());
          await tester.pumpAndSettle();
          expect(tester.getRect(choice('A')), rows['A']);
        }
        expect(tester.getRect(check), action);
        await harness.tapWithIo(tester, check.hitTestable());
        expect(check, findsNothing);
        expectAnchors(1, 'D', next);
        for (final row in rows.entries) {
          expect(tester.getRect(choice(row.key)), row.value);
        }

        Future<void> page(Finder button) async {
          await tester.tap(button.hitTestable());
          await tester.pumpAndSettle();
        }

        await page(next);
        expectAnchors(2, 'B', next);
        await page(next);
        expectAnchors(3, 'E', next);
        final previous = find.byKey(AppKeys.practicePrevButton);
        await page(previous);
        expectAnchors(2, 'B', next);
        await page(previous);
        expectAnchors(1, 'D', next);
        await harness.drain(tester);
      },
    );

    testWidgets(
      'test groups prompts and choices above fixed navigation ($surface, $locale)',
      (tester) async {
        await tester.runAsync(
          () => harness.db.insert('questions', fiveChoices.toMap()),
        );
        await harness.pump(
          tester,
          const TestScreen(bookId: 1, questionCount: 3),
          surface: surface,
          locale: locale,
        );
        final next = find.byKey(AppKeys.testNextButton);
        final action = tester.getRect(next);
        final stem = find.byType(QuestionStem);
        final stemTop = tester.getTopLeft(stem).dy;
        final counts = <int>{};
        for (var i = 0; i < 3; i++) {
          if (i > 0) await harness.tapWithIo(tester, next.hitTestable());
          final view = tester.widget<ChoiceQuestionView>(
            find.byType(ChoiceQuestionView),
          );
          counts.add(view.question.choices.length);
          final last = choice(view.question.choices.last.key).hitTestable();
          expect(tester.getRect(next), action);
          expectReadingFlow(tester, stemTop);
          expect(tester.getBottomLeft(last).dy, lessThan(action.top));
          expectTouchTarget(tester, last);
        }
        expect(counts, {2, 4, 5});
        await harness.drain(tester);
      },
    );
  }

  group('large text on a compact phone', () {
    for (final locale in [const Locale('en'), const Locale('zh')]) {
      for (final type in [QuestionType.fillBlank, QuestionType.cloze]) {
        testWidgets('editing $type above the keyboard ($locale)', (
          tester,
        ) async {
          final cloze = type == QuestionType.cloze;
          await tester.runAsync(
            () => harness.db.update('questions', {
              'questionType': type.protocolValue,
              'content': cloze ? '{{two}} and {{three}}' : 'One',
              'answer': cloze ? '["two", "three"]' : '["one"]',
              'choices': '[]',
            }, where: 'id = 2'),
          );
          await harness.pump(
            tester,
            const PracticeScreen(bookId: 1, scope: QuestionIdsScope([2])),
            surface: compactPhoneSize,
            locale: locale,
            textScale: maxSupportedTextScale,
          );
          final field = find.byKey(AppKeys.clozeInputField(cloze ? 1 : 0));
          await tester.ensureVisible(field);
          await tester.enterText(field, 'draft');
          const keyboard = 260.0;
          tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
          await tester.pumpAndSettle();
          await tester.ensureVisible(field);
          await tester.pumpAndSettle();
          expectTouchTarget(tester, field.hitTestable());
          expectTouchTarget(tester, next.hitTestable());
          expect(
            tester.getBottomRight(next).dy,
            lessThanOrEqualTo(compactPhoneSize.height - keyboard),
          );
          final check = find.byKey(AppKeys.clozeSubmitButton);
          await tester.ensureVisible(check);
          await tester.pumpAndSettle();
          expectTouchTarget(tester, check.hitTestable());
          await harness.drain(tester);
        });
      }

      testWidgets('last answer exposes an accessible summary ($locale)', (
        tester,
      ) async {
        await harness.pump(
          tester,
          const PracticeScreen(bookId: 1, scope: QuestionIdsScope([2])),
          surface: compactPhoneSize,
          locale: locale,
          textScale: maxSupportedTextScale,
        );
        final labels = tester.element(next).l10n;
        expect(find.bySemanticsLabel(labels.overview), findsWidgets);
        await tester.ensureVisible(choice('B'));
        await tester.pumpAndSettle();
        await harness.tapWithIo(tester, choice('B').hitTestable());
        final summary = next.hitTestable();
        expectTouchTarget(tester, summary);
        expect(
          tester.getSemantics(summary),
          isSemantics(
            label: labels.summary,
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
            hasTapAction: true,
          ),
        );
        await tester.tap(summary);
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.practiceSummary), findsOneWidget);
        final retry = find.byKey(AppKeys.practiceRetryMistakes);
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        expectTouchTarget(tester, retry.hitTestable());
        expect(
          find.bySemanticsLabel(labels.retryRoundMistakes(1)),
          findsOneWidget,
        );
        await harness.drain(tester);
      });

      testWidgets('long question scrolls independently of actions ($locale)', (
        tester,
      ) async {
        await tester.runAsync(
          () => harness.db.update('questions', {
            'content': locale.languageCode == 'zh'
                ? '请仔细阅读每个选项，选出所有只能被一和自身整除的质数。'
                : 'Read the options and choose every number with exactly two positive divisors.',
          }, where: 'id = 1'),
        );
        await harness.pump(
          tester,
          const PracticeScreen(bookId: 1),
          surface: compactPhoneSize,
          locale: locale,
          textScale: maxSupportedTextScale,
        );
        final action = tester.getRect(check);
        expect(action.bottom, lessThanOrEqualTo(compactPhoneSize.height));
        expectTouchTarget(tester, check);
        expectTouchTarget(tester, find.byKey(AppKeys.practicePrevButton));
        expect(choice('D').hitTestable(), findsNothing);
        final stem = find.byType(QuestionStem);
        final top = tester.getTopLeft(stem).dy;
        final initial = tester.getCenter(choice('D')).dy;
        await tester.ensureVisible(choice('D'));
        await tester.pumpAndSettle();
        expect(tester.getCenter(choice('D')).dy, lessThan(initial));
        expectTouchTarget(tester, choice('D').hitTestable());
        await tester.tap(choice('D').hitTestable());
        await tester.pumpAndSettle();
        expect(tester.getRect(check.hitTestable()), action);
        await harness.tapWithIo(tester, check.hitTestable());
        expect(check, findsNothing);
        expectTouchTarget(tester, next.hitTestable());
        await tester.tap(next.hitTestable());
        await tester.pumpAndSettle();
        expect(tester.widget<QuestionStem>(stem).question.id, 2);
        expectReadingFlow(tester, top);
        await harness.drain(tester);
      });
    }
  });
}
