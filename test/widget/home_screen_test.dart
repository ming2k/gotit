import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/core/state/library_state.dart';
import 'package:provider/provider.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fixtures.dart';
import '../support/selected_files_dialog.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useWidgetSqlite);

  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late BookRepository bookRepo;
  late StudySessionRepository sessionRepo;
  late UserAnswerRepository userAnswerRepo;
  late PackageService packageService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});

    tmp = Directory.systemTemp.createTempSync('gotit_home_test_');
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
    packageService = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pumpHomeScreen(
    WidgetTester tester, {
    double textScale = 1.0,
    Locale? locale,
    Size? surface,
  }) async {
    if (surface != null) {
      tester.view
        ..physicalSize = surface
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.lightTheme,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: ChangeNotifierProvider(
          create: (_) => LibraryState(),
          child: HomeScreen(
            bookRepository: bookRepo,
            sessionRepository: sessionRepo,
            packageService: packageService,
            userAnswerRepository: userAnswerRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final count = find.byKey(AppKeys.homeBankCount);

  void expectLibraryCount(WidgetTester tester, int total) {
    final strings = tester.element(count).l10n;
    final title = find.text(strings.navLibrary);
    expect(title, findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: count),
      findsOneWidget,
    );
    expect(tester.widget<Text>(count).data, '$total');
    expect(tester.getCenter(count).dx, greaterThan(tester.getCenter(title).dx));
    expect(
      tester.getCenter(count).dx,
      lessThan(tester.getTopLeft(find.byKey(AppKeys.homeSearchButton)).dx),
    );
    expect(
      find.bySemanticsLabel(
        RegExp('${strings.navLibrary}\\s+${strings.total} $total'),
      ),
      findsOneWidget,
    );
  }

  testWidgets('an archived test does not add a bank to the library', (
    tester,
  ) async {
    await tester.runAsync(
      () => db.insert(
        'study_sessions',
        const StudySession(
          bookId: null,
          mode: StudySessionRepository.modeTest,
          startTime: 1,
          lastActiveTime: 2,
          isCompleted: true,
          isActive: false,
          testBookName: 'Archived book',
        ).toMap(),
      ),
    );
    await pumpHomeScreen(tester);
    expectLibraryCount(tester, 0);
    expect(find.text('Archived book'), findsNothing);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('first-run import help is reachable in $locale', (
      tester,
    ) async {
      await pumpHomeScreen(
        tester,
        locale: locale,
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
      );
      for (final key in [AppKeys.homeRestoreBackup, AppKeys.homeImportHelp]) {
        final action = find.byKey(key);
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(AppKeys.homeImportHelp));
      await tester.pumpAndSettle();
      expect(find.textContaining('dart run ezp pack'), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.libraryResultClose));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
    testWidgets('batch results scroll at large text in $locale', (
      tester,
    ) async {
      packageService = PackageService(
        paths: DirectoryAppPaths(tmp),
        database: appDb,
        fileDialog: SelectedFilesDialog([
          File('first.txt'),
          File('second.pdf'),
        ]),
      );
      await pumpHomeScreen(
        tester,
        locale: locale,
        surface: compactPhoneSize,
        textScale: maxSupportedTextScale,
      );
      await tester.tap(find.byKey(AppKeys.homeImportButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('first.txt'), findsOneWidget);
      expect(find.textContaining('second.pdf'), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.homeCloseImportResults));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  testWidgets('Library renders clean bookshelf cards without button clutter', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await bookRepo.insertBook(
        Book(
          id: 1,
          contentHash: 'net_101',
          sourceName: 'net_101',
          name: 'Computer Networks',
          totalQuestions: 50,
          totalNodes: 5,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    await pumpHomeScreen(tester);

    expectLibraryCount(tester, 1);
    expect(find.text('Question Banks'), findsNothing);
    expect(find.text('Computer Networks'), findsOneWidget);
    expect(find.text('5 chapters · 50 questions'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(AppKeys.bookCard(1)),
        matching: find.byType(LinearProgressIndicator),
      ),
      findsOneWidget,
    );

    // Verify semantic keys are mounted
    expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);
    expect(find.byKey(AppKeys.bookQuickActions(1)), findsOneWidget);

    // Verify title text permits multi-line display (typography-first)
    final titleText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(AppKeys.bookCard(1)),
        matching: find.text('Computer Networks'),
      ),
    );
    expect(titleText.maxLines, 2);

    // Verify legacy button clutter is GONE from card face:
    // No filled or outlined button bars inside the card!
    expect(find.widgetWithText(FilledButton, 'Practice'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Test'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Preview'), findsNothing);

    // More options trigger is present
    expect(find.byTooltip('Quick Actions'), findsOneWidget);
  });

  testWidgets(
    'Each book card displays its own compact progress without a hero card',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'os_201',
            sourceName: 'os_201',
            name: 'Operating Systems',
            totalQuestions: 60,
            totalNodes: 6,
            createdAt: now,
            updatedAt: now,
          ),
        );

        await sessionRepo.saveSession(
          StudySession(
            bookId: 1,
            mode: 'Practice',
            currentIndex: 14,
            totalQuestions: 60,
            startTime: now - 3600000,
            lastActiveTime: now,
            isActive: true,
          ),
        );
      });

      await pumpHomeScreen(tester);

      // No separate Continue Learning hero card; progress lives on each card.
      expect(find.text('CONTINUE LEARNING'), findsNothing);
      expect(find.byKey(AppKeys.bookCard(1)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(AppKeys.bookCard(1)),
          matching: find.byType(LinearProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.text('Not started'), findsOneWidget);
    },
  );

  testWidgets(
    'Quick Actions bottom sheet opens on more_vert tap with all options',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'db_301',
            sourceName: 'db_301',
            name: 'Database Principles',
            totalQuestions: 40,
            totalNodes: 4,
            createdAt: now,
            updatedAt: now,
          ),
        );
      });

      await pumpHomeScreen(tester);

      // Tap quick actions trigger using AppKeys
      await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
      await tester.pumpAndSettle();

      // Bottom sheet is displayed with structured list tiles mounted with AppKeys
      expect(find.byKey(AppKeys.sheetStartPractice), findsOneWidget);
      expect(find.byKey(AppKeys.sheetPreviewFlashcards), findsOneWidget);
      expect(find.byKey(AppKeys.sheetViewDetails), findsOneWidget);
      expect(find.byKey(AppKeys.sheetDeleteBook), findsOneWidget);
      expect(find.text('Start Practice'), findsOneWidget);
      expect(find.text('Preview Flashcards'), findsOneWidget);
      expect(find.text('View Details & Chapters'), findsOneWidget);
      expect(find.text('Delete Question Bank'), findsOneWidget);
    },
  );

  testWidgets('Search query filters book list and clear restores it', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await tester.runAsync(() async {
      await bookRepo.insertBook(
        Book(
          id: 1,
          contentHash: 'algo',
          sourceName: 'algo',
          name: 'Algorithms',
          totalQuestions: 30,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await bookRepo.insertBook(
        Book(
          id: 2,
          contentHash: 'math',
          sourceName: 'math',
          name: 'Discrete Math',
          totalQuestions: 25,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    await pumpHomeScreen(tester);

    expect(find.text('Algorithms'), findsOneWidget);
    expect(find.text('Discrete Math'), findsOneWidget);
    expectLibraryCount(tester, 2);

    // Tap search icon via AppKeys
    expect(find.byKey(AppKeys.homeSearchButton), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.homeSearchButton));
    await tester.pumpAndSettle();

    final field = find.byKey(AppKeys.homeSearchField);
    final clear = find.byKey(AppKeys.homeClearSearchButton);
    expect(field, findsOneWidget);
    expect(clear, findsNothing);

    await tester.enterText(field, 'Math');
    await tester.pumpAndSettle();
    expect(find.text('Discrete Math'), findsOneWidget);
    expect(find.text('Algorithms'), findsNothing);
    expect(count, findsNothing);
    expect(find.text('Question Banks'), findsNothing);
    expect(clear, findsOneWidget);
    expect(tester.getSize(clear).shortestSide, greaterThanOrEqualTo(48));

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(clear, findsNothing);
    expect(field, findsOneWidget);
    expect(find.text('Algorithms'), findsOneWidget);
    expect(count, findsNothing);

    await tester.enterText(field, 'Math');
    await tester.pumpAndSettle();
    expect(find.text('Algorithms'), findsNothing);
    await tester.tap(find.byKey(AppKeys.homeCloseSearchButton));
    await tester.pumpAndSettle();
    expect(find.text('Discrete Math'), findsOneWidget);
    expect(find.text('Algorithms'), findsOneWidget);
    expectLibraryCount(tester, 2);
  });

  testWidgets(
    'Book card shows recency and answered accuracy without due badge',
    (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'bio_101',
            sourceName: 'bio_101',
            name: 'Biology',
            totalQuestions: 4,
            totalNodes: 1,
            createdAt: now,
            updatedAt: now,
          ),
        );
        await QuestionRepository(appDb).insertQuestions([
          for (var id = 1; id <= 4; id++)
            Question(id: id, bookId: 1, content: 'Q$id', answer: const ['A']),
        ]);
        for (final (id, correct) in [(1, true), (2, true), (3, false)]) {
          await userAnswerRepo.saveUserAnswer(
            1,
            id,
            UserAnswer(
              responses: const ['A'],
              isCorrect: correct,
              answeredAt: now,
            ),
          );
        }
      });

      await pumpHomeScreen(tester);

      expect(find.text('1 chapter · 4 questions · Just now'), findsOneWidget);
      expect(find.text('3/4 answered · 67% correct'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.descendant(
          of: find.byKey(AppKeys.bookCard(1)),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      expect(bar.value, 0.75);
    },
  );

  testWidgets('flashcards count towards progress without diluting accuracy', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final id in [1, 2]) {
        await bookRepo.insertBook(
          Book(
            id: id,
            contentHash: 'book$id',
            sourceName: 'book$id',
            totalQuestions: id,
            createdAt: 1,
            updatedAt: 1,
          ),
        );
        await QuestionRepository(appDb).insertQuestion(
          flashcardQuestion.copyWith(bookId: id, id: id, nodeId: ''),
        );
        await userAnswerRepo.saveUserAnswer(
          id,
          id,
          const UserAnswer(answeredAt: 0),
        );
      }
      await QuestionRepository(appDb).insertQuestion(
        multiSelectQuestion.copyWith(bookId: 2, id: 3, nodeId: ''),
      );
      await userAnswerRepo.saveUserAnswer(
        2,
        3,
        const UserAnswer(responses: ['A', 'C'], isCorrect: true, answeredAt: 0),
      );
    });
    await pumpHomeScreen(tester);
    expect(find.text('1/1 studied'), findsOneWidget);
    expect(find.text('2/2 studied · 1/1 correct (100%)'), findsOneWidget);
  });

  group('library lays out at large text on a compact phone (ADR-0010)', () {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final variant = '${locale.languageCode} @ ${maxSupportedTextScale}x';

      testWidgets('empty library ($variant)', (tester) async {
        await pumpHomeScreen(
          tester,
          textScale: maxSupportedTextScale,
          locale: locale,
          surface: compactPhoneSize,
        );
        expectLibraryCount(tester, 0);
      });

      testWidgets('bookshelf with a long title ($variant)', (tester) async {
        await tester.runAsync(
          () => bookRepo.insertBook(
            Book(
              id: 1,
              contentHash: 'long',
              sourceName: 'long',
              name:
                  'Advanced Organic Chemistry: Reaction Mechanisms and '
                  'Stereochemistry for Graduate Examinations',
              totalQuestions: 1234,
              createdAt: DateTime.now().millisecondsSinceEpoch,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            ),
          ),
        );
        await pumpHomeScreen(
          tester,
          textScale: maxSupportedTextScale,
          locale: locale,
          surface: compactPhoneSize,
        );
        expectLibraryCount(tester, 1);
        await tester.tap(find.byKey(AppKeys.homeSearchButton));
        await tester.pumpAndSettle();
        final field = find.byKey(AppKeys.homeSearchField);
        await tester.enterText(field, 'Chemistry');
        await tester.pumpAndSettle();
        for (final key in [
          AppKeys.homeCloseSearchButton,
          AppKeys.homeClearSearchButton,
          AppKeys.homeImportButton,
        ]) {
          final button = find.byKey(key);
          expect(button.hitTestable(), findsOneWidget);
          expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        }
      });
    }
  });
}
