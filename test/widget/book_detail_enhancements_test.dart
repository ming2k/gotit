import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/dev/dev_ai_mode.dart';
import 'package:gotit/ui/screens/book_detail/book_detail_screen.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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
      'id': 'n1_a',
      'bookId': 1,
      'parentId': 'n1',
      'title': 'Atomic Structure',
      'questionCount': 2,
      'sortOrder': 0,
      'depth': 1,
    });
    await harness.db.insert('nodes', {
      'id': 'n2',
      'bookId': 1,
      'parentId': null,
      'title': 'Organic Reactions',
      'questionCount': 1,
      'sortOrder': 1,
      'depth': 0,
    });
    await harness.db.update(
      'nodes',
      {'questionCount': 4},
      where: 'id = ?',
      whereArgs: ['n1'],
    );
    await harness.db.insert(
      'questions',
      const Question(
        id: 3,
        bookId: 1,
        nodeId: 'n1_a',
        sortOrder: 3,
        content: 'What is the atomic number of Carbon?',
        choices: [
          QuestionChoice(key: 'A', content: '6'),
          QuestionChoice(key: 'B', content: '12'),
        ],
        answer: ['A'],
        explanation: 'Carbon has 6 protons and 100% pure diamond is carbon.',
      ).toMap(),
    );
    await harness.db.insert(
      'questions',
      const Question(
        id: 4,
        bookId: 1,
        nodeId: 'n1_a',
        sortOrder: 4,
        content: 'How many valence electrons does Neon have?',
        choices: [
          QuestionChoice(key: 'A', content: '8'),
          QuestionChoice(key: 'B', content: '2'),
        ],
        answer: ['A'],
      ).toMap(),
    );
    await harness.db.insert(
      'questions',
      const Question(
        id: 5,
        bookId: 1,
        nodeId: 'n2',
        sortOrder: 5,
        content: 'Which alkane has formula CH4?',
        choices: [
          QuestionChoice(key: 'A', content: 'Methane'),
          QuestionChoice(key: 'B', content: 'Ethane'),
        ],
        answer: ['A'],
      ).toMap(),
    );
    await harness.db.update('books', {
      'totalQuestions': 5,
      'totalNodes': 3,
    }, where: 'id = 1');
  });

  tearDown(harness.tearDown);

  testWidgets('BookDetailScreen shows rolled-up chapter progress and accuracy', (
    tester,
  ) async {
    final answers = UserAnswerRepository(harness.appDb);
    await answers.saveUserAnswer(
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
    await answers.saveUserAnswer(
      1,
      3,
      const UserAnswer(
        questionId: 3,
        bookId: 1,
        responses: ['B'],
        isCorrect: false,
        answeredAt: 200,
      ),
    );

    await harness.pump(tester, const BookDetailScreen(bookId: 1));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(AppKeys.bookDetailChaptersTab));
    await tester.pumpAndSettle();
    // Parent chapter n1 rolls up Q1 (direct, correct) + Q3 (child n1_a, wrong).
    expect(find.text('2/4 answered · 50% correct'), findsOneWidget);
    // Untouched chapter n2 keeps simple question count.
    expect(find.text('1 question'), findsOneWidget);

    // Expand n1 to inspect child n1_a's own progress.
    await tester.tap(find.byKey(AppKeys.bookDetailNodeTile('n1')));
    await tester.pumpAndSettle();
    expect(find.text('1/2 answered · 0% correct'), findsOneWidget);

    await harness.drain(tester);
  });

  testWidgets(
    'BookDetailScreen searches stems, explanations and literals, and opens practice',
    (tester) async {
      for (final locale in const [Locale('en'), Locale('zh')]) {
        await harness.pump(
          tester,
          const BookDetailScreen(bookId: 1),
          surface: compactPhoneSize,
          locale: locale,
          textScale: maxSupportedTextScale,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(AppKeys.bookDetailSearchButton));
        await tester.pumpAndSettle();

        // Default scope checks stems and choices, keeping explanations off.
        final stemChip = tester.widget<FilterChip>(
          find.byKey(AppKeys.questionSearchScope('stem')),
        );
        final choicesChip = tester.widget<FilterChip>(
          find.byKey(AppKeys.questionSearchScope('choices')),
        );
        final explanationChip = tester.widget<FilterChip>(
          find.byKey(AppKeys.questionSearchScope('explanation')),
        );
        expect(stemChip.selected, isTrue);
        expect(choicesChip.selected, isTrue);
        expect(explanationChip.selected, isFalse);

        // Literal % lives only in Q3's explanation: excluded by default,
        // surfaced via "Also search explanations", and never acts as wildcard.
        await tester.enterText(
          find.byKey(AppKeys.bookDetailSearchField),
          '100%',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.bookDetailSearchResult(3)), findsNothing);
        final includeExplanation = find.byKey(
          AppKeys.questionSearchIncludeExplanation,
        );
        expect(includeExplanation, findsOneWidget);
        await tester.ensureVisible(includeExplanation);
        await tester.pumpAndSettle();
        await tester.tap(includeExplanation);
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.bookDetailSearchResult(3)), findsOneWidget);
        expect(find.byKey(AppKeys.bookDetailSearchResult(1)), findsNothing);

        // Choice-only match shows contextual snippet and matched-field indicator.
        await tester.enterText(
          find.byKey(AppKeys.bookDetailSearchField),
          'Ethane',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.bookDetailSearchResult(5)), findsOneWidget);

        // Multiple matches expose "Practice matching" and single-item jump.
        await tester.enterText(
          find.byKey(AppKeys.bookDetailSearchField),
          'Carbon',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.bookDetailSearchResult(3)), findsOneWidget);

        await tester.enterText(find.byKey(AppKeys.bookDetailSearchField), 'a');
        await tester.pumpAndSettle();
        expect(
          find.byKey(AppKeys.bookDetailPracticeSearchResults),
          findsOneWidget,
        );

        final result5 = find.byKey(AppKeys.bookDetailSearchResult(5));
        await tester.scrollUntilVisible(
          result5,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await harness.tapWithIo(tester, result5);
        expect(find.byType(PracticeScreen), findsOneWidget);
        expect(find.textContaining('CH4', findRichText: true), findsOneWidget);
        await harness.drain(tester);
      }
    },
  );

  testWidgets(
    'TestResultScreen stars questions and opens AI Tutor with test answer context',
    (tester) async {
      final sessionRepo = StudySessionRepository(harness.appDb);
      final questions = await QuestionRepository(harness.appDb)
          .getQuestionsByIds([1, 3]);
      final sessionId = await sessionRepo.saveSession(
        const StudySession(
          bookId: 1,
          mode: StudySessionRepository.modeTest,
          totalQuestions: 2,
          startTime: 1000,
          lastActiveTime: 1000,
          isActive: true,
        ),
        paper: questions,
      );
      await sessionRepo.saveTestSnapshot(
        sessionId: sessionId,
        bookId: 1,
        answers: {
          1: const UserAnswer(
            questionId: 1,
            bookId: 1,
            responses: ['B'],
            isCorrect: false,
            answeredAt: 1100,
          ),
        },
        currentIndex: 1,
        elapsedSeconds: 45,
        submit: true,
      );

      await harness.pump(
        tester,
        Provider.value(
          value: AppEnvironment.dev(
            demoSeederFactory: (_) => throw UnimplementedError(),
            practiceTutorFactory: DevAiMode.mock.tutorFactory,
          ),
          child: TestResultScreen(sessionId: sessionId),
        ),
      );
      await tester.pumpAndSettle();

      final tile = find.byKey(AppKeys.testReviewItem(1));
      await tester.scrollUntilVisible(
        tile,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();

      final starButton = find.byKey(AppKeys.testReviewStarButton(1));
      await tester.ensureVisible(starButton);
      await tester.pumpAndSettle();
      await tester.tap(starButton);
      await tester.pumpAndSettle();

      expect(await ReviewRepository(harness.appDb).getStarredIds(1), {1});
      expect(find.text('Remove star'), findsOneWidget);

      final aiButton = find.byKey(AppKeys.testReviewAskAiButton(1));
      await tester.ensureVisible(aiButton);
      await tester.pumpAndSettle();
      await tester.tap(aiButton);
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.aiChatDrawer), findsOneWidget);
      // Contextual prompt uses the learner's wrong test answer ("B").
      expect(find.byKey(AppKeys.aiChatSuggestion('mistake')), findsOneWidget);
      await harness.drain(tester);
    },
  );

  testWidgets('Archived test from a deleted book omits star and AI actions', (
    tester,
  ) async {
    final sessionRepo = StudySessionRepository(harness.appDb);
    final questions = await QuestionRepository(harness.appDb)
        .getQuestionsByIds([1]);
    final sessionId = await sessionRepo.saveSession(
      const StudySession(
        bookId: 1,
        mode: StudySessionRepository.modeTest,
        totalQuestions: 1,
        startTime: 1000,
        lastActiveTime: 1000,
        isActive: true,
      ),
      paper: questions,
    );
    await sessionRepo.saveTestSnapshot(
      sessionId: sessionId,
      bookId: 1,
      answers: const {},
      currentIndex: 0,
      elapsedSeconds: 10,
      submit: true,
    );
    await harness.db.delete('books', where: 'id = 1');

    await harness.pump(tester, TestResultScreen(sessionId: sessionId));
    await tester.pumpAndSettle();

    final tile = find.byKey(AppKeys.testReviewItem(1));
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.testReviewStarButton(1)), findsNothing);
    expect(find.byKey(AppKeys.testReviewAskAiButton(1)), findsNothing);
    await harness.drain(tester);
  });
}
