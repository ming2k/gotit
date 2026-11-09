import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/question_choice.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';

void main() {
  testWidgets('choice card remains tappable through its semantics wrapper', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: QuizChoiceCard(
            choice: const QuestionChoice(key: 'A', content: 'Alpha'),
            isSelected: false,
            showAnswer: false,
            isCorrectChoice: false,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Alpha'));
    expect(tapped, isTrue);
  });
}
