import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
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

import '../support/selected_files_dialog.dart';
import '../support/sqlite.dart';
import '../support/test_app.dart';

void main() {
  setUpAll(useFfiSqlite);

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
    await tester.runAsync(() async {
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
          home: HomeScreen(
            bookRepository: bookRepo,
            sessionRepository: sessionRepo,
            packageService: packageService,
            userAnswerRepository: userAnswerRepo,
          ),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  for (final locale in AppLocalizations.supportedLocales) {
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

    // Verify clean bookshelf header
    expect(find.text('Question Banks'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // counter badge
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

    // Tap search icon via AppKeys
    expect(find.byKey(AppKeys.homeSearchButton), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.homeSearchButton));
    await tester.pumpAndSettle();

    // Enter query via AppKeys
    expect(find.byKey(AppKeys.homeSearchField), findsOneWidget);
    await tester.runAsync(() async {
      await tester.enterText(find.byKey(AppKeys.homeSearchField), 'Math');
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Discrete Math'), findsOneWidget);
    expect(find.text('Algorithms'), findsNothing);

    // Close search via AppKeys
    expect(find.byKey(AppKeys.homeCloseSearchButton), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(AppKeys.homeCloseSearchButton));
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Discrete Math'), findsOneWidget);
    expect(find.text('Algorithms'), findsOneWidget);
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
      });
    }
  });
}
