import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/core/state/library_state.dart';
import 'package:provider/provider.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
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
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/app_harness.dart' show quietPreferences;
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
  late UserAnswerRepository userAnswerRepo;
  late PackageService packageService;
  late SettingsRepository settings;
  late PracticeRoundRepository rounds;
  late ReviewRepository reviews;

  setUp(() async {
    SharedPreferences.setMockInitialValues(quietPreferences);
    settings = SettingsRepository(
      await SharedPreferences.getInstance(),
      InMemorySecretStore(),
    );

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
    rounds = PracticeRoundRepository(appDb);
    reviews = ReviewRepository(appDb);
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
    Listenable? refreshSignal,
  }) async {
    if (surface != null) {
      tester.view
        ..physicalSize = surface
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          Provider<AppDatabase>.value(value: appDb),
          Provider<AppCapabilities>.value(value: AppCapabilities.mobile),
          Provider<AppPaths>.value(value: DirectoryAppPaths(tmp)),
          Provider<FileDialogPort>.value(
            value: PlatformFileDialog(useNativeDialogs: false),
          ),
        ],
        child: MaterialApp(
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
              packageService: packageService,
              userAnswerRepository: userAnswerRepo,
              refreshSignal: refreshSignal,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> seedBank(int id) async {
    await bookRepo.insertBook(
      Book(
        id: id,
        name: 'Bank $id',
        sourceName: 'bank$id.ezp',
        contentHash: 'bank$id',
        totalQuestions: 2,
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    await QuestionRepository(appDb).insertQuestions([
      for (final q in [1, 2])
        multiSelectQuestion.copyWith(
          id: id * 10 + q,
          bookId: id,
          nodeId: '',
          content: 'Bank $id question $q',
        ),
    ]);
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
    final card = find.byKey(AppKeys.bookCard(1));
    expect(
      find.descendant(of: card, matching: find.byType(LinearProgressIndicator)),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.byType(Divider)),
      findsNothing,
    );
    expect(tester.getSize(card).height, lessThan(100));
    expect(find.text('Start'), findsNothing);
    expect(find.text('Entire Question Bank'), findsNothing);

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
    'A migrated bookmark resumes as round one without migration chrome',
    (tester) async {
      await tester.runAsync(() async {
        await seedBank(1);
        final paper = (await rounds.open(1, const BookScope()))!;
        await rounds.savePosition(paper.round.id, 1);
        await db.update(
          'practice_rounds',
          {'number': 0},
          where: 'id = ?',
          whereArgs: [paper.round.id],
        );
      });
      await pumpHomeScreen(tester);
      final card = find.byKey(AppKeys.bookCard(1));
      expect(tester.getSize(card).height, lessThan(100));
      expect(find.textContaining('Before upgrade'), findsNothing);
      expect(find.textContaining('Just now'), findsNothing);
      expect(find.text('Continue'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
      await tester.pumpAndSettle();
      expect(find.text('Entire Question Bank · Round 1'), findsOneWidget);
      expect(find.textContaining('Before upgrade'), findsNothing);
      await tester.tap(find.byKey(AppKeys.sheetClose));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(card);
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Entire Question Bank · Round 1'), findsNothing);
      expect((await tester.runAsync(() => rounds.list()))!.length, 1);
    },
  );

  testWidgets(
    'Quick actions offer practice, preview and details without deletion',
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
      expect(find.text('Preview'), findsNothing);
      expect(find.byTooltip('Preview Entire Question Bank'), findsOneWidget);
      expect(find.byTooltip('Preview Mistakes'), findsOneWidget);
      expect(find.byTooltip('Preview Starred'), findsOneWidget);
      expect(find.text('Mistakes'), findsOneWidget);
      expect(find.text('Starred'), findsOneWidget);
      for (final key in [
        AppKeys.sheetStartMistakes,
        AppKeys.sheetStartStarred,
      ]) {
        final row = tester.widget<RoundTile>(find.byKey(key));
        expect(row.onTap, isNull);
        expect(row.onPreview, isNull);
      }
      expect(find.text('View Details & Chapters'), findsOneWidget);
      expect(find.textContaining('Delete'), findsNothing);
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

    final decoration = tester.widget<TextField>(field).decoration!;
    expect(decoration.focusedBorder?.borderSide, BorderSide.none);
    expect(tester.getSize(field).height, 48);
    expect(
      find.descendant(
        of: field,
        matching: find.byKey(AppKeys.homeCloseSearchButton),
      ),
      findsOneWidget,
    );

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

  testWidgets('review actions use the selected bank after search', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await seedBank(1);
      await seedBank(2);
      await reviews.setStarred(2, 21, true);
      await userAnswerRepo.saveUserAnswer(
        1,
        12,
        const UserAnswer(isCorrect: false, answeredAt: 1),
      );
    });
    await pumpHomeScreen(tester);
    await tester.tap(find.byKey(AppKeys.homeSearchButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(AppKeys.homeSearchField), 'Bank 2');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.bookCard(1)), findsNothing);
    await tester.tap(find.byKey(AppKeys.bookQuickActions(2)));
    await tester.pumpAndSettle();
    expect(
      tester.widget<RoundTile>(find.byKey(AppKeys.sheetStartMistakes)).total,
      0,
    );
    expect(
      tester.widget<RoundTile>(find.byKey(AppKeys.sheetStartStarred)).total,
      1,
    );
  });

  testWidgets(
    'a live review round syncs additions and auto-completes on refresh',
    (tester) async {
      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      late int roundId;
      await tester.runAsync(() async {
        await seedBank(1);
        await QuestionRepository(appDb).insertQuestion(
          multiSelectQuestion.copyWith(
            id: 13,
            bookId: 1,
            nodeId: '',
            sortOrder: 3,
            content: 'Bank 1 question 3',
          ),
        );
        await db.update('books', {'totalQuestions': 3}, where: 'id = 1');
        await rounds.open(1, const BookScope());
        await reviews.setStarred(1, 11, true);
        await reviews.setStarred(1, 12, true);
        final paper = await rounds.open(
          1,
          const ReviewScope(ReviewSet.starred),
        );
        roundId = paper!.round.id;
        await rounds.submit(
          roundId,
          const UserAnswer(
            bookId: 1,
            questionId: 11,
            responses: ['A'],
            isCorrect: false,
            answeredAt: 1,
          ),
        );
      });
      await pumpHomeScreen(tester, refreshSignal: refresh);
      expect(find.text('Starred · Round 1'), findsOneWidget);
      expect(find.text('1 / 2 completed'), findsOneWidget);

      // Starring a new question updates the active review round total on refresh.
      await tester.runAsync(() => reviews.setStarred(1, 13, true));
      refresh.value++;
      await tester.pumpAndSettle();
      expect(find.text('1 / 3 completed'), findsOneWidget);

      await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
      await tester.pumpAndSettle();
      final expanded = tester.widget<RoundTile>(
        find.byKey(AppKeys.sheetStartStarred),
      );
      expect(expanded.onTap, isNotNull);
      expect(expanded.actionLabel, 'Continue');
      expect(expanded.total, 3);
      expect(expanded.progress.studiedCount, 1);

      // Removing all live stars prunes untouched items (12, 13) and auto-completes
      // round 1 with answered item 11, disabling the sheet row immediately.
      await tester.runAsync(() async {
        for (final id in [11, 12, 13]) {
          await reviews.setStarred(1, id, false);
        }
      });
      refresh.value++;
      await tester.pumpAndSettle();
      final completed = tester.widget<RoundTile>(
        find.byKey(AppKeys.sheetStartStarred),
      );
      expect(completed.onTap, isNull);
      expect(completed.onPreview, isNull);
      expect(completed.total, 0);
      final persisted = await tester.runAsync(() => rounds.read(roundId));
      expect(persisted!.round.isCompleted, isTrue);
      expect(persisted.questionIds, [11]);

      // Starring again cleanly offers Round 2.
      final strings = tester
          .element(find.byKey(AppKeys.sheetStartStarred))
          .l10n;
      await tester.runAsync(() => reviews.setStarred(1, 12, true));
      refresh.value++;
      await tester.pumpAndSettle();
      final next = tester.widget<RoundTile>(
        find.byKey(AppKeys.sheetStartStarred),
      );
      expect(next.label, 'Starred · Round 2');
      expect(next.actionLabel, strings.roundNew);
      expect(next.total, 1);
      expect(next.onPreview, isNotNull);
    },
  );

  testWidgets(
    'a repeated review paper survives removing all live stars and refresh',
    (tester) async {
      final refresh = ValueNotifier(0);
      addTearDown(refresh.dispose);
      late int repeatId;
      await tester.runAsync(() async {
        await seedBank(1);
        await reviews.setStarred(1, 11, true);
        await reviews.setStarred(1, 12, true);
        final first = (await rounds.open(
          1,
          const ReviewScope(ReviewSet.starred),
        ))!;
        for (final id in first.questionIds) {
          await rounds.submit(
            first.round.id,
            UserAnswer(
              bookId: 1,
              questionId: id,
              responses: const ['A'],
              isCorrect: false,
              answeredAt: 1,
            ),
          );
        }
        final repeat = (await rounds.open(
          1,
          const ReviewScope(ReviewSet.starred),
          fresh: true,
          parentRoundId: first.round.id,
          questionIds: first.questionIds,
        ))!;
        repeatId = repeat.round.id;
        await rounds.submit(
          repeatId,
          const UserAnswer(
            bookId: 1,
            questionId: 11,
            responses: ['A'],
            isCorrect: false,
            answeredAt: 2,
          ),
        );
        await reviews.setStarred(1, 11, false);
        await reviews.setStarred(1, 12, false);
      });
      await pumpHomeScreen(tester, refreshSignal: refresh);
      expect(find.text('Starred · Round 2'), findsOneWidget);
      expect(find.text('1 / 2 completed'), findsOneWidget);
      await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
      await tester.pumpAndSettle();
      final row = tester.widget<RoundTile>(
        find.byKey(AppKeys.sheetStartStarred),
      );
      expect(row.onTap, isNotNull);
      expect(row.actionLabel, 'Continue');
      expect(row.onPreview, isNull);
      expect(row.total, 2);
      expect(row.progress.studiedCount, 1);
      await tester.tap(find.byKey(AppKeys.sheetClose));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(AppKeys.bookCard(1)));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      final screen = tester.widget<PracticeScreen>(find.byType(PracticeScreen));
      expect(screen.roundId, repeatId);
      expect(screen.scope, const ReviewScope(ReviewSet.starred));
    },
  );

  testWidgets('a completed paper offers the next round without starting it', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await seedBank(1);
      final paper = await rounds.open(1, const BookScope());
      for (final id in paper!.questionIds) {
        await rounds.submit(
          paper.round.id,
          UserAnswer(
            bookId: 1,
            questionId: id,
            responses: const ['A'],
            isCorrect: false,
            answeredAt: 1,
          ),
        );
      }
    });
    await pumpHomeScreen(tester);
    final strings = tester.element(find.byKey(AppKeys.bookCard(1))).l10n;
    final expected = '${strings.wholeBook} · ${strings.roundNumber(2)}';
    expect(find.text(strings.startRoundNumber(2)), findsOneWidget);
    expect(find.text(strings.roundNew), findsNothing);
    await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
    await tester.pumpAndSettle();
    final all = tester.widget<RoundTile>(
      find.byKey(AppKeys.sheetStartPractice),
    );
    expect(all.label, expected);
    expect(all.actionLabel, strings.roundNew);
    final mistakes = tester.widget<RoundTile>(
      find.byKey(AppKeys.sheetStartMistakes),
    );
    expect(mistakes.actionLabel, strings.homeRoundStart);
    expect(find.text('0 / 2 completed'), findsNothing);
    expect(await tester.runAsync(() => rounds.list(active: true)), isEmpty);
  });

  testWidgets('preview offers corrected mistakes and never creates a round', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await seedBank(1);
      for (final correct in [false, true]) {
        await userAnswerRepo.saveUserAnswer(
          1,
          11,
          UserAnswer(
            responses: correct ? const ['A', 'C'] : const ['B'],
            isCorrect: correct,
            answeredAt: 1,
          ),
        );
      }
    });
    await pumpHomeScreen(tester);
    await tester.tap(find.byKey(AppKeys.bookQuickActions(1)));
    await tester.pumpAndSettle();
    final row = tester.widget<RoundTile>(
      find.byKey(AppKeys.sheetStartMistakes),
    );
    expect(row.onTap, isNull);
    expect(row.onPreview, isNotNull);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(AppKeys.sheetPreviewMistakes));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    final screen = tester.widget<PracticeScreen>(find.byType(PracticeScreen));
    expect(screen.mode, StudySessionRepository.modePreview);
    expect(screen.scope, const ReviewScope(ReviewSet.mistakes));
    expect(screen.roundId, isNull);
    expect(find.textContaining('Bank 1 question 1'), findsWidgets);
    expect(await tester.runAsync(() => rounds.list()), isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.sheetViewDetails), findsOneWidget);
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

      testWidgets('round drawer actions remain reachable ($variant)', (
        tester,
      ) async {
        await tester.runAsync(() async {
          await seedBank(1);
          await reviews.setStarred(1, 11, true);
          await rounds.open(1, const ReviewScope(ReviewSet.starred));
        });
        await pumpHomeScreen(
          tester,
          textScale: maxSupportedTextScale,
          locale: locale,
          surface: compactPhoneSize,
        );
        final more = find.byKey(AppKeys.bookQuickActions(1));
        await tester.ensureVisible(more);
        await tester.pumpAndSettle();
        await tester.tap(more);
        await tester.pumpAndSettle();
        for (final key in [
          AppKeys.sheetClose,
          AppKeys.sheetPreviewFlashcards,
          AppKeys.sheetPreviewMistakes,
          AppKeys.sheetPreviewStarred,
          AppKeys.sheetViewDetails,
          AppKeys.sheetExportBank,
        ]) {
          final control = find.byKey(key);
          await tester.ensureVisible(control);
          await tester.pumpAndSettle();
          expect(control.hitTestable(), findsOneWidget);
          expect(
            tester.getSize(control).shortestSide,
            greaterThanOrEqualTo(48),
          );
        }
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
        expect(field.hitTestable(), findsOneWidget);
        final searchHeight = tester.getSize(field).height;
        await tester.enterText(field, 'Chemistry');
        await tester.pumpAndSettle();
        expect(tester.getSize(field).height, searchHeight);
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
