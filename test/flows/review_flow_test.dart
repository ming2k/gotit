import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_icons.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/common/round_tile.dart';
import 'package:gotit/ui/screens/book_detail/book_detail_screen.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/ui/screens/test/test_hub_screen.dart';
import 'package:gotit/ui/screens/test/test_result_view.dart';
import 'package:gotit/ui/screens/test/test_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);

  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late SettingsRepository settings;
  late BookRepository bookRepo;
  late ReviewRepository reviewRepo;
  late StudySessionRepository sessionRepo;
  late UserAnswerRepository answerRepo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keySoundEffects: false,
      SettingsRepository.keyHapticMode: 'off',
      SettingsRepository.keyConfettiEffect: false,
      SettingsRepository.keyTestQuestionCount: 10,
    });
    settings = SettingsRepository(
      await SharedPreferences.getInstance(),
      InMemorySecretStore(),
    );
    tmp = Directory.systemTemp.createTempSync('gotit_review_flow_');
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    appDb = AppDatabase.attach(db);
    bookRepo = BookRepository(appDb);
    reviewRepo = ReviewRepository(appDb);
    sessionRepo = StudySessionRepository(appDb);
    answerRepo = UserAnswerRepository(appDb);
  });

  tearDown(() async {
    await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> seedBook() async {
    await bookRepo.insertBook(
      const Book(
        id: 1,
        contentHash: 'chem',
        sourceName: 'chem.ezp',
        name: 'Chemistry',
        totalQuestions: 2,
        totalNodes: 1,
        createdAt: 0,
        updatedAt: 0,
      ),
    );
    await db.insert('nodes', {
      'id': 'n1',
      'bookId': 1,
      'title': 'Atoms',
      'sortOrder': 0,
      'depth': 0,
    });
    await QuestionRepository(appDb).insertQuestions([
      for (final (id, stem) in [(1, 'Chem Q1'), (2, 'Chem Q2')])
        Question(
          id: id,
          bookId: 1,
          nodeId: 'n1',
          sortOrder: id,
          content: stem,
          questionType: QuestionType.multipleChoice,
          answer: const ['A'],
          choices: const [
            QuestionChoice(key: 'A', content: 'Right'),
            QuestionChoice(key: 'B', content: 'Wrong'),
          ],
        ),
    ]);
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    double textScale = 1.0,
    Locale? locale,
    Size? surface,
    bool dark = false,
  }) async {
    if (surface != null) {
      tester.view
        ..physicalSize = surface
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            Provider<AppDatabase>.value(value: appDb),
            Provider<AppPaths>.value(value: DirectoryAppPaths(tmp)),
            Provider<AppCapabilities>.value(value: AppCapabilities.mobile),
            Provider<FileDialogPort>.value(
              value: PlatformFileDialog(useNativeDialogs: false),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            locale: locale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  /// Taps with real I/O allowed to finish, since taps here write SQLite.
  Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  // A pushed route can still be offstage on its first frame. Allow real
  // database and package reads until the saved results are on screen.
  Future<void> openHistory(WidgetTester tester, Finder card) async {
    await tester.runAsync(() async {
      await tester.tap(card);
      final result = find.byType(TestResultView);
      final timer = Stopwatch()..start();
      while (result.evaluate().isEmpty) {
        if (timer.elapsed >= const Duration(seconds: 10)) {
          fail('The saved test did not open');
        }
        await tester.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
  }

  /// Runs [action] then pumps frames with real async, so animations that
  /// trigger SQLite work on completion (route pops, dismissals) can finish.
  Future<void> settleIo(
    WidgetTester tester,
    Future<void> Function() action,
  ) async {
    await tester.runAsync(() async {
      await action();
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future.delayed(const Duration(milliseconds: 40));
      }
    });
    await tester.pumpAndSettle();
  }

  Future<int> count(String table) async =>
      (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).single['n']!
          as int;

  Widget library() => HomeScreen(
    bookRepository: bookRepo,
    packageService: PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    ),
  );

  Widget testHubScreen() =>
      TestHubScreen(bookRepository: bookRepo, sessionRepository: sessionRepo);

  testWidgets('empty review sets disable practice and preview', (tester) async {
    await tester.runAsync(seedBook);
    await pump(tester, library());
    await tapAndWait(tester, find.byKey(AppKeys.bookQuickActions(1)));
    for (final key in [AppKeys.sheetStartMistakes, AppKeys.sheetStartStarred]) {
      final tile = tester.widget<RoundTile>(find.byKey(key));
      expect(tile.onTap, isNull);
      expect(tile.onPreview, isNull);
    }
  });

  testWidgets(
    'Review opens practice on exactly the wrong or starred questions',
    (tester) async {
      await tester.runAsync(() async {
        await seedBook();
        await answerRepo.saveUserAnswer(
          1,
          2,
          const UserAnswer(responses: ['B'], isCorrect: false, answeredAt: 0),
        );
        await reviewRepo.setStarred(1, 1, true);
      });
      await pump(tester, library());

      await tapAndWait(tester, find.byKey(AppKeys.bookQuickActions(1)));
      await tapAndWait(tester, find.byKey(AppKeys.sheetStartMistakes));
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.textContaining('Chem Q2'), findsOneWidget);
      // A resumable round freezes the review set without moving book positions.
      expect(await tester.runAsync(() => count('practice_rounds')), 1);
      expect(find.byKey(AppKeys.practiceChaptersButton), findsNothing);
      expect(await tester.runAsync(() => count('study_sessions')), 0);
    },
  );

  testWidgets(
    'Starred drawer action opens practice on starred questions only',
    (tester) async {
      await tester.runAsync(() async {
        await seedBook();
        await reviewRepo.setStarred(1, 1, true);
      });
      await pump(tester, library());

      await tapAndWait(tester, find.byKey(AppKeys.bookQuickActions(1)));
      await tapAndWait(tester, find.byKey(AppKeys.sheetStartStarred));
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.textContaining('Chem Q1'), findsOneWidget);
    },
  );

  testWidgets('Starring in practice is stored apart from answers', (
    tester,
  ) async {
    await tester.runAsync(seedBook);
    await pump(tester, const PracticeScreen(bookId: 1));

    expect(find.byIcon(AppIcons.star), findsOneWidget);
    await tapAndWait(tester, find.byKey(AppKeys.practiceStarButton));

    expect(find.byIcon(AppIcons.starred), findsOneWidget);
    expect(await tester.runAsync(() => reviewRepo.getStarredIds(1)), {1});
    expect(await tester.runAsync(() => count('user_answers')), 0);
  });

  Future<void> seedPassages() async {
    final result = await PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    ).importFile(File('assets/demo_packages/demo-passage.ezp'));
    expect(result.isSuccess, isTrue, reason: result.errorMessage);
  }

  testWidgets('Chapter jumps keep the whole paper and its answers', (
    tester,
  ) async {
    await tester.runAsync(seedPassages);
    await pump(tester, const PracticeScreen(bookId: 1));
    final choice = find.byKey(AppKeys.quizChoiceCard('B'));
    await tester.ensureVisible(choice);
    await tapAndWait(tester, choice);

    await tapAndWait(tester, find.byKey(AppKeys.practiceChaptersButton));
    expect(find.text('Q1–4'), findsOneWidget);
    expect(find.text('Q1–2'), findsOneWidget);
    expect(find.text('Q3–4'), findsOneWidget);
    expect(find.text('All Questions'), findsNothing);
    expect(find.byIcon(AppIcons.check), findsNothing);
    await settleIo(tester, () => tester.tap(find.text('历史短文')));
    expect(find.text('3 / 4'), findsOneWidget);
    expect(find.textContaining('The Great Wall of China'), findsOneWidget);

    final rows = await tester.runAsync(
      () => PracticeRoundRepository(appDb).list(bookId: 1),
    );
    expect(rows!.single.scope, const BookScope());
    expect(rows.single.currentIndex, 2);
    expect(rows.single.progress.studiedCount, 1);

    await tapAndWait(tester, find.byKey(AppKeys.practicePrevButton));
    expect(find.text('2 / 4'), findsOneWidget);
    expect(find.textContaining('A black hole is'), findsOneWidget);
    await tapAndWait(tester, find.byKey(AppKeys.practiceNextButton));
    expect(find.text('3 / 4'), findsOneWidget);
  });

  testWidgets('Chapter jumps in preview do not create a round', (tester) async {
    await tester.runAsync(seedPassages);
    await pump(
      tester,
      const PracticeScreen(bookId: 1, mode: StudySessionRepository.modePreview),
      locale: const Locale('zh'),
      dark: true,
    );
    await tapAndWait(tester, find.byKey(AppKeys.practiceChaptersButton));
    expect(find.text('第 3–4 题'), findsOneWidget);
    await tapAndWait(tester, find.text('历史短文'));
    expect(find.text('3 / 4'), findsOneWidget);
    await tapAndWait(tester, find.byKey(AppKeys.practiceChaptersButton));
    await tapAndWait(tester, find.text('科普阅读'));
    expect(find.text('1 / 4'), findsOneWidget);
    expect(await tester.runAsync(() => count('practice_rounds')), 0);
  });

  Future<void> seedAnsweredBook() async {
    await seedBook();
    for (final id in [1, 2]) {
      await answerRepo.saveUserAnswer(
        1,
        id,
        const UserAnswer(responses: ['A'], isCorrect: true, answeredAt: 0),
      );
    }
    await reviewRepo.setStarred(1, 2, true);
  }

  testWidgets(
    'Reset stays on the current question and preserves its neighbours',
    (tester) async {
      final rounds = PracticeRoundRepository(appDb);
      await tester.runAsync(() async {
        await seedAnsweredBook();
        final paper = await rounds.open(1, const ChapterScope('n1'));
        await rounds.submit(
          paper!.round.id,
          const UserAnswer(
            bookId: 1,
            questionId: 2,
            responses: ['B'],
            isCorrect: false,
            answeredAt: 42,
          ),
        );
        await rounds.savePosition(paper.round.id, 1);
      });
      await pump(
        tester,
        const PracticeScreen(bookId: 1, scope: ChapterScope('n1')),
      );
      await tapAndWait(tester, find.byKey(AppKeys.practiceMoreMenu));
      await tapAndWait(tester, find.byKey(AppKeys.practiceResetButton));
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.byKey(AppKeys.confirmationDialog), findsNothing);
      final left = await tester.runAsync(() => answerRepo.getUserAnswers(1));
      expect(left!.keys, unorderedEquals([1, 2]));
      final old = await tester.runAsync(() => rounds.history(2));
      expect(old!.single.answer.responses, ['A']);
      expect(old.single.round, isNull);
      expect(left[2]!.responses, ['A']);
      expect(await tester.runAsync(() => count('answer_attempts')), 3);
      final round = await tester.runAsync(rounds.mostRecentActive);
      expect(round!.progress.studiedCount, 0);
      expect(await tester.runAsync(() => reviewRepo.getStarredIds(1)), {2});
      await tapAndWait(tester, find.byKey(AppKeys.quizChoiceCard('B')));
      final updated = await tester.runAsync(() => answerRepo.getUserAnswer(2));
      expect(updated!.responses, ['B']);
      final history = await tester.runAsync(() => rounds.history(2));
      expect(history!.map((a) => a.answer.responses.single), ['B', 'A']);
      expect(history.first.round!.id, round.id);
      expect(await tester.runAsync(() => count('answer_attempts')), 4);
    },
  );

  testWidgets('Reset clears unsubmitted multiple selections', (tester) async {
    await tester.runAsync(() async {
      await seedBook();
      await db.update('questions', {'answer': '["A","B"]'}, where: 'id = 1');
    });
    await pump(tester, const PracticeScreen(bookId: 1));
    final submit = find.byKey(AppKeys.choiceSubmitButton);
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('A')));
    await tester.pump();
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    await tester.tap(find.byKey(AppKeys.practiceMoreMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.practiceResetButton));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
  });

  testWidgets('Preview has no answer reset action', (tester) async {
    await tester.runAsync(seedAnsweredBook);
    await pump(
      tester,
      const PracticeScreen(bookId: 1, mode: StudySessionRepository.modePreview),
    );
    expect(find.byKey(AppKeys.practiceOverviewButton), findsOneWidget);
    expect(find.byKey(AppKeys.practiceResetButton), findsNothing);
  });

  testWidgets(
    'Starting a new round requires confirmation and keeps old answers and stars',
    (tester) async {
      await tester.runAsync(() async {
        await seedAnsweredBook();
        await bookRepo.insertBook(
          const Book(
            id: 2,
            contentHash: 'bio',
            sourceName: 'bio.ezp',
            name: 'Biology',
            totalQuestions: 1,
            totalNodes: 0,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
        await QuestionRepository(appDb).insertQuestions([
          const Question(id: 3, bookId: 2, content: 'Bio Q1'),
        ]);
        await answerRepo.saveUserAnswer(
          2,
          3,
          const UserAnswer(responses: ['A'], isCorrect: true, answeredAt: 0),
        );
      });
      await pump(tester, const BookDetailScreen(bookId: 1));
      for (final confirm in [false, true]) {
        await tapAndWait(tester, find.byKey(AppKeys.bookDetailMoreMenu));
        await tapAndWait(tester, find.byKey(AppKeys.bookDetailNewRound));
        expect(find.byKey(AppKeys.confirmationDialog), findsOneWidget);
        expect(await tester.runAsync(() => count('user_answers')), 3);
        await tapAndWait(
          tester,
          find.byKey(
            confirm ? AppKeys.dialogConfirmButton : AppKeys.dialogCancelButton,
          ),
        );
      }
      expect(
        await tester.runAsync(() => answerRepo.getUserAnswers(1)),
        hasLength(2),
      );
      expect(await tester.runAsync(() => count('practice_rounds')), 1);
      expect(
        await tester.runAsync(() => answerRepo.getUserAnswer(3)),
        isNotNull,
      );
      expect(await tester.runAsync(() => reviewRepo.getStarredIds(1)), {2});
    },
  );

  testWidgets('changing the test bank clears the old chapter', (tester) async {
    await tester.runAsync(() async {
      await seedBook();
      await bookRepo.insertBook(
        const Book(
          id: 2,
          contentHash: 'bio',
          sourceName: 'bio.ezp',
          name: 'Biology',
          totalQuestions: 1,
          totalNodes: 1,
          createdAt: 0,
          updatedAt: 0,
          sortOrder: 2,
        ),
      );
      await db.insert('nodes', {
        'id': 'n2',
        'bookId': 2,
        'title': 'Cells',
        'sortOrder': 0,
        'depth': 0,
      });
    });
    await pump(tester, testHubScreen());
    await tapAndWait(tester, find.byKey(AppKeys.testHubScopePicker));
    await tapAndWait(tester, find.byKey(AppKeys.testScopeOption('n1')));
    expect(find.text('Atoms'), findsOneWidget);
    await tapAndWait(tester, find.byKey(AppKeys.testHubBookPicker));
    await settleIo(
      tester,
      () => tester.tap(find.byKey(AppKeys.testBookOption(2))),
    );
    expect(find.text('Biology'), findsOneWidget);
    expect(find.text('Entire Question Bank'), findsOneWidget);
    await tapAndWait(tester, find.byKey(AppKeys.testHubScopePicker));
    expect(find.byKey(AppKeys.testScopeOption('n1')), findsNothing);
    await tapAndWait(tester, find.byKey(AppKeys.testScopeOption('n2')));
    await tapAndWait(tester, find.byKey(AppKeys.testHubStartButton));
    final test = tester.widget<TestScreen>(find.byType(TestScreen));
    expect(test.bookId, 2);
    expect(test.nodeId, 'n2');
  });

  testWidgets(
    'TestHub launches isolated tests, tracks history, practices exact test mistakes, and deletes records',
    (tester) async {
      await tester.runAsync(seedBook);
      await pump(tester, testHubScreen());

      expect(find.byKey(AppKeys.testHubBookPicker), findsOneWidget);
      expect(find.byKey(AppKeys.testHubScopePicker), findsOneWidget);
      expect(find.byKey(AppKeys.questionCountButton(10)), findsOneWidget);
      expect(find.byKey(AppKeys.questionCountButton(50)), findsOneWidget);
      expect(find.byKey(AppKeys.testHubStartButton), findsOneWidget);
      expect(find.text('No tests yet'), findsOneWidget);

      await tapAndWait(tester, find.byKey(AppKeys.questionCountButton(50)));
      expect(settings.testQuestionCount, 50);

      await tapAndWait(tester, find.byKey(AppKeys.testHubStartButton));
      expect(find.byType(TestScreen), findsOneWidget);

      // Answer Q1 wrong, leave Q2 unanswered.
      await tapAndWait(tester, find.byKey(AppKeys.quizChoiceCard('B')));
      await tapAndWait(tester, find.byKey(AppKeys.testSubmitTopButton));
      await tapAndWait(tester, find.byKey(AppKeys.dialogConfirmButton));

      expect(find.byType(TestResultView), findsOneWidget);
      expect(find.byKey(AppKeys.testPracticeMistakesButton), findsOneWidget);
      // Tests are isolated from daily practice progress.
      expect(await tester.runAsync(() => count('user_answers')), 0);

      // Practice mistakes from this specific test (1 wrong question).
      await tapAndWait(tester, find.byKey(AppKeys.testPracticeMistakesButton));
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(find.text('1 / 1'), findsOneWidget);

      // Return to TestHub and inspect history.
      await tester.runAsync(() async {
        await tester.pageBack();
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      final historyTile = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('test_history_'),
      );
      expect(historyTile, findsOneWidget);
      expect(find.textContaining('0/2 correct · 00:0'), findsOneWidget);
      expect(find.text('No tests yet'), findsNothing);

      // Reopen test result from TestHub history.
      await openHistory(tester, historyTile);
      expect(find.byType(TestResultScreen), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.textContaining('Chem Q'), findsNWidgets(2));

      // Delete the record from its result screen; the hub refreshes on return.
      await tapAndWait(tester, find.byKey(AppKeys.testResultDeleteButton));
      await tapAndWait(tester, find.byKey(AppKeys.dialogConfirmButton));
      expect(find.byType(TestResultScreen), findsNothing);
      expect(find.text('No tests yet'), findsOneWidget);
    },
  );

  testWidgets('Submitted papers remain readable after deleting the last book', (
    tester,
  ) async {
    await tester.runAsync(seedBook);
    await pump(tester, testHubScreen());
    await tapAndWait(tester, find.byKey(AppKeys.testHubStartButton));
    await tapAndWait(tester, find.byKey(AppKeys.quizChoiceCard('B')));
    await tapAndWait(tester, find.byKey(AppKeys.testSubmitTopButton));
    await tapAndWait(tester, find.byKey(AppKeys.dialogConfirmButton));
    await tester.runAsync(() => bookRepo.deleteBook(1));
    await tapAndWait(tester, find.byKey(AppKeys.testFinishButton));
    expect(find.byKey(AppKeys.testHubStartButton), findsNothing);
    expect(find.text('Chemistry'), findsOneWidget);
    await openHistory(tester, find.text('Chemistry'));
    expect(find.textContaining('Chem Q'), findsNWidgets(2));
    expect(find.byKey(AppKeys.testPracticeMistakesButton), findsNothing);
    final result = tester.widget<TestResultView>(find.byType(TestResultView));
    expect(result.questions.first.choices.map((c) => c.content), [
      'Right',
      'Wrong',
    ]);
    expect(result.answers.values.single.responses, ['B']);
  });

  testWidgets(
    'Test question map jumps between questions; swipe deletes history',
    (tester) async {
      await tester.runAsync(seedBook);
      await pump(tester, testHubScreen());

      await tapAndWait(tester, find.byKey(AppKeys.testHubStartButton));
      expect(find.text('1 / 2'), findsOneWidget);

      await tapAndWait(tester, find.byKey(AppKeys.testQuestionMapButton));
      expect(find.text('Question Map'), findsOneWidget);
      await tapAndWait(tester, find.byKey(AppKeys.testQuestionMapItem(1)));
      expect(find.text('2 / 2'), findsOneWidget);
      // Jumping ahead changes the position but never counts as an answer.
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0,
      );
      expect(
        tester.getSize(find.byKey(AppKeys.testQuestionMapButton)).height,
        greaterThanOrEqualTo(48),
      );

      await tapAndWait(tester, find.byKey(AppKeys.testSubmitTopButton));
      await tapAndWait(tester, find.byKey(AppKeys.dialogConfirmButton));
      await settleIo(tester, () async {
        await tester.tap(find.byKey(AppKeys.testFinishButton));
      });

      final historyTile = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('test_history_'),
      );
      expect(historyTile, findsOneWidget);

      await tester.drag(historyTile, const Offset(-600, 0));
      await tester.pumpAndSettle();
      // Confirming lets the dismiss animation finish, which then deletes and
      // reloads; drive frames with real async so that SQLite work completes.
      await settleIo(tester, () async {
        await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
      });
      expect(historyTile, findsNothing);
      expect(find.text('No tests yet'), findsOneWidget);
    },
  );

  group('screens lay out at large text on a compact phone (ADR-0010)', () {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final variant = '${locale.languageCode} @ ${maxSupportedTextScale}x';
      testWidgets('Dark test pickers and responsive controls ($variant)', (
        tester,
      ) async {
        await tester.runAsync(seedBook);
        await pump(
          tester,
          testHubScreen(),
          textScale: maxSupportedTextScale,
          locale: locale,
          surface: compactPhoneSize,
          dark: true,
        );
        for (final (picker, option) in [
          (AppKeys.testHubBookPicker, AppKeys.testBookOption(1)),
          (AppKeys.testHubScopePicker, AppKeys.testScopeOption('n1')),
        ]) {
          await tester.ensureVisible(find.byKey(picker));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(picker));
          await tester.pumpAndSettle();
          final target = find.byKey(option);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
          await tester.tap(target);
          await tester.pumpAndSettle();
        }
        final count = find.byKey(AppKeys.questionCountButton(100));
        await tester.ensureVisible(count);
        await tester.pumpAndSettle();
        await tester.tap(count);
        await tester.pumpAndSettle();
        expect(settings.testQuestionCount, 100);
        expect(tester.getSize(count).width, greaterThanOrEqualTo(48));
      });
      testWidgets(
        'Only confirmed deletion in bank details removes data ($variant)',
        (tester) async {
          await tester.runAsync(seedAnsweredBook);
          await pump(
            tester,
            HomeScreen(
              bookRepository: bookRepo,
              packageService: PackageService(
                paths: DirectoryAppPaths(tmp),
                database: appDb,
              ),
            ),
            textScale: maxSupportedTextScale,
            locale: locale,
            surface: compactPhoneSize,
          );
          final card = find.byKey(AppKeys.bookCard(1));
          await tester.ensureVisible(card);
          await tester.pumpAndSettle();
          final strings = tester.element(card).l10n;
          await tester.drag(card, const Offset(-300, 0));
          await tester.pumpAndSettle();
          expect(find.byKey(AppKeys.confirmationDialog), findsNothing);
          await tester.longPress(card);
          await tester.pumpAndSettle();
          expect(find.text(strings.deleteQuestionBank), findsNothing);
          final details = find.byKey(AppKeys.sheetViewDetails);
          await tester.ensureVisible(details);
          await tester.pumpAndSettle();
          await settleIo(tester, () => tester.tap(details));

          Future<void> requestDeletion() async {
            await tester.tap(find.byKey(AppKeys.bookDetailMoreMenu));
            await tester.pumpAndSettle();
            final delete = find.byKey(AppKeys.bookDetailDeleteBook);
            await tester.ensureVisible(delete);
            await tester.pumpAndSettle();
            await tester.tap(delete);
            await tester.pumpAndSettle();
            expect(
              find.text(strings.deleteQuestionBankMessage('Chemistry')),
              findsOneWidget,
            );
            expect(find.text(strings.confirmDeletion), findsOneWidget);
            for (final key in [
              AppKeys.dialogCancelButton,
              AppKeys.dialogConfirmButton,
            ]) {
              expect(find.byKey(key).hitTestable(), findsOneWidget);
              expect(
                tester.getSize(find.byKey(key)).height,
                greaterThanOrEqualTo(48),
              );
            }
          }

          await requestDeletion();
          await tester.tap(find.byKey(AppKeys.dialogCancelButton));
          await tester.pumpAndSettle();
          expect(await tester.runAsync(() => count('books')), 1);
          expect(await tester.runAsync(() => count('user_answers')), 2);
          expect(await tester.runAsync(() => count('starred_questions')), 1);

          await requestDeletion();
          await settleIo(
            tester,
            () => tester.tap(find.byKey(AppKeys.dialogConfirmButton)),
          );
          expect(card, findsNothing);
          expect(await tester.runAsync(() => count('books')), 0);
          expect(await tester.runAsync(() => count('user_answers')), 0);
          expect(await tester.runAsync(() => count('starred_questions')), 0);
        },
      );

      testWidgets('New round dialog ($variant)', (tester) async {
        await tester.runAsync(seedAnsweredBook);
        await pump(
          tester,
          const BookDetailScreen(bookId: 1),
          textScale: maxSupportedTextScale,
          locale: locale,
          surface: compactPhoneSize,
        );
        await tester.tap(find.byKey(AppKeys.bookDetailMoreMenu));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(AppKeys.bookDetailNewRound));
        await tester.pumpAndSettle();
        expect(find.byKey(AppKeys.dialogCancelButton), findsOneWidget);
      });
      final screens = <String, Widget Function()>{
        'Library': library,
        'Test hub': testHubScreen,
        'Practice': () => const PracticeScreen(bookId: 1),
        'Book detail': () => const BookDetailScreen(bookId: 1),
        'Test in progress': () => const TestScreen(bookId: 1, questionCount: 2),
      };
      for (final entry in screens.entries) {
        testWidgets('${entry.key} ($variant)', (tester) async {
          await tester.runAsync(seedBook);
          await pump(
            tester,
            entry.value(),
            textScale: maxSupportedTextScale,
            locale: locale,
            surface: compactPhoneSize,
          );
        });
      }
    }
  });
}
