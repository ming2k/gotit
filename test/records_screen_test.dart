import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/ui/common/metric_card.dart';
import 'package:gotit/ui/screens/records/records_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late BookRepository bookRepo;
  late StudySessionRepository sessionRepo;

  setUp(() async {
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onCreate: (db, version) async {
          await AppDatabase.createSchema(db);
        },
      ),
    );
    AppDatabase.setMockInstance(db);

    bookRepo = BookRepository(AppDatabase.instance);
    sessionRepo = StudySessionRepository(AppDatabase.instance);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('RecordsScreen displays empty state when no sessions', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.lightTheme,
          home: RecordsScreen(
            sessionRepository: sessionRepo,
            bookRepository: bookRepo,
          ),
        ),
      );
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('No study history yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'RecordsScreen renders metrics without right overflow on narrow screens',
    (tester) async {
      // 320px width (e.g., iPhone SE 1st gen / small viewport)
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.runAsync(() async {
        await bookRepo.insertBook(
          Book(
            id: 1,
            contentHash: 'os_201',
            sourceName: 'os_201',
            name: 'Operating Systems Course Book with Very Long Name',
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

        await sessionRepo.saveSession(
          StudySession(
            bookId: 1,
            mode: 'Test',
            currentIndex: 59,
            totalQuestions: 60,
            startTime: now - 7200000,
            lastActiveTime: now - 3600000,
            isCompleted: true,
            isActive: false,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: AppTheme.lightTheme,
            home: RecordsScreen(
              sessionRepository: sessionRepo,
              bookRepository: bookRepo,
            ),
          ),
        );
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(find.text('Study Records'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('2'), findsOneWidget); // Total sessions count
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MetricCard handles long labels with ellipsis without overflowing',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 80,
              child: MetricCard(
                label: 'Extremely Long Label Text Here',
                value: '999,999,999',
                subtext: 'Very long subtext description',
                icon: Icons.timer_rounded,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(MetricCard), findsOneWidget);
    },
  );
}
