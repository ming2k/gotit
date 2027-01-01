import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/bootstrap.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/practice_round.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:gotit/ui/screens/main_navigation_screen.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/test/test_hub_screen.dart';
import 'package:gotit/ui/screens/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';

void main() {
  setUpAll(useFfiSqlite);

  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late SettingsRepository settingsRepo;
  late BookRepository bookRepo;
  late QuestionRepository questionRepo;
  late StudySessionRepository sessionRepo;
  late UserAnswerRepository userAnswerRepo;
  late ReviewRepository reviewRepo;
  late PackageService packageService;
  late AppServices appServices;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keySoundEffects: false,
      SettingsRepository.keyHapticMode: 'off',
      SettingsRepository.keyConfettiEffect: false,
    });
    final prefs = await SharedPreferences.getInstance();
    final secretStore = InMemorySecretStore();
    settingsRepo = SettingsRepository(prefs, secretStore);

    tmp = Directory.systemTemp.createTempSync('gotit_fast_practice_');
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
    questionRepo = QuestionRepository(appDb);
    sessionRepo = StudySessionRepository(appDb);
    userAnswerRepo = UserAnswerRepository(appDb);
    reviewRepo = ReviewRepository(appDb);
    final paths = DirectoryAppPaths(tmp);
    final fileDialog = PlatformFileDialog(useNativeDialogs: false);
    packageService = PackageService(
      paths: paths,
      database: appDb,
      fileDialog: fileDialog,
    );
    appServices = AppServices(
      paths: paths,
      capabilities: AppCapabilities.mobile,
      databaseFactory: databaseFactoryFfi,
      secretStore: secretStore,
      database: appDb,
      fileDialog: fileDialog,
      platformName: 'test',
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedBooksAndQuestions() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await bookRepo.insertBook(
      Book(
        id: 1,
        contentHash: 'book_1',
        sourceName: 'book_1',
        name: 'Computer Networks',
        totalQuestions: 2,
        totalNodes: 1,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await bookRepo.insertBook(
      Book(
        id: 2,
        contentHash: 'book_2',
        sourceName: 'book_2',
        name: 'Operating Systems',
        totalQuestions: 3,
        totalNodes: 1,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await questionRepo.insertQuestions([
      const Question(
        id: 101,
        bookId: 1,
        nodeId: 'n1',
        content: 'Net Q1: What layer is TCP?',
        questionType: QuestionType.multipleChoice,
        answer: ['A'],
        choices: [
          QuestionChoice(key: 'A', content: 'Transport'),
          QuestionChoice(key: 'B', content: 'Network'),
        ],
      ),
      const Question(
        id: 102,
        bookId: 1,
        nodeId: 'n1',
        content: 'Net Q2: What port is HTTP?',
        questionType: QuestionType.multipleChoice,
        answer: ['A'],
        choices: [
          QuestionChoice(key: 'A', content: '80'),
          QuestionChoice(key: 'B', content: '22'),
        ],
      ),
      const Question(
        id: 201,
        bookId: 2,
        nodeId: 'n2',
        content: 'OS Q1: What is a mutex?',
        questionType: QuestionType.multipleChoice,
        answer: ['A'],
        choices: [
          QuestionChoice(key: 'A', content: 'Lock'),
          QuestionChoice(key: 'B', content: 'Pipe'),
        ],
      ),
      const Question(
        id: 202,
        bookId: 2,
        nodeId: 'n2',
        content: 'OS Q2: What is virtual memory?',
        questionType: QuestionType.multipleChoice,
        answer: ['A'],
        choices: [
          QuestionChoice(key: 'A', content: 'Address abstraction'),
          QuestionChoice(key: 'B', content: 'CPU cache'),
        ],
      ),
      const Question(
        id: 203,
        bookId: 2,
        nodeId: 'n2',
        content: 'OS Q3: What is thrashing?',
        questionType: QuestionType.multipleChoice,
        answer: ['A'],
        choices: [
          QuestionChoice(key: 'A', content: 'Excessive paging'),
          QuestionChoice(key: 'B', content: 'Deadlock'),
        ],
      ),
    ]);
  }

  Widget wrapWithProviders(Widget child) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsRepo),
        Provider<AppDatabase>.value(value: appDb),
        Provider<AppPaths>.value(value: appServices.paths),
        Provider<AppCapabilities>.value(value: appServices.capabilities),
        Provider<FileDialogPort>.value(value: appServices.fileDialog),
      ],
      child: child,
    );
  }

  test(
    'getMostRecentPracticeSession picks latest active Practice session',
    () async {
      await seedBooksAndQuestions();
      expect(await sessionRepo.getMostRecentPracticeSession(), isNull);

      final now = DateTime.now().millisecondsSinceEpoch;
      await sessionRepo.saveSession(
        StudySession(
          bookId: 1,
          mode: 'Practice',
          currentIndex: 0,
          totalQuestions: 2,
          startTime: now - 5000,
          lastActiveTime: now - 5000,
          isActive: true,
        ),
      );
      await sessionRepo.saveSession(
        StudySession(
          bookId: 2,
          mode: 'Practice',
          currentIndex: 1,
          totalQuestions: 3,
          startTime: now - 2000,
          lastActiveTime: now - 1000,
          isActive: true,
        ),
      );
      // A newer Test session should not shadow the Practice session.
      await sessionRepo.saveSession(
        StudySession(
          bookId: 1,
          mode: 'Test',
          currentIndex: 1,
          totalQuestions: 2,
          startTime: now,
          lastActiveTime: now,
          isActive: true,
        ),
        paper: const [Question(id: 1, bookId: 1), Question(id: 2, bookId: 1)],
      );

      final recent = await sessionRepo.getMostRecentPracticeSession();
      expect(recent, isNotNull);
      expect(recent!.bookId, 2);
      expect(recent.currentIndex, 1);
      expect(recent.mode, 'Practice');
    },
  );

  testWidgets(
    'Tapping a book item on HomeScreen directly enters PracticeScreen',
    (tester) async {
      await tester.runAsync(seedBooksAndQuestions);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          wrapWithProviders(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.lightTheme,
              home: HomeScreen(
                bookRepository: bookRepo,
                packageService: packageService,
                userAnswerRepository: userAnswerRepo,
              ),
            ),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 250));
      });
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(AppKeys.bookCard(1)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      // Landed directly in PracticeScreen on Question 1 of Book 1
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.textContaining('Net Q1'), findsOneWidget);
    },
  );

  testWidgets(
    'GotItApp auto-jumps to last practiced book & position and pops cleanly to Library',
    (tester) async {
      late PracticeRound savedRound;
      await tester.runAsync(() async {
        await seedBooksAndQuestions();
        final rounds = PracticeRoundRepository(appDb);
        for (final id in [201, 202, 203]) {
          await reviewRepo.setStarred(2, id, true);
        }
        final paper = await rounds.open(
          2,
          const ReviewScope(ReviewSet.starred),
        );
        await rounds.submit(
          paper!.round.id,
          const UserAnswer(
            bookId: 2,
            questionId: 201,
            responses: ['A'],
            isCorrect: true,
            answeredAt: 1,
          ),
        );
        await rounds.savePosition(paper.round.id, 1);
        // Removing a star keeps answered 201, prunes untouched 202 and advances
        // the bookmark to the next surviving question (203).
        await reviewRepo.setStarred(2, 201, false);
        await reviewRepo.setStarred(2, 202, false);
        savedRound = (await rounds.mostRecentActive())!;
      });

      await tester.runAsync(() async {
        await tester.pumpWidget(
          wrapWithProviders(
            GotItApp(
              settings: settingsRepo,
              services: appServices,
              initialRound: savedRound,
            ),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      // Directly landed on PracticeScreen at Book 2, Question 2 / 2 (OS Q3)
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.textContaining('OS Q3'), findsOneWidget);

      // Navigate back to Library; must stay on Library without re-jumping
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PracticeScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);
      expect(find.byKey(AppKeys.bookCard(2)), findsOneWidget);
    },
  );

  testWidgets(
    'GotItApp stays on Library when no historical practice record exists',
    (tester) async {
      await tester.runAsync(seedBooksAndQuestions);

      await tester.runAsync(() async {
        await tester.pumpWidget(
          wrapWithProviders(
            GotItApp(settings: settingsRepo, services: appServices),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(find.byType(PracticeScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);
      expect(find.byKey(AppKeys.bookCard(2)), findsOneWidget);
    },
  );

  testWidgets('MainNavigationScreen lazily initializes secondary tabs', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        wrapWithProviders(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.lightTheme,
            home: MainNavigationScreen(
              bookRepository: bookRepo,
              sessionRepository: sessionRepo,
              reviewRepository: reviewRepo,
              packageService: packageService,
            ),
          ),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    // Only Library tab is mounted initially; secondary tabs are deferred
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(TestHubScreen), findsNothing);
    expect(find.byType(SettingsScreen), findsNothing);

    // Selecting Test lazily mounts it
    await tester.runAsync(() async {
      await tester.tap(find.byKey(AppKeys.navTest));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(find.byType(TestHubScreen), findsOneWidget);
    expect(find.byType(SettingsScreen), findsNothing);
  });
}
