import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/bootstrap.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/practice_scope.dart';
import 'package:gotit/data/models/study_session.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/practice_round_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// End-to-end smoke test of the real app on a device or simulator.
///
/// Uses the platform's real database factory, capabilities, and file dialog,
/// but a throwaway data directory, in-memory preferences, and an in-memory
/// secret store, so it never touches the learner's library or keychain.
///
/// Run with the dev flavor (demo archives are bundled only there):
/// `flutter test integration_test/app_e2e_smoke_test.dart --flavor dev -d DEVICE`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late AppServices services;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keySoundEffects: false,
      SettingsRepository.keyHapticMode: 'off',
      SettingsRepository.keyConfettiEffect: false,
    });
    root = await Directory.systemTemp.createTemp('gotit_e2e_');
    final platform = await createAppServices();
    final paths = DirectoryAppPaths(root);
    services = AppServices(
      paths: paths,
      capabilities: platform.capabilities,
      databaseFactory: platform.databaseFactory,
      secretStore: InMemorySecretStore(),
      database: AppDatabase(
        factory: platform.databaseFactory,
        path: await paths.databaseFile(),
      ),
      fileDialog: platform.fileDialog,
      platformName: platform.platformName,
    );
  });

  tearDown(() async {
    await services.database.close();
    if (root.existsSync()) await root.delete(recursive: true);
  });

  Future<void> launch(WidgetTester tester) async {
    final settings = SettingsRepository(
      await SharedPreferences.getInstance(),
      services.secretStore,
    );
    final initialRound = await PracticeRoundRepository(services.database)
        .mostRecentActive();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppEnvironment>.value(value: const AppEnvironment.prod()),
          Provider<AppServices>.value(value: services),
          Provider<AppDatabase>.value(value: services.database),
          Provider<AppPaths>.value(value: services.paths),
          Provider<AppCapabilities>.value(value: services.capabilities),
          Provider<FileDialogPort>.value(value: services.fileDialog),
          ChangeNotifierProvider.value(value: settings),
        ],
        child: GotItApp(
          settings: settings,
          services: services,
          initialRound: initialRound,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<int> importDemo([String file = 'demo-multiple-choice.ezp']) async {
    final bytes = await rootBundle.load('assets/demo_packages/$file');
    final result = await PackageService(
      paths: services.paths,
      database: services.database,
      fileDialog: services.fileDialog,
    ).importArchiveBytes(bytes.buffer.asUint8List(), file);
    expect(result.status, ImportStatus.success, reason: result.errorMessage);
    return result.bookId!;
  }

  testWidgets('native recovery protects the last library and its images', (
    tester,
  ) async {
    final id = await importDemo('demo-comprehensive.ezp');
    final backup = await BackupService.create(
      paths: services.paths,
      database: services.database,
    );
    final db = await services.database.database;
    final hash = (await db.query('books')).single['contentHash'];
    final image = '$hash/images/geometry_diagram.png';
    await services.database.close();

    // Only the fixture roots are swapped. Simulate an incomplete restore
    // with no journal marker and a truncated live database.
    final live = File(backup.databasePath);
    final saved = await live.rename('${live.path}.pre-restore');
    final savedAssets = await backup.packagesRoot.rename(
      '${backup.packagesRoot.path}.pre-restore',
    );
    final rows = await saved.readAsBytes();
    final picture = await File('${savedAssets.path}/$image').readAsBytes();
    expect(picture, isNotEmpty);
    await live.create();
    await expectLater(
      backup.recoverInterruptedRestore(),
      throwsA(
        isA<BackupException>().having(
          (error) => error.kind,
          'kind',
          BackupFailure.recoveryRequired,
        ),
      ),
    );
    expect(await saved.readAsBytes(), rows);
    expect(await File('${savedAssets.path}/$image').readAsBytes(), picture);
    expect(await live.length(), 0);

    // With the live root absent, the verified recovery pair is unambiguous.
    await live.delete();
    await backup.recoverInterruptedRestore();
    await backup.recoverInterruptedRestore();
    final restored = await services.database.database;
    expect((await restored.query('books')).single['id'], id);
    expect(
      await File('${backup.packagesRoot.path}/$image').readAsBytes(),
      picture,
    );
  });

  testWidgets('upgrades a v4 library on the native SQLite driver', (
    tester,
  ) async {
    final bookId = await importDemo();
    final db = await services.database.database;
    final questionId =
        (await db.query('questions', columns: ['id'], limit: 1)).single['id']
            as int;
    // Only this test's temporary database is converted into a v4 fixture.
    await db.transaction((txn) async {
      await txn.execute('DROP TABLE practice_round_items');
      await txn.execute('DROP TABLE answer_attempts');
      await txn.execute('DROP TABLE practice_rounds');
      await txn.insert('user_answers', {
        'bookId': bookId,
        'questionId': questionId,
        'answeredAt': 42,
        'isCorrect': 0,
        'response': '["A"]',
      });
      await txn.insert(
        'study_sessions',
        StudySession(
          bookId: bookId,
          mode: 'Practice',
          startTime: 40,
          lastActiveTime: 43,
          currentIndex: 1,
          totalQuestions: (await txn.query(
            'questions',
            columns: ['id'],
          )).length,
        ).toMap(),
      );
      await txn.execute('PRAGMA user_version = 4');
    });
    await services.database.close();
    final upgraded = await services.database.database;
    expect(await upgraded.getVersion(), AppDatabase.schemaVersion);
    expect(
      (await upgraded.query('answer_attempts')).single,
      containsPair('response', '["A"]'),
    );
    expect((await upgraded.query('user_answers')).single['answeredAt'], 42);
    expect(
      (await ReviewRepository(services.database).getCounts())[bookId]!.mistakes,
      1,
    );
    final migrated = await PracticeRoundRepository(services.database)
        .mostRecentActive();
    expect(migrated!.isLegacy, isTrue);
    expect(migrated.number, 1);
    expect(migrated.currentIndex, 1);
    expect(migrated.progress.studiedCount, 1);
    expect(await File('${upgraded.path}.pre-v5').exists(), isFalse);
  });

  testWidgets(
    'native single-bank restore keeps the other bank and its bookmark',
    (tester) async {
      final bookId = await importDemo();
      final rounds = PracticeRoundRepository(services.database);
      final initial = (await rounds.open(bookId, const BookScope()))!;
      await rounds.savePosition(initial.round.id, 1);
      final review = ReviewRepository(services.database);
      await review.setStarred(bookId, initial.questionIds.first, true);
      final service = await BackupService.create(
        paths: services.paths,
        database: services.database,
      );
      final archive = File('${root.path}/bank.gotitbackup');
      final exported = await service.exportTo(archive, bookId: bookId);
      expect(exported.manifest.isSingleBank, isTrue);
      final db = await services.database.database;
      final other = await db.insert('books', {
        'contentHash': 'untouched',
        'sourceName': 'other.ezp',
        'createdAt': 1,
        'updatedAt': 1,
      });
      await rounds.clearBookRecords(bookId);
      await service.restoreFrom(
        archive,
        confirmBank: (name, exists) async {
          expect(exists, isTrue);
          return true;
        },
      );
      final live = await services.database.database;
      expect(
        (await live.query(
          'books',
          where: 'id = ?',
          whereArgs: [other],
        )).single['contentHash'],
        'untouched',
      );
      final resumed = (await rounds.mostRecentActive())!;
      expect(resumed.currentIndex, 1);
      expect(resumed.number, 1);
      expect(
        (await review.getStarredIds(resumed.bookId)).single,
        (await rounds.read(resumed.id)).questionIds.first,
      );
    },
  );

  testWidgets('import, practice, review, test, and settings journey', (
    tester,
  ) async {
    final bookId = await importDemo();

    await launch(tester);

    // 2. Library lists the bank; tapping it starts practice.
    expect(find.byKey(AppKeys.mainNavigationBar), findsOneWidget);
    await tapAndSettle(tester, find.byKey(AppKeys.bookCard(bookId)));
    expect(find.textContaining('1 / '), findsOneWidget);

    // 3. Answer the first question (any choice) and leave practice.
    await tapAndSettle(tester, find.byKey(AppKeys.quizChoiceCard('A')));
    expect(find.byKey(AppKeys.practiceNextButton), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4. Open the bank's review actions.
    await tapAndSettle(tester, find.byKey(AppKeys.bookQuickActions(bookId)));
    expect(find.byKey(AppKeys.sheetStartMistakes), findsOneWidget);
    expect(find.byKey(AppKeys.sheetStartStarred), findsOneWidget);
    await tapAndSettle(tester, find.byKey(AppKeys.sheetClose));

    // Live starred practice keeps answered items, prunes removed untouched
    // items and appends new stars across a database reopen while leaving the
    // whole-bank answer intact.
    final rounds = PracticeRoundRepository(services.database);
    final original = await rounds.mostRecentActive();
    final ids = (await rounds.read(original!.id)).questionIds.take(3).toList();
    final review = ReviewRepository(services.database);
    for (final id in ids.take(2)) {
      await review.setStarred(bookId, id, true);
    }
    final starred = await rounds.open(
      bookId,
      const ReviewScope(ReviewSet.starred),
    );
    await rounds.submit(
      starred!.round.id,
      UserAnswer(
        bookId: bookId,
        questionId: ids[0],
        responses: const ['B'],
        isCorrect: false,
        answeredAt: 1,
      ),
    );
    await rounds.savePosition(starred.round.id, 1);
    await review.setStarred(bookId, ids[0], false);
    await review.setStarred(bookId, ids[1], false);
    await review.setStarred(bookId, ids[2], true);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await services.database.close();
    await launch(tester);
    expect(find.textContaining('2 / 2'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect((await rounds.read(starred.round.id)).questionIds, [ids[0], ids[2]]);
    expect((await rounds.read(original.id)).answers[ids.first]!.responses, [
      'A',
    ]);

    // 5. Test tab starts a test on the imported bank and submits it.
    await tapAndSettle(tester, find.byKey(AppKeys.navTest));
    await tapAndSettle(tester, find.byKey(AppKeys.testHubStartButton));
    await tapAndSettle(tester, find.byKey(AppKeys.quizChoiceCard('A')));
    await tapAndSettle(tester, find.byKey(AppKeys.testSubmitTopButton));
    if (find.byKey(AppKeys.dialogConfirmButton).evaluate().isNotEmpty) {
      await tapAndSettle(tester, find.byKey(AppKeys.dialogConfirmButton));
    }
    expect(find.byKey(AppKeys.testFinishButton), findsOneWidget);
    await tapAndSettle(tester, find.byKey(AppKeys.testFinishButton));

    // 6. Settings hub opens every second-level page.
    await tapAndSettle(tester, find.byKey(AppKeys.navSettings));
    for (final tile in [
      AppKeys.settingsTileAppearance,
      AppKeys.settingsTilePractice,
      AppKeys.settingsTileAiTutor,
      AppKeys.settingsTileData,
    ]) {
      await tapAndSettle(tester, find.byKey(tile));
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    // 7. Back to the library with the bank still present.
    await tapAndSettle(tester, find.byKey(AppKeys.navLibrary));
    expect(find.byKey(AppKeys.bookCard(bookId)), findsOneWidget);
  });
}
