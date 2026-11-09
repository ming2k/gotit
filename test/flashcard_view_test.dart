import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/question_type.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/practice/components/flashcard_view.dart';

void main() {
  testWidgets('tapping flashcard content flips and reveals the answer', (
    tester,
  ) async {
    var revealed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: FlashcardView(
            question: const Question(
              bookId: 1,
              questionType: QuestionType.flashcard,
              front: 'Front',
              back: 'Back',
            ),
            revealed: false,
            onReveal: () => revealed = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Front'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(revealed, isTrue);
  });
}
