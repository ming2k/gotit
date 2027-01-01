import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/errors/crash_reporter.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/core/state/library_state.dart';
import 'package:provider/provider.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/data/models/book.dart';
import 'package:gotit/data/repositories/book_repository.dart';
import 'package:gotit/data/repositories/user_answer_repository.dart';
import 'package:gotit/dev/dev_demo_seeder.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:gotit/domain/services/book_importer.dart';
import 'package:gotit/domain/services/package_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/ui/screens/home/home_screen.dart';
import 'package:gotit/ui/screens/startup_failure_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/sqlite.dart';
import '../support/test_app.dart';

Uint8List _buildDemoArchive(String title) {
  final data = jsonEncode({
    'format': 'ezp',
    'version': 2,
    'name': title,
    'nodes': [
      {
        'title': 'Unit 1',
        'questions': [
          {
            'type': 'multiple_choice',
            'content': 'Sample question for $title',
            'choices': [
              {'key': 'A', 'content': 'Choice A'},
              {'key': 'B', 'content': 'Choice B'},
            ],
            'answer': 'A',
          },
        ],
      },
    ],
  });
  final archive = Archive()
    ..addFile(
      ArchiveFile('data.json', utf8.encode(data).length, utf8.encode(data)),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _FakeAssetBundle extends CachingAssetBundle {
  final Map<String, Uint8List> assets;
  final Set<String> failingKeys;

  _FakeAssetBundle(this.assets, {this.failingKeys = const {}});

  @override
  Future<ByteData> load(String key) async {
    if (failingKeys.contains(key)) {
      throw FlutterError('Missing asset: $key');
    }
    final bytes = assets[key];
    if (bytes == null) {
      throw FlutterError('Asset not found: $key');
    }
    return ByteData.sublistView(bytes);
  }
}

class _RecordingCrashReporter implements CrashReporter {
  final List<({Object error, String? operation})> errors = [];

  @override
  Future<void> initialize() async {}

  @override
  void recordError(
    Object error,
    StackTrace? stack, {
    String? operation,
    bool fatal = false,
  }) {
    errors.add((error: error, operation: operation));
  }

  @override
  Future<void> recordBreadcrumb(String message) async {}

  @override
  Future<File?> diagnosticsFile() async => null;

  @override
  Future<void> dispose() async {}
}

class _SpyDemoSeeder implements DemoSeedPort {
  int manualCalls = 0;

  @override
  Future<void> seedOnFirstLaunch(CrashReporter reporter) async {}

  @override
  Future<int> seedDemoPackages({DemoSeedProgressCallback? onProgress}) async {
    manualCalls++;
    onProgress?.call(ImportPhase.saving, 0.5);
    onProgress?.call(ImportPhase.complete, 1.0);
    return 7;
  }
}

void main() {
  setUpAll(useFfiSqlite);

  late Database db;
  late AppDatabase appDb;
  late Directory tmp;
  late BookRepository bookRepo;
  late UserAnswerRepository userAnswerRepo;
  late PackageService packageService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('gotit_env_test_');
    db = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppDatabase.schemaVersion,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON;'),
        onCreate: (db, version) async => AppDatabase.createSchema(db),
      ),
    );
    appDb = AppDatabase.attach(db);
    bookRepo = BookRepository(appDb);
    userAnswerRepo = UserAnswerRepository(appDb);
    packageService = PackageService(
      paths: DirectoryAppPaths(tmp),
      database: appDb,
      importer: BookImporter(appDb),
      bookRepository: bookRepo,
      rootDirectory: tmp,
    );
  });

  tearDown(() async {
    await db.close();
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('AppEnvironment isolation', () {
    test('prod environment is strictly pure', () {
      const env = AppEnvironment.prod();
      expect(env.isProd, isTrue);
      expect(env.isDev, isFalse);
      expect(env.appTitle, 'GotIt');
      expect(env.exposeErrorDetails, isFalse);
      expect(env.demoSeederFactory, isNull);
      expect(env.practiceTutorFactory, isNull);
      expect(env.supportsDemoData, isFalse);
      expect(env.developmentDsn, isEmpty);
    });

    test(
      'prod writes diagnostics locally even with a build-time DSN',
      () async {
        const env = AppEnvironment.prod();
        final root = await Directory.systemTemp.createTemp(
          'gotit_diagnostics_',
        );
        addTearDown(() => root.delete(recursive: true));
        final reporter = await createCrashReporter(
          const CrashContext(
            appVersion: 'test',
            buildNumber: '1',
            schemaVersion: AppDatabase.schemaVersion,
            platform: 'test',
          ),
          paths: DirectoryAppPaths(root),
          developmentDsn: env.developmentDsn,
        );
        addTearDown(reporter.dispose);
        expect(reporter, isA<LocalCrashReporter>());
        reporter.recordError(StateError('offline'), null);
        final log = await reporter.diagnosticsFile();
        expect(await log!.readAsString(), contains('offline'));
      },
    );

    test('dev environment exposes seeder and development settings', () {
      final seeder = _SpyDemoSeeder();
      final env = AppEnvironment.dev(demoSeederFactory: (_) => seeder);
      expect(env.isDev, isTrue);
      expect(env.isProd, isFalse);
      expect(env.appTitle, 'GotIt Dev');
      expect(env.exposeErrorDetails, isTrue);
      expect(env.supportsDemoData, isTrue);
      expect(env.developmentDsn, isEmpty);
    });

    test('prod entrypoint and production modules do not import dev code', () {
      expect(File('lib/main.dart').existsSync(), isFalse);
      expect(File('lib/main_prod.dart').existsSync(), isTrue);
      expect(File('lib/main_dev.dart').existsSync(), isTrue);

      final prodFiles = [
        'lib/main_prod.dart',
        'lib/bootstrap.dart',
        'lib/domain/services/package_service.dart',
        'lib/ui/screens/home/home_screen.dart',
        'lib/ui/screens/settings/data_settings_screen.dart',
      ];
      for (final path in prodFiles) {
        final content = File(path).readAsStringSync();
        expect(content, isNot(contains('dev_demo_seeder')));
        expect(content, isNot(contains('assets/demo_packages')));
      }
    });
  });

  group('DevDemoSeeder', () {
    Map<String, Uint8List> buildAllAssets() {
      return {
        for (var i = 0; i < DevDemoSeeder.demoPackageAssets.length; i++)
          DevDemoSeeder.demoPackageAssets[i]: _buildDemoArchive('Demo Bank $i'),
      };
    }

    test('seeds all demo banks once on fresh dev install', () async {
      final reporter = _RecordingCrashReporter();
      final seeder = DevDemoSeeder(
        packageService: packageService,
        bookRepository: bookRepo,
        bundle: _FakeAssetBundle(buildAllAssets()),
      );

      await seeder.seedOnFirstLaunch(reporter);

      expect(reporter.errors, isEmpty);
      final books = await bookRepo.getBooks();
      expect(books.length, DevDemoSeeder.demoPackageAssets.length);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(DevDemoSeeder.seededPrefKey), isTrue);

      // Clearing books afterwards must not force re-seeding on subsequent launches.
      await appDb.clearAll();
      await seeder.seedOnFirstLaunch(reporter);
      expect(await bookRepo.getBooks(), isEmpty);
    });

    test('skips auto-seeding if library already contains books', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await bookRepo.insertBook(
        Book(
          id: 1,
          contentHash: 'existing_hash',
          sourceName: 'existing',
          name: 'User Bank',
          totalQuestions: 5,
          totalNodes: 1,
          createdAt: now,
          updatedAt: now,
        ),
      );
      final reporter = _RecordingCrashReporter();
      final seeder = DevDemoSeeder(
        packageService: packageService,
        bookRepository: bookRepo,
        bundle: _FakeAssetBundle(buildAllAssets()),
      );

      await seeder.seedOnFirstLaunch(reporter);

      final books = await bookRepo.getBooks();
      expect(books.length, 1);
      expect(books.first.name, 'User Bank');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(DevDemoSeeder.seededPrefKey), isTrue);
    });

    test('records error without throwing when an asset fails', () async {
      final reporter = _RecordingCrashReporter();
      final assets = buildAllAssets();
      final failedKey = DevDemoSeeder.demoPackageAssets.first;
      final seeder = DevDemoSeeder(
        packageService: packageService,
        bookRepository: bookRepo,
        bundle: _FakeAssetBundle(assets, failingKeys: {failedKey}),
      );

      await seeder.seedOnFirstLaunch(reporter);

      expect(reporter.errors.length, 1);
      expect(reporter.errors.first.operation, 'dev_demo_seed');
      final books = await bookRepo.getBooks();
      expect(books.length, DevDemoSeeder.demoPackageAssets.length - 1);
    });

    test('manual seeding reports progress and imports all banks', () async {
      final seeder = DevDemoSeeder(
        packageService: packageService,
        bookRepository: bookRepo,
        bundle: _FakeAssetBundle(buildAllAssets()),
      );
      final progressValues = <double?>[];

      final count = await seeder.seedDemoPackages(
        onProgress: (_, progress) => progressValues.add(progress),
      );

      expect(count, DevDemoSeeder.demoPackageAssets.length);
      expect(progressValues, isNotEmpty);
      expect(
        (await bookRepo.getBooks()).length,
        DevDemoSeeder.demoPackageAssets.length,
      );
    });
  });

  group('UI flavor separation', () {
    testWidgets(
      'HomeScreen empty state is pure in prod and shows seeder in dev',
      (tester) async {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.lightTheme,
              home: ChangeNotifierProvider(
                create: (_) => LibraryState(),
                child: HomeScreen(
                  bookRepository: bookRepo,
                  packageService: packageService,
                  userAnswerRepository: userAnswerRepo,
                ),
              ),
            ),
          );
          await Future.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();

        expect(find.byKey(AppKeys.homeSeedDemoButton), findsNothing);
        expect(find.byKey(AppKeys.homeImportFromFileButton), findsOneWidget);
        expect(
          find.text(
            'Import a .ezp question package from your device to start learning.',
          ),
          findsOneWidget,
        );

        final spy = _SpyDemoSeeder();
        await tester.runAsync(() async {
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: AppTheme.lightTheme,
              home: ChangeNotifierProvider(
                create: (_) => LibraryState(),
                child: HomeScreen(
                  bookRepository: bookRepo,
                  packageService: packageService,
                  userAnswerRepository: userAnswerRepo,
                  demoSeeder: spy,
                ),
              ),
            ),
          );
          await Future.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();

        expect(find.byKey(AppKeys.homeSeedDemoButton), findsOneWidget);
        expect(find.byKey(AppKeys.homeImportFromFileButton), findsOneWidget);

        await tester.runAsync(() async {
          await tester.tap(find.byKey(AppKeys.homeSeedDemoButton));
          await Future.delayed(const Duration(milliseconds: 200));
        });
        await tester.pumpAndSettle();
        expect(spy.manualCalls, 1);
      },
    );

    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('startup explains recovery without exposing data ($locale)', (
        tester,
      ) async {
        final strings = lookupAppLocalizations(locale);
        final failures = <Object, String>{
          DatabaseVersionTooNew(6, 5): strings.startupUpdateRequired,
          const DatabaseRecoveryRequired(): strings.startupRecoveryRequired,
          const BackupException(
            '/private/quiz.db.pre-restore',
            kind: BackupFailure.recoveryRequired,
          ): strings.startupRecoveryRequired,
          const FileSystemException(
            'write failed',
            '/private/data/user/quiz.db',
            OSError('Disk full', 28),
          ): strings.startupStorageFull,
          StateError('unavailable'): strings.startupMessage,
        };
        for (final entry in failures.entries) {
          await pumpLocalized(
            tester,
            StartupFailureScreen(error: entry.key, onRetry: () async {}),
            surface: compactPhoneSize,
            textScale: maxSupportedTextScale,
            locale: locale,
          );
          await tester.pumpAndSettle();
          expect(find.text(entry.value), findsOneWidget);
          expect(find.textContaining('/private/'), findsNothing);
          final retry = find.byKey(AppKeys.startupRetryButton);
          await tester.ensureVisible(retry);
          await tester.pumpAndSettle();
          expect(retry.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('failed library recovery can be retried repeatedly', (
      tester,
    ) async {
      var attempts = 0;
      await tester.pumpWidget(
        StartupFailureApp(
          error: const BackupException(
            'Recovery failure',
            kind: BackupFailure.recoveryRequired,
          ),
          onRetry: () async {
            attempts++;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.startupContinueWithoutAiButton), findsNothing);
      final retry = find.byKey(AppKeys.startupRetryButton);
      final l10n = tester.element(retry).l10n;
      expect(find.text(l10n.startupRecoveryRequired), findsOneWidget);
      expect(find.text(l10n.backupRecoveryRequired), findsNothing);
      expect(find.textContaining('me@hihusky.com'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.tap(retry);
        await tester.pump();
      }
      expect(attempts, 2);
    });

    testWidgets('StartupFailureScreen hides internal error text in prod', (
      tester,
    ) async {
      const secretError = 'Sensitive internal path /data/user/0/secret';
      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError(secretError),
          exposeErrorDetails: false,
          onRetry: () async {},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining(secretError), findsNothing);

      await tester.pumpWidget(
        StartupFailureApp(
          error: StateError(secretError),
          exposeErrorDetails: true,
          onRetry: () async {},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining(secretError), findsOneWidget);
    });
  });
}
