import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:material_ui/material_ui.dart';

const _choices = [
  QuestionChoice(key: 'A', content: 'Two'),
  QuestionChoice(key: 'B', content: 'Four'),
  QuestionChoice(key: 'C', content: 'Seven'),
];

const _multi = Question(
  id: 1,
  bookId: 1,
  content: 'Which are prime?',
  choices: _choices,
  answer: ['A', 'C'],
  questionType: QuestionType.multipleChoice,
);

const _single = Question(
  id: 2,
  bookId: 1,
  content: 'Which is even?',
  choices: _choices,
  answer: ['B'],
  questionType: QuestionType.multipleChoice,
);

Future<void> _pump(
  WidgetTester tester, {
  required Question question,
  List<String> responses = const [],
  bool showAnswer = false,
  ValueChanged<List<String>>? onSubmit,
}) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ChoiceQuestionView(
            question: question,
            responses: responses,
            showAnswer: showAnswer,
            onSubmit: onSubmit,
          ),
        ),
      ),
    ),
  );
}

FilledButton _checkButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(AppKeys.choiceSubmitButton));

void main() {
  testWidgets('single-answer questions submit on the first tap', (
    tester,
  ) async {
    final submitted = <List<String>>[];
    await _pump(tester, question: _single, onSubmit: submitted.add);

    expect(find.byKey(AppKeys.choiceSubmitButton), findsNothing);
    expect(find.text('Multi-select'), findsNothing);

    await tester.tap(find.byKey(AppKeys.quizChoiceCard('B')));
    expect(submitted, [
      ['B'],
    ]);
  });

  testWidgets(
    'a correct single answer keeps the text and following row in place',
    (tester) async {
      await _pump(tester, question: _single, onSubmit: (_) {});
      final selected = find.byKey(AppKeys.quizChoiceCard('B'));
      final last = find.byKey(AppKeys.quizChoiceCard('C'));
      final labelRect = tester.getRect(find.text('Four'));
      final content = find.descendant(
        of: selected,
        matching: find.byType(MarkdownView),
      );
      final availableWidth =
          tester.getRect(selected).right - tester.getRect(content).left - 14;
      expect(
        tester.renderObject<RenderBox>(content).constraints.maxWidth,
        availableWidth,
      );
      final lastRect = tester.getRect(last);
      expect(tester.getSize(selected).height, 56);
      expect(lastRect.top - tester.getBottomLeft(selected).dy, 8);

      await _pump(
        tester,
        question: _single,
        responses: const ['B'],
        showAnswer: true,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Four')), labelRect);
      expect(tester.getRect(last), lastRect);
      expect(
        tester.renderObject<RenderBox>(content).constraints.maxWidth,
        availableWidth,
      );
      expect(
        find.descendant(of: selected, matching: find.byType(Icon)),
        findsNothing,
      );
      expect(find.text('Correct'), findsNothing);
      expect(
        tester.getSemantics(selected),
        isSemantics(value: 'Correct', isSelected: true),
      );
    },
  );

  testWidgets('multi-select toggles locally and submits only on check', (
    tester,
  ) async {
    final submitted = <List<String>>[];
    await _pump(tester, question: _multi, onSubmit: submitted.add);

    expect(find.text('Multi-select'), findsOneWidget);
    expect(_checkButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(AppKeys.quizChoiceCard('C')));
    await tester.pump();
    expect(submitted, isEmpty);
    expect(_checkButton(tester).onPressed, isNotNull);
    expect(
      tester.getSemantics(find.byKey(AppKeys.quizChoiceCard('C'))),
      isSemantics(isChecked: true),
    );
    expect(find.text('Correct'), findsNothing);
    expect(find.text('Missed'), findsNothing);

    await tester.tap(find.byKey(AppKeys.quizChoiceCard('A')));
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('B')));
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('B')));
    await tester.pump();

    await tester.tap(find.byKey(AppKeys.choiceSubmitButton));
    expect(submitted, [
      ['A', 'C'],
    ], reason: 'submitted in choice order, with B toggled off again');
  });

  testWidgets('multi-select check is disabled until the selection changes', (
    tester,
  ) async {
    final submitted = <List<String>>[];
    await _pump(
      tester,
      question: _multi,
      responses: const ['A'],
      onSubmit: submitted.add,
    );

    expect(_checkButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(AppKeys.quizChoiceCard('C')));
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.choiceSubmitButton));
    expect(submitted, [
      ['A', 'C'],
    ]);
  });

  testWidgets('revealed answers lock the choices and hide check', (
    tester,
  ) async {
    final submitted = <List<String>>[];
    await _pump(
      tester,
      question: _multi,
      responses: const ['A'],
      showAnswer: true,
      onSubmit: submitted.add,
    );

    expect(find.byKey(AppKeys.choiceSubmitButton), findsNothing);
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('C')));
    await tester.pump();
    expect(submitted, isEmpty);

    expect(
      find.descendant(
        of: find.byType(ChoiceQuestionView),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
    expect(find.text('Correct'), findsOneWidget);
    expect(find.text('Missed'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(AppKeys.quizChoiceCard('C'))),
      isSemantics(
        label: 'C. Seven',
        value: 'Missed',
        hasCheckedState: true,
        isChecked: false,
        hasTapAction: false,
      ),
    );
  });

  testWidgets('preview shows answers without marking omissions', (
    tester,
  ) async {
    await _pump(tester, question: _multi, showAnswer: true);
    expect(find.text('Correct answer'), findsNWidgets(2));
    expect(find.text('Missed'), findsNothing);
  });

  testWidgets('multi-select choices expose checkbox semantics', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      question: _multi,
      responses: const ['A'],
      onSubmit: (_) {},
    );

    expect(
      tester.getSemantics(find.byKey(AppKeys.quizChoiceCard('A'))),
      isSemantics(
        label: 'A. Two',
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
        isButton: true,
      ),
    );
    handle.dispose();
  });
}
