import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/ui/common/dopamine_progress_bar.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/components/question_stem.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useFfiSqlite);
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

  void expectTouchTarget(WidgetTester tester, Finder target) {
    final size = tester.getSize(target);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  }

  for (final (height, locale) in const [
    (844.0, Locale('en')),
    (932.0, Locale('zh')),
  ]) {
    testWidgets(
      'short questions keep their positions at 390×$height ($locale)',
      (tester) async {
        await tester.runAsync(
          () => harness.db.update('questions', {
            'content': 'Which answer is correct?',
          }, where: 'id = 2'),
        );
        await harness.pump(
          tester,
          const PracticeScreen(bookId: 1),
          surface: Size(390, height),
          locale: locale,
        );
        final stem = find.byType(QuestionStem);
        final stemTop = tester.getTopLeft(stem).dy;
        final choiceTop = tester.getTopLeft(choice('A')).dy;
        final action = tester.getRect(check);
        final progress = find.byType(DopamineProgressBar);
        expect(stemTop - tester.getBottomLeft(progress).dy, 12);

        void expectAnchors(int questionId) {
          final view = tester.widget<ChoiceQuestionView>(
            find.byType(ChoiceQuestionView),
          );
          expect(view.question.id, questionId);
          expect(tester.getTopLeft(stem).dy, stemTop);
          expect(tester.getTopLeft(choice('A')).dy, choiceTop);
          expect(tester.getRect(next.hitTestable()), action);
        }

        expect(action.center.dy, greaterThan(height * .85));
        // Short questions leave their first target near the middle. Pinning
        // compact rows to the bottom would push it below the thumb zone.
        expect(
          tester.getCenter(choice('A')).dy,
          inInclusiveRange(height * .42, height * .55),
        );
        final lastBottom = tester.getBottomLeft(choice('D')).dy;
        expect(lastBottom, inInclusiveRange(height * .75, action.top - 16));
        final rows = <String, Rect>{};
        for (final key in ['A', 'B', 'C', 'D']) {
          expectTouchTarget(tester, choice(key).hitTestable());
          rows[key] = tester.getRect(choice(key));
          expect(tester.getSize(choice(key)).height, 56);
        }
        for (final key in ['A', 'C']) {
          await tester.tap(choice(key).hitTestable());
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(choice('A')).dy, choiceTop);
        }
        expect(tester.getRect(check), action);
        await harness.tapWithIo(tester, check.hitTestable());
        expect(check, findsNothing);
        expectAnchors(1);
        for (final row in rows.entries) {
          expect(tester.getRect(choice(row.key)), row.value);
        }

        await harness.tapWithIo(tester, next.hitTestable());
        expectAnchors(2);

        await harness.tapWithIo(
          tester,
          find.byKey(AppKeys.practicePrevButton).hitTestable(),
        );
        expectAnchors(1);
        await harness.drain(tester);
      },
    );
  }

  group('large text on a compact phone', () {
    for (final locale in [const Locale('en'), const Locale('zh')]) {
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
        await harness.drain(tester);
      });
    }
  });
}
