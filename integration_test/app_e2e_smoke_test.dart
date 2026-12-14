import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/bootstrap.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      SettingsRepository.keyHapticFeedback: false,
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
        child: GotItApp(settings: settings, services: services),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('import, practice, review, test, and settings journey', (
    tester,
  ) async {
    // 1. Import a bundled demo bank through the production import pipeline.
    final bytes = await rootBundle.load(
      'assets/demo_packages/demo-multiple-choice.ezp',
    );
    final result =
        await PackageService(
          paths: services.paths,
          database: services.database,
          fileDialog: services.fileDialog,
        ).importArchiveBytes(
          bytes.buffer.asUint8List(),
          'demo-multiple-choice.ezp',
        );
    expect(result.status, ImportStatus.success, reason: result.errorMessage);
    final bookId = result.bookId!;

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

    // 4. Review tab offers the mistakes and starred segments.
    await tapAndSettle(tester, find.byKey(AppKeys.navReview));
    expect(find.byKey(AppKeys.reviewSegmentMistakes), findsOneWidget);
    expect(find.byKey(AppKeys.reviewSegmentStarred), findsOneWidget);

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
