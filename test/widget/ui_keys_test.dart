import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/errors/crash_reporter.dart';
import 'package:gotit/core/theme/app_icons.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/node.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/node_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/common/confirmation_dialog.dart';
import 'package:gotit/ui/screens/book_detail/book_detail_screen.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:gotit/ui/screens/main_navigation_screen.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/settings/ai_tutor_settings_screen.dart';
import 'package:gotit/ui/screens/settings/appearance_settings_screen.dart';
import 'package:gotit/ui/screens/settings/data_settings_screen.dart';
import 'package:gotit/ui/screens/settings/practice_settings_screen.dart';
import 'package:gotit/ui/screens/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/app_harness.dart' show quietPreferences;
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);

  late Database db;
  late AppDatabase appDb;
  late SettingsRepository settingsRepo;
  late BookRepository bookRepo;
  late StudySessionRepository sessionRepo;
  late UserAnswerRepository userAnswerRepo;
  late ReviewRepository reviewRepo;
  late QuestionRepository questionRepo;
  late NodeRepository nodeRepo;
  late PackageService packageService;
  late Directory tmp;

  setUp(() async {
    SharedPreferences.setMockInitialValues(quietPreferences);
    final prefs = await SharedPreferences.getInstance();
    settingsRepo = SettingsRepository(prefs, InMemorySecretStore());
    tmp = Directory.systemTemp.createTempSync('gotit_keys_test_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: (db, version) async {
          await AppDatabase.createSchema(db);
        },
      ),
    );
    appDb = AppDatabase.attach(db);

    bookRepo = BookRepository(appDb);
    sessionRepo = StudySessionRepository(appDb);
    userAnswerRepo = UserAnswerRepository(appDb);
    reviewRepo = ReviewRepository(appDb);
    questionRepo = QuestionRepository(appDb);
    nodeRepo = NodeRepository(appDb);
    packageService = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildAppWrapper(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsRepo),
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
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(800, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await pumpLoadedScreen(tester, buildAppWrapper(child));
  }

  Finder glyph(Key key, IconData icon) =>
      find.descendant(of: find.byKey(key), matching: find.byIcon(icon));

  void expectToolbar(WidgetTester tester, Map<Key, IconData> actions) {
    for (final entry in actions.entries) {
      final button = find.byKey(entry.key);
      expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
      final icon = glyph(entry.key, entry.value);
      expect(tester.getSize(icon), const Size.square(24));
      expect(
        IconTheme.of(tester.element(icon)).color,
        AppTheme.lightTheme.colorScheme.onSurface,
      );
    }
  }

  group('Main Navigation Shell Keys', () {
    testWidgets('search results use the full space above the keyboard', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        MainNavigationScreen(
          bookRepository: bookRepo,
          sessionRepository: sessionRepo,
          reviewRepository: reviewRepo,
          packageService: packageService,
        ),
        size: compactPhoneSize,
      );
      await tester.tap(find.byKey(AppKeys.homeSearchButton));
      const keyboard = 260.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final results = find.byType(RefreshIndicator);
      expect(
        tester.getBottomLeft(results).dy,
        compactPhoneSize.height - keyboard,
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(results).dy,
        tester.getTopLeft(find.byKey(AppKeys.mainNavigationBar)).dy,
      );
    });

    testWidgets('mounts keys on navigation bar and destinations', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        MainNavigationScreen(
          bookRepository: bookRepo,
          sessionRepository: sessionRepo,
          reviewRepository: reviewRepo,
          packageService: packageService,
        ),
      );

      expect(find.byKey(AppKeys.mainNavigationBar), findsOneWidget);
      expect(
        glyph(AppKeys.navLibrary, AppIcons.librarySelected),
        findsOneWidget,
      );
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      expect(glyph(AppKeys.navTest, AppIcons.test), findsOneWidget);
      expect(glyph(AppKeys.navSettings, AppIcons.settings), findsOneWidget);
      expect(
        glyph(AppKeys.homeImportFromFileButton, AppIcons.importFile),
        findsOneWidget,
      );
      await tester.tap(find.byKey(AppKeys.navSettings));
      await tester.pumpAndSettle();
      expect(glyph(AppKeys.navLibrary, AppIcons.library), findsOneWidget);
      expect(
        glyph(AppKeys.navSettings, AppIcons.settingsSelected),
        findsOneWidget,
      );
    });
  });

  group('Home / Library Screen Keys', () {
    testWidgets('mounts search and action keys', (tester) async {
      await tester.runAsync(() async {
        final now = DateTime.now().millisecondsSinceEpoch;
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'math_101',
            sourceName: 'math_101',
            name: 'Advanced Calculus',
            totalQuestions: 20,
            totalNodes: 3,
            createdAt: now,
            updatedAt: now,
          ),
        );
      });

      await pumpScreen(
        tester,
        HomeScreen(
          bookRepository: bookRepo,
          packageService: packageService,
          userAnswerRepository: userAnswerRepo,
        ),
      );

      expectToolbar(tester, {
        AppKeys.homeSearchButton: AppIcons.search,
        AppKeys.homeImportButton: AppIcons.importFile,
      });
      expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);
      expect(find.byKey(AppKeys.bookQuickActions(1)), findsOneWidget);

      // Tap search button to expose search text field
      await tester.tap(find.byKey(AppKeys.homeSearchButton));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.homeSearchField), findsOneWidget);
      expect(find.byKey(AppKeys.homeClearSearchButton), findsNothing);
      expectToolbar(tester, {
        AppKeys.homeCloseSearchButton: AppIcons.back,
        AppKeys.homeImportButton: AppIcons.importFile,
      });

      // Close search and open quick actions sheet
      await tester.tap(find.byKey(AppKeys.homeCloseSearchButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.sheetStartPractice), findsOneWidget);
      expect(find.byKey(AppKeys.sheetPreviewFlashcards), findsOneWidget);
      expect(find.byKey(AppKeys.sheetStartMistakes), findsOneWidget);
      expect(find.byKey(AppKeys.sheetStartStarred), findsOneWidget);
      expect(find.byKey(AppKeys.sheetPreviewMistakes), findsOneWidget);
      expect(find.byKey(AppKeys.sheetPreviewStarred), findsOneWidget);
      expect(find.byKey(AppKeys.sheetViewDetails), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.sheetClose));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.sheetStartPractice), findsNothing);
    });
  });

  group('Book Detail Screen Keys', () {
    testWidgets('mounts action keys and chapter tiles', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'cs_101',
            sourceName: 'cs_101',
            name: 'Data Structures',
            totalQuestions: 15,
            totalNodes: 2,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await nodeRepo.insertNodes([
          const Node(
            id: 'node_ch1',
            bookId: 1,
            title: 'Arrays & Linked Lists',
            questionCount: 15,
            sortOrder: 1,
            depth: 0,
          ),
          const Node(
            id: 'node_sec1',
            parentId: 'node_ch1',
            bookId: 1,
            title: 'Dynamic Arrays',
            questionCount: 7,
            sortOrder: 1,
            depth: 1,
          ),
        ]);
      });

      await pumpScreen(tester, const BookDetailScreen(bookId: 1));

      expect(find.byKey(AppKeys.bookDetailMoreMenu), findsOneWidget);
      expect(find.byKey(AppKeys.bookDetailPracticeButton), findsOneWidget);
      expect(find.byKey(AppKeys.bookDetailPreviewButton), findsOneWidget);
      expect(find.byKey(AppKeys.bookDetailActiveTab), findsOneWidget);
      expect(find.byKey(AppKeys.bookDetailHistoryTab), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.bookDetailChaptersTab));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.bookDetailChaptersTree), findsOneWidget);
      expect(
        find.byKey(AppKeys.bookDetailNodeTile('node_ch1')),
        findsOneWidget,
      );
      expect(
        find.byKey(AppKeys.bookDetailNodeExpandIcon('node_ch1')),
        findsOneWidget,
      );

      // Subtree and Practice All action are collapsed initially
      expect(find.byKey(AppKeys.bookDetailNodeTile('node_sec1')), findsNothing);
      expect(
        find.byKey(AppKeys.bookDetailNodePracticeAll('node_ch1')),
        findsNothing,
      );

      // Tap expansion tile to expand
      await tester.tap(find.text('Arrays & Linked Lists'));
      await tester.pumpAndSettle();

      // Subtree, Practice All action card, and child leaf node are now visible
      expect(
        find.byKey(AppKeys.bookDetailNodeSubtree('node_ch1')),
        findsOneWidget,
      );
      expect(
        find.byKey(AppKeys.bookDetailNodePracticeAll('node_ch1')),
        findsOneWidget,
      );
      expect(
        find.byKey(AppKeys.bookDetailNodeTile('node_sec1')),
        findsOneWidget,
      );
    });

    testWidgets('shows nested chapter title in continue practice card', (
      tester,
    ) async {
      late int roundId;
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'cs_nested',
            sourceName: 'cs_nested.ezp',
            name: 'Data Structures',
            totalQuestions: 10,
            totalNodes: 2,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await nodeRepo.insertNodes([
          const Node(
            id: 'node_ch1',
            bookId: 1,
            title: 'Root Chapter',
            questionCount: 10,
            sortOrder: 0,
            depth: 0,
          ),
          const Node(
            id: 'node_sec1',
            parentId: 'node_ch1',
            bookId: 1,
            title: 'Nested Subchapter',
            questionCount: 4,
            sortOrder: 0,
            depth: 1,
          ),
        ]);
        await questionRepo.insertQuestions([
          for (var id = 1; id <= 4; id++)
            Question(
              id: id,
              bookId: 1,
              nodeId: 'node_sec1',
              content: 'Question $id',
              answer: const ['A'],
            ),
        ]);
        final rounds = PracticeRoundRepository(appDb);
        final paper = await rounds.open(1, const ChapterScope('node_sec1'));
        roundId = paper!.round.id;
        await rounds.savePosition(roundId, 1);
      });

      await pumpScreen(tester, const BookDetailScreen(bookId: 1));

      expect(find.byKey(AppKeys.roundTile(roundId)), findsOneWidget);
      expect(find.textContaining('Nested Subchapter'), findsOneWidget);
    });
  });

  group('Practice Screen Keys', () {
    testWidgets('mounts interactive controls and choice keys', (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'quiz_1',
            sourceName: 'quiz_1',
            name: 'Algorithms',
            totalQuestions: 2,
            totalNodes: 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await nodeRepo.insertNodes([
          const Node(id: 'n1', bookId: 1, title: 'Search'),
        ]);
        await questionRepo.insertQuestions([
          const Question(
            id: 101,
            bookId: 1,
            nodeId: 'n1',
            content: 'What is the time complexity of binary search?',
            questionType: QuestionType.multipleChoice,
            answer: ['A'],
            explanation:
                'Binary search halves the search space each step: O(log n).',
            choices: [
              QuestionChoice(key: 'A', content: 'O(log n)'),
              QuestionChoice(key: 'B', content: 'O(n)'),
              QuestionChoice(key: 'C', content: 'O(n^2)'),
            ],
          ),
          const Question(
            id: 102,
            bookId: 1,
            nodeId: 'n1',
            content: 'Second question',
            answer: ['B'],
          ),
        ]);
        final rounds = PracticeRoundRepository(appDb);
        final paper = await rounds.open(1, const BookScope());
        await rounds.submit(
          paper!.round.id,
          UserAnswer(
            bookId: 1,
            questionId: 101,
            responses: ['A'],
            isCorrect: true,
            answeredAt: now,
          ),
        );
      });

      await pumpScreen(
        tester,
        const PracticeScreen(bookId: 1, mode: 'Practice'),
      );

      expectToolbar(tester, {
        AppKeys.practiceSearchButton: AppIcons.search,
        AppKeys.practiceChaptersButton: AppIcons.chapters,
        AppKeys.practiceOverviewButton: AppIcons.overview,
        AppKeys.practiceMoreMenu: AppIcons.more,
      });
      await tester.tap(find.byKey(AppKeys.practiceMoreMenu));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.practiceResetButton), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(glyph(AppKeys.practiceStarButton, AppIcons.star), findsOneWidget);
      expect(find.byKey(AppKeys.practicePrevButton), findsOneWidget);
      expect(find.byKey(AppKeys.practiceNextButton), findsOneWidget);
      final tutor = find.byKey(AppKeys.practiceAskAiButton);
      expect(
        tester.getSize(glyph(AppKeys.practiceAskAiButton, AppIcons.tutor)),
        const Size.square(24),
      );
      expect(
        find.descendant(of: tutor, matching: find.text('AI')),
        findsNothing,
      );
      expect(
        tester.getSemantics(tutor),
        isSemantics(isButton: true, tooltip: 'AI Tutor', label: ''),
      );

      expect(find.byKey(AppKeys.quizChoiceCard('A')), findsOneWidget);
      expect(find.byKey(AppKeys.quizChoiceCard('B')), findsOneWidget);
      expect(find.byKey(AppKeys.quizChoiceCard('C')), findsOneWidget);

      // Explanation is displayed without redundant Ask AI button
      expect(find.text('Explanation'), findsOneWidget);
      expect(find.text('Ask AI'), findsNothing);
    });
  });

  group('Practice Screen Multi-select', () {
    Future<void> seedMultiSelect() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await bookRepo.insertBook(
        Book(
          id: 1,
          contentHash: 'quiz_multi',
          sourceName: 'quiz_multi',
          name: 'Primes',
          totalQuestions: 1,
          totalNodes: 1,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await questionRepo.insertQuestions([
        const Question(
          id: 201,
          bookId: 1,
          nodeId: 'n1',
          content: 'Which numbers are prime?',
          questionType: QuestionType.multipleChoice,
          answer: ['A', 'C'],
          choices: [
            QuestionChoice(key: 'A', content: '2'),
            QuestionChoice(key: 'B', content: '4'),
            QuestionChoice(key: 'C', content: '7'),
          ],
        ),
      ]);
    }

    Future<void> answerWith(WidgetTester tester, List<String> keys) async {
      await tester.runAsync(seedMultiSelect);
      await pumpScreen(
        tester,
        const PracticeScreen(bookId: 1, mode: 'Practice'),
      );
      await tester.runAsync(() async {
        for (final key in keys) {
          await tester.tap(find.byKey(AppKeys.quizChoiceCard(key)));
          await tester.pump();
        }
        await tester.tap(find.byKey(AppKeys.choiceSubmitButton));
        await tester.pump();
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
    }

    testWidgets('grades a partial selection wrong', (tester) async {
      await answerWith(tester, ['A']);

      final saved = await tester.runAsync(
        () => userAnswerRepo.getUserAnswer(201),
      );
      expect(saved!.responses, ['A']);
      expect(saved.isCorrect, isFalse);
      expect(find.byKey(AppKeys.choiceSubmitButton), findsNothing);
    });

    testWidgets('grades the exact selection correct', (tester) async {
      await answerWith(tester, ['C', 'A']);

      final saved = await tester.runAsync(
        () => userAnswerRepo.getUserAnswer(201),
      );
      expect(saved!.responses, ['A', 'C']);
      expect(saved.isCorrect, isTrue);
    });
  });

  group('Settings Screens Keys', () {
    testWidgets('mounts keys on Settings hub nav tiles', (tester) async {
      await pumpScreen(tester, SettingsScreen(packageService: packageService));

      expect(find.byKey(AppKeys.settingsTileAppearance), findsOneWidget);
      expect(find.byKey(AppKeys.settingsTilePractice), findsOneWidget);
      expect(find.byKey(AppKeys.settingsTileAiTutor), findsOneWidget);
      expect(find.byKey(AppKeys.settingsTileData), findsOneWidget);
    });

    testWidgets('mounts keys on Appearance screen controls', (tester) async {
      await pumpScreen(tester, const AppearanceSettingsScreen());

      expect(find.byKey(AppKeys.themeModeSystem), findsOneWidget);
      expect(find.byKey(AppKeys.themeModeLight), findsOneWidget);
      expect(find.byKey(AppKeys.themeModeDark), findsOneWidget);
      expect(find.byKey(AppKeys.langSystem), findsOneWidget);
      expect(find.byKey(AppKeys.langEn), findsOneWidget);
      expect(find.byKey(AppKeys.langZh), findsOneWidget);
    });

    testWidgets('mounts keys on Practice & Feedback toggles', (tester) async {
      await pumpScreen(tester, const PracticeSettingsScreen());

      expect(find.byKey(AppKeys.switchAutoAdvance), findsOneWidget);
      expect(find.byKey(AppKeys.switchShowAnalysis), findsOneWidget);
      expect(find.byKey(AppKeys.switchShowProgress), findsOneWidget);
      expect(find.byKey(AppKeys.switchSoundEffects), findsOneWidget);
      expect(find.byKey(AppKeys.switchContinuousFeedback), findsOneWidget);
      expect(find.byKey(AppKeys.hapticModeTile), findsOneWidget);
      expect(find.byKey(AppKeys.switchConfettiEffect), findsOneWidget);
    });

    testWidgets('mounts keys on AI Tutor settings fields', (tester) async {
      await settingsRepo.switchProvider('custom');
      await pumpScreen(
        tester,
        const AiTutorSettingsScreen(),
        size: const Size(800, 3200),
      );

      expect(find.byKey(AppKeys.aiProviderDropdown), findsOneWidget);
      expect(find.byKey(AppKeys.aiProtocolDropdown), findsOneWidget);
      expect(find.byKey(AppKeys.aiBaseUrlField), findsOneWidget);
      expect(find.byKey(AppKeys.aiModelDropdown), findsOneWidget);
      expect(find.byKey(AppKeys.aiApiKeyField), findsOneWidget);
      expect(find.byKey(AppKeys.aiTestConnectionButton), findsOneWidget);
      expect(find.byKey(AppKeys.aiResetPromptButton), findsOneWidget);
      expect(find.byKey(AppKeys.aiSystemPromptField), findsOneWidget);
      expect(find.byKey(AppKeys.switchAiIncludeStem), findsOneWidget);
      expect(find.byKey(AppKeys.switchAiIncludeOptions), findsOneWidget);
      expect(find.byKey(AppKeys.switchAiIncludeAnswer), findsOneWidget);
      expect(find.byKey(AppKeys.switchAiIncludeExplanation), findsOneWidget);
    });

    testWidgets('mounts keys on Data & Storage actions across flavors', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        DataSettingsScreen(packageService: packageService),
      );

      expect(find.byKey(AppKeys.dataSeedDemoButton), findsNothing);
      expect(find.byKey(AppKeys.dataClearAllButton), findsOneWidget);
      expect(
        glyph(AppKeys.dataExportBackupButton, AppIcons.exportFile),
        findsOneWidget,
      );
      expect(
        glyph(AppKeys.dataRestoreBackupButton, AppIcons.importFile),
        findsOneWidget,
      );
      expect(
        glyph(AppKeys.dataExportDiagnosticsButton, AppIcons.exportFile),
        findsOneWidget,
      );

      await pumpScreen(
        tester,
        DataSettingsScreen(
          packageService: packageService,
          demoSeeder: _NoopDemoSeeder(),
        ),
      );

      expect(find.byKey(AppKeys.dataSeedDemoButton), findsOneWidget);
      expect(find.byKey(AppKeys.dataClearAllButton), findsOneWidget);
    });
  });

  group('Confirmation Dialog Keys', () {
    testWidgets('mounts dialog confirm and cancel keys', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => ConfirmationDialog.show(
                  context: ctx,
                  title: 'Delete Question',
                  message: 'Are you sure?',
                ),
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.confirmationDialog), findsOneWidget);
      expect(find.byKey(AppKeys.dialogCancelButton), findsOneWidget);
      expect(find.byKey(AppKeys.dialogConfirmButton), findsOneWidget);
    });
  });
}

class _NoopDemoSeeder implements DemoSeedPort {
  @override
  Future<void> seedOnFirstLaunch(CrashReporter reporter) async {}

  @override
  Future<int> seedDemoPackages({DemoSeedProgressCallback? onProgress}) async =>
      0;
}
