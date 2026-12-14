import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/question_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/file_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Preferences that keep widget tests quiet and deterministic: no audio, no
/// haptics, no confetti. Override individual keys per test.
const Map<String, Object> quietPreferences = {
  SettingsRepository.keySoundEffects: false,
  SettingsRepository.keyHapticFeedback: false,
  SettingsRepository.keyConfettiEffect: false,
};

/// A real in-memory SQLite database plus the providers screens read, for
/// screen-level widget tests. Call [setUp] in `setUp` and [tearDown] in
/// `tearDown`; `useFfiSqlite` must already be registered with `setUpAll`.
final class AppHarness {
  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late SettingsRepository settings;

  Future<void> setUp({Map<String, Object> preferences = const {}}) async {
    SharedPreferences.setMockInitialValues({
      ...quietPreferences,
      ...preferences,
    });
    settings = SettingsRepository(
      await SharedPreferences.getInstance(),
      InMemorySecretStore(),
    );
    tmp = Directory.systemTemp.createTempSync('gotit_harness_');
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: AppDatabase.configureConnection,
        onCreate: (db, version) => AppDatabase.createSchema(db),
      ),
    );
    appDb = AppDatabase.attach(db);
  }

  Future<void> tearDown() async {
    await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  }

  /// Book 1 ("Chemistry") with chapter `n1` and two single-answer questions
  /// whose correct choice is `A`.
  Future<void> seedChemistryBook() async {
    await BookRepository(appDb).insertBook(
      const Book(
        id: 1,
        contentHash: 'chem',
        sourceName: 'chem.ezp',
        name: 'Chemistry',
        totalQuestions: 2,
        totalNodes: 1,
        createdAt: 0,
        updatedAt: 0,
      ),
    );
    await db.insert('nodes', {
      'id': 'n1',
      'bookId': 1,
      'title': 'Atoms',
      'sortOrder': 0,
      'depth': 0,
    });
    await QuestionRepository(appDb).insertQuestions([
      for (final id in [1, 2])
        Question(
          id: id,
          bookId: 1,
          nodeId: 'n1',
          sortOrder: id,
          content: 'Chem Q$id',
          answer: const ['A'],
          choices: const [
            QuestionChoice(key: 'A', content: 'Right'),
            QuestionChoice(key: 'B', content: 'Wrong'),
          ],
        ),
    ]);
  }

  /// Pumps [home] with every provider screens expect and lets real SQLite I/O
  /// settle.
  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    double textScale = 1.0,
    bool disableAnimations = false,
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
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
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
            locale: locale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: disableAnimations,
              ),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  /// Taps [finder] with real async so the SQLite writes it triggers complete.
  ///
  /// With [settle] false only one frame is pumped afterwards, so short-lived
  /// effects (confetti, snackbars) can be observed before they finish; call
  /// [drain] before the test ends.
  Future<void> tapWithIo(
    WidgetTester tester,
    Finder finder, {
    bool settle = true,
  }) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  /// Fires pending timers (such as auto-advance) and unmounts the tree, which
  /// disposes open-ended animations (confetti particles never "settle").
  Future<void> drain(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}
