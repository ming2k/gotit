import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/common/markdown_view.dart';
import 'package:gotit/ui/screens/practice/components/cloze_input_view.dart';
import 'package:gotit/ui/screens/practice/components/question_stem.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
  const question = Question(
    bookId: 1,
    questionType: QuestionType.fillBlank,
    content: 'HTTP 协议默认使用的端口号是 __________。',
    answer: ['80'],
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('compact dark fill-in prompt and submission ($locale)', (
      tester,
    ) async {
      final submissions = <List<String>>[];
      await pumpLocalized(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const QuestionStem(question: question),
                ClozeInputView(
                  question: question,
                  responses: const [],
                  showAnswer: false,
                  onSubmit: submissions.add,
                ),
              ],
            ),
          ),
        ),
        dark: true,
        locale: locale,
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
      );
      expect(
        tester.widget<MarkdownView>(find.byType(MarkdownView)).data,
        'HTTP 协议默认使用的端口号是 ____。',
      );
      final field = find.byKey(AppKeys.clozeInputField(0));
      final submit = find.byKey(AppKeys.clozeSubmitButton);
      expect(find.descendant(of: field, matching: submit), findsOneWidget);
      await tester.enterText(field, '  ');
      await tester.pump();
      expect(tester.widget<IconButton>(submit).onPressed, isNull);
      await tester.enterText(field, ' 80 ');
      await tester.pumpAndSettle();
      expect(tester.getSize(submit).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(submit);
      expect(submissions, [
        ['80'],
      ]);
    });
  }
}
