import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/components/practice_question_layout.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fixtures.dart';
import '../support/test_app.dart';

void main() {
  const reading = SizedBox(height: 32, child: Text('Prompt'));
  // A 32 dp heading followed by four 56 dp rows with 8 dp between each pair.
  const choices = SizedBox(height: 280, child: Text('Choices'));

  testWidgets('wraps and row counts never recenter a short question', (
    tester,
  ) async {
    for (final height in [640.0, 728.0]) {
      double? stemTop;
      double? choicesTop;
      for (final (lines, rows) in [(1, 4), (3, 2), (2, 6)]) {
        final prompt = SizedBox(height: 30.0 * lines);
        final options = SizedBox(height: 32 + 56.0 * rows + 8 * (rows - 1));
        await pumpLocalized(
          tester,
          Scaffold(
            body: PracticeQuestionLayout(
              reading: prompt,
              questionBody: options,
              lowerChoices: true,
            ),
          ),
          surface: Size(390, height),
        );

        final stem = tester.getRect(find.byWidget(prompt));
        final body = tester.getRect(find.byWidget(options));
        stemTop ??= stem.top;
        choicesTop ??= body.top;
        expect(stem.top, stemTop);
        expect(stem.top, 12);
        expect(body.top, choicesTop);
        expect(body.top, lessThan(height * .52));
        if (rows == 4) expect(body.bottom, lessThanOrEqualTo(height - 12));
        expect(body.top - stem.bottom, greaterThanOrEqualTo(20));
        expect(body.left, 16);
        expect(body.right, 390 - 16);
      }
    }
  });

  testWidgets(
    'a tall illustrated prompt leaves a small gap below the last choice',
    (tester) async {
      const illustrated = SizedBox(height: 390);
      await pumpLocalized(
        tester,
        const Scaffold(
          body: PracticeQuestionLayout(
            reading: illustrated,
            questionBody: choices,
            lowerChoices: true,
          ),
        ),
        surface: const Size(390, 714),
      );
      final options = tester.getRect(find.byWidget(choices));
      expect(
        options.top,
        tester.getBottomLeft(find.byWidget(illustrated)).dy + 20,
      );
      expect(714 - options.bottom, 12);
    },
  );

  testWidgets('revealing and scrolling an explanation keeps the anchor', (
    tester,
  ) async {
    var scrolls = 0;
    Widget page({Widget? explanation}) => localizedApp(
      Scaffold(
        body: PracticeQuestionLayout(
          reading: reading,
          questionBody: choices,
          lowerChoices: true,
          explanation: explanation,
          onUserScroll: () => scrolls++,
        ),
      ),
    );
    await tester.pumpWidget(page());
    final before = tester.getRect(find.byWidget(choices));
    await tester.pumpWidget(
      page(
        explanation: const Column(
          children: [Text('Analysis'), SizedBox(height: 400)],
        ),
      ),
    );
    expect(tester.getRect(find.byWidget(choices)), before);
    expect(find.text('Analysis').hitTestable(), findsOneWidget);
    expect(scrolls, 0);
    await tester.drag(find.byWidget(choices), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(scrolls, greaterThan(0));
    expect(tester.getTopLeft(find.byWidget(choices)).dy, lessThan(before.top));
    expect(find.text('Analysis').hitTestable(), findsOneWidget);
  });

  testWidgets('cloze and flashcard content stays at the top', (tester) async {
    for (final stem in [reading, null]) {
      await tester.pumpWidget(
        localizedApp(
          Scaffold(
            body: PracticeQuestionLayout(
              reading: stem,
              questionBody: choices,
              lowerChoices: false,
            ),
          ),
        ),
      );
      final top = tester.getTopLeft(find.byWidget(choices)).dy;
      expect(top, stem == null ? 12 : 12 + 32 + 20);
    }
  });

  group('large text on a compact phone', () {
    for (final locale in [const Locale('en'), const Locale('zh')]) {
      testWidgets('long reading and all choices share one scroll ($locale)', (
        tester,
      ) async {
        var userScrolled = false;
        final reading = LayoutBuilder(
          builder: (context, constraints) =>
              MarkdownView(data: longChoiceQuestion.content),
        );
        final questionBody = ChoiceQuestionView(
          question: longChoiceQuestion,
          responses: const [],
          showAnswer: false,
          onSubmit: (_) {},
        );
        await pumpLocalized(
          tester,
          Scaffold(
            body: PracticeQuestionLayout(
              reading: reading,
              questionBody: questionBody,
              lowerChoices: true,
              onUserScroll: () => userScrolled = true,
            ),
          ),
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
        );
        final stem = tester.getRect(find.byWidget(reading));
        expect(stem.top, 12);
        expect(
          tester.getTopLeft(find.byWidget(questionBody)).dy,
          stem.bottom + 20,
        );
        final last = find.byKey(AppKeys.quizChoiceCard('C'));
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        expect(userScrolled, isFalse, reason: 'programmatic scrolling');
      });
    }
  });
}
