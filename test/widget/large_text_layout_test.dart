import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/node.dart';
import 'package:gotit/data/models/practice_progress.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/question_search.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/ui/common/confirmation_dialog.dart';
import 'package:gotit/ui/common/empty_state.dart';
import 'package:gotit/ui/common/error_state.dart';
import 'package:gotit/ui/common/image_lightbox.dart';
import 'package:gotit/ui/common/metric_card.dart';
import 'package:gotit/ui/common/question_search_widgets.dart';
import 'package:gotit/ui/screens/practice/components/choice_question_view.dart';
import 'package:gotit/ui/screens/practice/components/cloze_input_view.dart';
import 'package:gotit/ui/screens/practice/components/flashcard_view.dart';
import 'package:gotit/ui/screens/practice/components/node_picker_sheet.dart';
import 'package:gotit/ui/screens/practice/components/overview_sheet.dart';
import 'package:gotit/ui/screens/practice/components/quiz_choice_card.dart';
import 'package:gotit/ui/screens/settings/components/provider_logo.dart';
import 'package:gotit/ui/screens/settings/components/settings_widgets.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fixtures.dart';
import '../support/test_app.dart';

/// Layout regression suite for the accessibility target in ADR-0010: every
/// component must lay out without overflow on the smallest supported phone at
/// the largest supported text scale, in every shipped locale.
///
/// Flutter reports overflow as a FlutterError; the test binding fails the test
/// and prints the offending widget's creation site, so no explicit assertion
/// (which would swallow those details) is needed.
void main() {
  const locales = [Locale('en'), Locale('zh')];
  const scales = [1.0, maxSupportedTextScale];

  /// A page body as screens render it: scrollable, padded, inside a Scaffold.
  Widget page(Widget child) => Scaffold(
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );

  final components = <String, Widget Function()>{
    'QuizChoiceCard': () => page(
      QuizChoiceCard(
        choice: longChoiceQuestion.choices.first,
        multiSelect: true,
        isSelected: true,
        showAnswer: true,
        isCorrectChoice: true,
        onTap: () {},
      ),
    ),
    'ChoiceQuestionView (single)': () => page(
      ChoiceQuestionView(
        question: longChoiceQuestion,
        responses: const ['B'],
        showAnswer: true,
        onSubmit: (_) {},
      ),
    ),
    'ChoiceQuestionView (multi-select)': () => page(
      ChoiceQuestionView(
        question: multiSelectQuestion,
        responses: const [],
        showAnswer: false,
        onSubmit: (_) {},
      ),
    ),
    'ClozeInputView': () => page(
      ClozeInputView(
        question: clozeQuestion,
        responses: const ['mitochondria', ''],
        showAnswer: false,
        onSubmit: (_) {},
      ),
    ),
    'ClozeInputView (answer shown)': () => page(
      const ClozeInputView(
        question: clozeQuestion,
        responses: ['wrong', 'cell'],
        showAnswer: true,
      ),
    ),
    // PracticeScreen hosts the card inside a SingleChildScrollView.
    'FlashcardView (front)': () => page(
      FlashcardView(
        question: flashcardQuestion,
        revealed: false,
        onReveal: () {},
      ),
    ),
    'FlashcardView (back)': () =>
        page(const FlashcardView(question: flashcardQuestion, revealed: true)),
    'TestResultView': () => Scaffold(
      body: TestResultView(
        questions: const [longChoiceQuestion, multiSelectQuestion],
        answers: {
          1: const UserAnswer(
            questionId: 1,
            bookId: 1,
            responses: ['B'],
            isCorrect: false,
            answeredAt: 0,
          ),
        },
        elapsedSeconds: 3725,
        onPracticeMistakes: () {},
        onDone: () {},
      ),
    ),
    'EmptyState': () => Scaffold(
      body: EmptyState(
        icon: Icons.menu_book_outlined,
        title: 'Your library is empty',
        message: 'Import a question bank to start practising.',
        action: FilledButton(onPressed: () {}, child: const Text('Import')),
      ),
    ),
    'ErrorState': () => Scaffold(
      body: ErrorState(
        message: 'The database could not be opened. Try again.',
        onRetry: () {},
      ),
    ),
    'MetricCard row': () => page(
      const Row(
        children: [
          Expanded(
            child: MetricCard(
              label: 'Accuracy',
              value: '100%',
              subtext: 'last 7 days',
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: MetricCard(
              label: 'Answered',
              value: '12,345',
              subtext: 'all time',
            ),
          ),
        ],
      ),
    ),
    'Settings rows': () => page(
      SettingsSection(
        title: 'AI Tutor',
        footerText: 'Keys are stored in the platform keychain.',
        child: Column(
          children: [
            SettingsNavTile(
              leading: const ProviderLogo(providerId: 'opencode-go'),
              title: 'Provider and model selection',
              value: 'OpenCode Go · DeepSeek V4.1 Flash',
              onTap: () {},
            ),
            SettingsSwitchTile(
              title: 'Play sound effects after every answer',
              value: true,
              onChanged: (_) {},
            ),
            const SettingsTile(title: 'Version', value: '1.1.0 (build 3)'),
          ],
        ),
      ),
    ),
    'Question search scope bar and result tile': () => page(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QuestionSearchScopeBar(
            selectedFields: QuestionSearchField.defaults,
            padding: EdgeInsets.zero,
            onToggle: (_) {},
          ),
          const SizedBox(height: 8),
          QuestionSearchResultTile(
            hit: const QuestionSearchHit(
              question: longChoiceQuestion,
              matchedFields: {
                QuestionSearchField.choices,
                QuestionSearchField.explanation,
              },
            ),
            terms: const ['chloroplasts', 'sunlight'],
            answer: const UserAnswer(
              questionId: 1,
              bookId: 1,
              responses: ['A'],
              isCorrect: true,
              answeredAt: 0,
            ),
            chapterTitle: 'Chapter 1: Cellular energetics and photosynthesis',
            queuePosition: 128,
            onTap: () {},
          ),
        ],
      ),
    ),
  };

  for (final locale in locales) {
    for (final scale in scales) {
      final variant = '${locale.languageCode} @ ${scale}x';

      for (final entry in components.entries) {
        testWidgets('${entry.key} lays out ($variant)', (tester) async {
          await pumpLocalized(
            tester,
            entry.value(),
            surface: compactPhoneSize,
            locale: locale,
            textScale: scale,
          );
          await tester.pumpAndSettle();
        });
      }

      testWidgets('Archived passage and choices expand ($variant)', (
        tester,
      ) async {
        await pumpLocalized(
          tester,
          Scaffold(
            body: TestResultView(
              questions: [
                longChoiceQuestion.copyWith(parentContent: 'Original passage'),
              ],
              answers: const {},
              elapsedSeconds: 30,
              starredIds: {longChoiceQuestion.id},
              onToggleStar: (_) {},
              onAskAi: (_) {},
              onPracticeMistakes: null,
              onDone: () {},
            ),
          ),
          surface: compactPhoneSize,
          locale: locale,
          textScale: scale,
        );
        final tile = find.byKey(AppKeys.testReviewItem(longChoiceQuestion.id));
        await tester.scrollUntilVisible(
          tile,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Original passage', findRichText: true),
          findsWidgets,
        );
        for (final key in [
          AppKeys.testReviewStarButton(longChoiceQuestion.id),
          AppKeys.testReviewAskAiButton(longChoiceQuestion.id),
        ]) {
          final button = find.byKey(key);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        }
      });

      Future<void> present(
        WidgetTester tester,
        void Function(BuildContext context) open,
      ) async {
        await pumpLocalized(
          tester,
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => open(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          surface: compactPhoneSize,
          locale: locale,
          textScale: scale,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      testWidgets('OverviewSheet lays out ($variant)', (tester) async {
        int? selected;
        await present(
          tester,
          (context) => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => OverviewSheet(
              items: List.generate(
                120,
                (i) => (status: QuestionStatus.values[i % 4], starred: true),
              ),
              currentIndex: 57,
              onSelectQuestion: (index) => selected = index,
            ),
          ),
        );
        expect(find.textContaining('75%'), findsOneWidget);
        expect(find.textContaining('50%'), findsOneWidget);
        final current = find.byKey(AppKeys.overviewItem(57));
        expect(current.hitTestable(), findsOneWidget);
        final top = tester.getBottomLeft(find.byType(Divider)).dy;
        final bottom = tester.getBottomLeft(find.byType(CustomScrollView)).dy;
        expect(tester.getCenter(current).dy, closeTo((top + bottom) / 2, 1));
        await tester.tap(find.byKey(AppKeys.overviewJumpButton));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(AppKeys.overviewJumpInput), '121');
        await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.overviewJumpInput), findsOneWidget);
        await tester.tap(find.byKey(AppKeys.dialogCancelButton));
        await tester.pumpAndSettle();
        final first = find.byKey(AppKeys.overviewItem(0));
        await tester.scrollUntilVisible(
          first,
          -80,
          scrollable: find.descendant(
            of: find.byType(OverviewSheet),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        final cell = tester.getSize(first);
        expect(cell.shortestSide, greaterThanOrEqualTo(48));
        expect(selected, isNull);
        await tester.tap(find.byKey(AppKeys.overviewJumpButton));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(AppKeys.overviewJumpInput), '120');
        if (scale == 1) {
          await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
        } else {
          await tester.testTextInput.receiveAction(TextInputAction.go);
        }
        await tester.pumpAndSettle();
        expect(selected, 119);
        expect(find.byType(OverviewSheet), findsNothing);
      });

      testWidgets('Practice summary supports long counts ($variant)', (
        tester,
      ) async {
        await present(
          tester,
          (context) => showModalBottomSheet<OverviewAction>(
            context: context,
            isScrollControlled: true,
            builder: (_) => OverviewSheet(
              items: List.filled(120, (
                status: QuestionStatus.wrong,
                starred: true,
              )),
              currentIndex: 119,
              completedRound: const PracticeProgress(
                studiedCount: 120,
                gradedCount: 120,
                correctCount: 0,
              ),
              onSelectQuestion: (_) {},
            ),
          ),
        );
        for (final key in [
          AppKeys.practiceRetryMistakes,
          AppKeys.practiceFinish,
        ]) {
          final button = find.byKey(key);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
          expect(button.hitTestable(), findsOneWidget);
        }
      });

      testWidgets('NodePickerSheet lays out ($variant)', (tester) async {
        await present(
          tester,
          (context) => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => NodePickerSheet(
              nodes: [
                for (var i = 0; i < 12; i++)
                  Node(
                    id: 'n$i',
                    bookId: 1,
                    depth: i % 3,
                    questionCount: 40 + i,
                    title:
                        'Chapter $i: cellular respiration and the electron '
                        'transport chain',
                  ),
              ],
              currentPartitionId: 'n3',
              onNodeSelected: (_) {},
            ),
          ),
        );
      });

      testWidgets('ConfirmationDialog lays out ($variant)', (tester) async {
        await present(
          tester,
          (context) => ConfirmationDialog.show(
            context: context,
            title: 'Delete this question bank and all of its progress?',
            message:
                'Practice history, starred questions, and test records for '
                'this bank are removed permanently. This cannot be undone.',
            isDestructive: true,
          ),
        );
      });

      testWidgets('ImageLightbox lays out ($variant)', (tester) async {
        await present(
          tester,
          (context) => showImageLightbox(
            context,
            image: const SizedBox(width: 240, height: 180),
            caption:
                'Detailed reaction diagram comparing activation energy with '
                'and without an enzyme catalyst.',
          ),
        );
        expect(
          tester.getSize(find.byKey(AppKeys.imageLightboxCloseButton)).height,
          greaterThanOrEqualTo(48),
        );
      });
    }
  }
}
