import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/collection_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/repositories/study_session_repository.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/ui/screens/main_navigation_screen.dart';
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
    final settingsRepo = SettingsRepository(prefs);

    late Database db;
    await tester.runAsync(() async {
      db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 21,
          onCreate: (db, version) async {
            await AppDatabase.createSchema(db);
          },
        ),
      );
      AppDatabase.setMockInstance(db);
    });

    final bookRepo = BookRepository(AppDatabase.instance);
    final sessionRepo = StudySessionRepository(AppDatabase.instance);
    final collectionRepo = CollectionRepository(AppDatabase.instance);
    final packageService = PackageService();

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settingsRepo),
          ],
          child: MaterialApp(
            home: MainNavigationScreen(
              bookRepository: bookRepo,
              sessionRepository: sessionRepo,
              collectionRepository: collectionRepo,
              packageService: packageService,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
    });

    expect(find.text('Library'), findsNWidgets(2));
    expect(find.text('Records'), findsOneWidget);
    expect(find.text('Collections'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await tester.runAsync(() async {
      await Future.delayed(const Duration(milliseconds: 300));
      await db.close();
    });
  });
}
