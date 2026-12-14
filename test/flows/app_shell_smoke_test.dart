import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/review_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:gotit/ui/screens/main_navigation_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('MainNavigationScreen smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settingsRepo = SettingsRepository(prefs, InMemorySecretStore());

    late Database db;
    late AppDatabase appDb;
    final tmp = Directory.systemTemp.createTempSync('gotit_widget_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });
    await tester.runAsync(() async {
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
    });

    final bookRepo = BookRepository(appDb);
    final sessionRepo = StudySessionRepository(appDb);
    final reviewRepo = ReviewRepository(appDb);
    final packageService = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settingsRepo),
            Provider<AppDatabase>.value(value: appDb),
            Provider<AppPaths>.value(value: DirectoryAppPaths(tmp)),
            Provider<FileDialogPort>.value(
              value: PlatformFileDialog(useNativeDialogs: false),
            ),
          ],
          child: MaterialApp(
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
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsNWidgets(2));
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Records'), findsNothing);
    expect(find.text('Collections'), findsNothing);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Load 7 Built-in Demo Banks'), findsNothing);
    expect(find.byKey(AppKeys.homeSeedDemoButton), findsNothing);
    expect(find.byKey(AppKeys.homeImportFromFileButton), findsOneWidget);
    expect(find.text('Import from File (.ezp)'), findsOneWidget);

    // Bottom navigation stays compact, low-profile, and capsule-free:
    // the selected destination is conveyed by its solid icon and theme color,
    // without any capsule pill indicator or switch highlight.
    expect(tester.getSize(find.byType(NavigationBar)).height, 50);
    final navBarRect = tester.getRect(find.byType(NavigationBar));
    final iconRect = tester.getRect(find.byIcon(Icons.book_rounded));
    final labelRect = tester.getRect(find.text('Library').last);
    // Reasonable top gap from icon to up edge
    expect(iconRect.top - navBarRect.top, lessThanOrEqualTo(7.0));
    // Compact spacing between icon and label below (tightened down to 3.0px)
    expect(labelRect.top - iconRect.bottom, lessThanOrEqualTo(3.0));
    final navContext = tester.element(find.byType(NavigationBar));
    final navTheme = Theme.of(navContext).navigationBarTheme;
    expect(navTheme.indicatorColor, Colors.transparent);
    expect(navTheme.overlayColor?.resolve({}), Colors.transparent);

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    // Verify Settings hub is displayed
    expect(find.byKey(AppKeys.settingsTileAppearance), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);

    // Drill down to Appearance (secondary settings screen)
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    // Secondary screen is open, AND bottom navigation bar remains anchored!
    expect(find.text('THEME'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    // Switch to Library tab while inside Appearance subpage. Revealing the tab
    // refreshes it from the database, so let real I/O complete.
    await tester.runAsync(() async {
      await tester.tap(find.text('Library').last);
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.settingsTileAppearance), findsNothing);

    // Switch back to Settings tab: state in subpage is preserved!
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('THEME'), findsOneWidget);

    // Re-tapping active Settings tab pops to root of Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('THEME'), findsNothing);
    expect(find.byKey(AppKeys.settingsTileAppearance), findsOneWidget);

    // Open Appearance again and verify back button pops to root
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    expect(find.text('THEME'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.settingsTileAppearance), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
      await db.close();
    });
  });

  testWidgets(
    'System back button navigates within tab before switching to root tab',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final settingsRepo = SettingsRepository(prefs, InMemorySecretStore());

      late Database db;
      late AppDatabase appDb;
      final tmp = Directory.systemTemp.createTempSync('gotit_widget_');
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });
      await tester.runAsync(() async {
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
      });

      final bookRepo = BookRepository(appDb);
      final sessionRepo = StudySessionRepository(appDb);
      final reviewRepo = ReviewRepository(appDb);
      final packageService = PackageService(
        paths: DirectoryAppPaths(tmp),
        database: appDb,
      );

      await tester.runAsync(() async {
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: settingsRepo),
              Provider<AppDatabase>.value(value: appDb),
              Provider<AppPaths>.value(value: DirectoryAppPaths(tmp)),
              Provider<FileDialogPort>.value(
                value: PlatformFileDialog(useNativeDialogs: false),
              ),
            ],
            child: MaterialApp(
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
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      // Navigate to Settings tab
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();

      // Drill down to Appearance
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(find.text('THEME'), findsOneWidget);

      // First back action pops within Settings tab back to hub
      final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
      await widgetsAppState.didPopRoute();
      await tester.pumpAndSettle();
      expect(find.text('THEME'), findsNothing);
      expect(find.byKey(AppKeys.settingsTileAppearance), findsOneWidget);

      // Second back action switches to the initial tab (Library)
      await widgetsAppState.didPopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.settingsTileAppearance), findsNothing);
      expect(find.text('Library'), findsWidgets);

      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 300));
        await db.close();
      });
    },
  );
}
