import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:material_ui/material_ui.dart';

import '../support/test_app.dart';

void main() {
  testWidgets('choice card remains tappable through its semantics wrapper', (
    tester,
  ) async {
    var tapped = false;
    await pumpLocalized(
      tester,
      Scaffold(
        body: QuizChoiceCard(
          choice: const QuestionChoice(key: 'A', content: 'Alpha'),
          isSelected: false,
          showAnswer: false,
          isCorrectChoice: true,
          onTap: () => tapped = true,
        ),
      ),
    );

    final card = find.byType(QuizChoiceCard);
    expect(tester.getSize(card).height, 56);
    expect(
      tester.getSemantics(card),
      isSemantics(value: '', hasTapAction: true),
    );
    expect(
      tester.widget<QuizChoiceCard>(card).toString(),
      isNot(contains('correct')),
    );
    await tester.tap(find.text('Alpha'));
    expect(tapped, isTrue);
  });

  testWidgets('word keys wrap alongside large answer text', (tester) async {
    await pumpLocalized(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: QuizChoiceCard(
            choice: QuestionChoice(key: 'Alternative', content: 'A long key'),
            isSelected: false,
            showAnswer: true,
            isCorrectChoice: false,
          ),
        ),
      ),
      surface: compactPhoneSize,
      textScale: maxSupportedTextScale,
    );
    expect(tester.getSize(find.text('Alternative')).width, greaterThan(48));
    expect(tester.getSize(find.byType(QuizChoiceCard)).height, greaterThan(56));
  });

  testWidgets(
    'large dark-mode feedback identifies an incorrect choice without motion',
    (tester) async {
      await pumpLocalized(
        tester,
        const Scaffold(
          body: MediaQuery(
            data: MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(maxSupportedTextScale),
            ),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: QuizChoiceCard(
                choice: QuestionChoice(key: 'B', content: '平方数不可能是质数。'),
                multiSelect: true,
                isSelected: true,
                showAnswer: true,
                isCorrectChoice: false,
              ),
            ),
          ),
        ),
        locale: const Locale('zh'),
        dark: true,
        surface: compactPhoneSize,
      );
      final card = find.byType(QuizChoiceCard);
      expect(find.text('错选'), findsOneWidget);
      expect(
        tester.getSemantics(card),
        isSemantics(value: '错选', isChecked: true, hasTapAction: false),
      );
      expect(
        find.descendant(of: card, matching: find.byType(AnimatedScale)),
        findsNothing,
      );
    },
  );
}
