import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/app_environment.dart';
import 'core/errors/crash_reporter.dart';
import 'core/state/library_state.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'data/models/study_session.dart';
import 'data/repositories/book_repository.dart';
import 'data/repositories/review_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/study_session_repository.dart';
import 'data/security/secret_store.dart';
import 'domain/services/backup_service.dart';
import 'domain/services/package_service.dart';
import 'l10n/l10n.dart';
import 'platform/app_capabilities.dart';
import 'platform/app_paths.dart';
import 'platform/app_services.dart';
import 'platform/file_dialog.dart';
import 'ui/common/app_error_widget.dart';
import 'ui/screens/main_navigation_screen.dart';
import 'ui/screens/practice/practice_screen.dart';
import 'ui/screens/startup_failure_screen.dart';

const String _preProdDbCheckedKey = 'pre_prod_db_checked_v1';

/// Shared application entrypoint parameterized by [AppEnvironment].
///
/// Invoked strictly from flavor-specific entrypoints (`main_dev.dart` and
/// `main_prod.dart`).
Future<void> bootstrapApp(AppEnvironment environment) async {
  CrashReporter? reporter;

  await runZonedGuarded(
    () async {
      // Binding initialization and runApp must happen in the same zone.
      WidgetsFlutterBinding.ensureInitialized();

      // Kick off independent platform queries in parallel so cold start does
      // not pay their channel latency serially.
      final contextFuture = CrashContext.load(AppDatabase.schemaVersion);
      final prefsFuture = SharedPreferences.getInstance();

      final AppServices services;
      try {
        services = await createAppServices();
      } catch (error, stack) {
        contextFuture.ignore();
        prefsFuture.ignore();
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'gotit.bootstrap',
          ),
        );
        runApp(
          StartupFailureApp(
            error: error,
            exposeErrorDetails: environment.exposeErrorDetails,
            onRetry: () => bootstrapApp(environment),
          ),
        );
        return;
      }

      if (services.capabilities.systemChrome) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      }

      final context = await contextFuture;
      final createdReporter = await _createReporter(
        context,
        environment,
        paths: services.paths,
      );
      reporter = createdReporter;
      _installErrorHandlers(createdReporter, environment);
      await _startApp(
        createdReporter,
        environment,
        services,
        crashContext: context,
        prefsFuture: prefsFuture,
      );
    },
    (error, stack) {
      reporter?.recordError(
        error,
        stack,
        operation: 'uncaught_zone',
        fatal: true,
      );
    },
  );
}

Future<CrashReporter> _createReporter(
  CrashContext context,
  AppEnvironment environment, {
  required AppPaths paths,
}) async {
  try {
    return await createCrashReporter(
      context,
      paths: paths,
      environment: environment.sentryEnvironment,
      flavor: environment.flavor.name,
    );
  } catch (_) {
    final fallback = LocalCrashReporter(context, paths: paths);
    await fallback.initialize();
    return fallback;
  }
}

void _installErrorHandlers(CrashReporter reporter, AppEnvironment environment) {
  FlutterError.onError = (details) {
    reporter.recordError(
      details.exception,
      details.stack,
      operation: details.context?.toString() ?? 'flutter_error',
      fatal: true,
    );
    if (kDebugMode) {
      FlutterError.dumpErrorToConsole(details);
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.recordError(
      error,
      stack,
      operation: 'platform_error',
      fatal: true,
    );
    return true;
  };

  ErrorWidget.builder = (details) {
    if (environment.exposeErrorDetails) {
      return const AppErrorWidget(debugMessage: 'A widget failed to build.');
    }
    return const AppErrorWidget();
  };
}

Future<void> _startApp(
  CrashReporter reporter,
  AppEnvironment environment,
  AppServices services, {
  CrashContext? crashContext,
  Future<SharedPreferences>? prefsFuture,
  bool allowWithoutSecrets = false,
}) async {
  try {
    final prefs = await (prefsFuture ?? SharedPreferences.getInstance());
    final secretStore = allowWithoutSecrets
        ? const UnavailableSecretStore()
        : services.secretStore;

    final packageService = PackageService(
      paths: services.paths,
      database: services.database,
      fileDialog: services.fileDialog,
    );
    final seeder = environment.demoSeederFactory?.call(services);

    // Branch A: filesystem recovery, database warm-up, and last session lookup.
    Future<StudySession?> prepareData() async {
      try {
        final appVersion = crashContext == null
            ? null
            : '${crashContext.appVersion}+${crashContext.buildNumber}';
        final backupService = await BackupService.create(
          paths: services.paths,
          database: services.database,
          packageService: packageService,
          appVersion: appVersion,
        );
        await backupService.recoverInterruptedRestore();
      } catch (error, stack) {
        reporter.recordError(
          error,
          stack,
          operation: 'backup_restore_recovery',
        );
        rethrow;
      }

      if (prefs.getBool(_preProdDbCheckedKey) != true) {
        await services.database.discardPreProductionDatabase();
        await prefs.setBool(_preProdDbCheckedKey, true);
      }

      // Warm the database connection before the first frame renders.
      await services.database.database;

      try {
        // Cleanup and imports share the staging root. Finish recovery before
        // any route can install, restore or remove package assets.
        await packageService.reconcilePendingImports();
      } catch (error, stack) {
        reporter.recordError(error, stack, operation: 'package_reconciliation');
      }

      if (seeder != null) {
        await seeder.seedOnFirstLaunch(reporter);
      }

      return StudySessionRepository(services.database)
          .getMostRecentPracticeSession();
    }

    // Branch B: secure storage verification and user settings load.
    Future<SettingsRepository> prepareSettings() async {
      if (!allowWithoutSecrets && services.capabilities.probeSecureStorage) {
        await secretStore.verify();
      }
      return SettingsRepository.create(secretStore: secretStore, prefs: prefs);
    }

    final results = await Future.wait<Object?>([
      prepareData(),
      prepareSettings(),
    ]);
    final initialResumeSession = results[0] as StudySession?;
    final settings = results[1] as SettingsRepository;

    unawaited(
      reporter.recordBreadcrumb(
        'application_started:${environment.flavor.name}',
      ),
    );
    runApp(
      MultiProvider(
        providers: [
          Provider<AppEnvironment>.value(value: environment),
          Provider<AppServices>.value(value: services),
          Provider<AppDatabase>.value(value: services.database),
          Provider<AppPaths>.value(value: services.paths),
          Provider<AppCapabilities>.value(value: services.capabilities),
          Provider<FileDialogPort>.value(value: services.fileDialog),
          ChangeNotifierProvider.value(value: settings),
          Provider<CrashReporter>.value(value: reporter),
        ],
        child: GotItApp(
          key: ObjectKey(services),
          settings: settings,
          environment: environment,
          services: services,
          demoSeeder: seeder,
          initialResumeSession: initialResumeSession,
        ),
      ),
    );
  } catch (error, stack) {
    reporter.recordError(error, stack, operation: 'startup', fatal: true);
    runApp(
      StartupFailureApp(
        error: error,
        exposeErrorDetails: environment.exposeErrorDetails,
        onRetry: () => _startApp(
          reporter,
          environment,
          services,
          crashContext: crashContext,
        ),
        onContinueWithoutAi:
            error is SecretStoreException && !allowWithoutSecrets
            ? () => _startApp(
                reporter,
                environment,
                services,
                crashContext: crashContext,
                allowWithoutSecrets: true,
              )
            : null,
      ),
    );
  }
}

class GotItApp extends StatefulWidget {
  final SettingsRepository settings;
  final AppEnvironment environment;
  final AppServices services;
  final DemoSeedPort? demoSeeder;
  final StudySession? initialResumeSession;

  const GotItApp({
    super.key,
    required this.settings,
    required this.services,
    this.environment = const AppEnvironment.prod(),
    this.demoSeeder,
    this.initialResumeSession,
  });

  @override
  State<GotItApp> createState() => _GotItAppState();
}

class _GotItAppState extends State<GotItApp> {
  final LibraryState _library = LibraryState();
  final ValueNotifier<int> _homeRefresh = ValueNotifier<int>(0);
  bool _consumedInitialResume = false;
  late final BookRepository _bookRepository;
  late final StudySessionRepository _sessionRepository;
  late final ReviewRepository _reviewRepository;
  late final PackageService _packageService;

  @override
  void initState() {
    super.initState();
    final database = widget.services.database;
    _bookRepository = BookRepository(database);
    _sessionRepository = StudySessionRepository(database);
    _reviewRepository = ReviewRepository(database);
    _packageService = PackageService(
      paths: widget.services.paths,
      database: database,
      fileDialog: widget.services.fileDialog,
    );
  }

  ThemeMode _resolveThemeMode(String mode) {
    switch (mode.toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Locale? _resolveLocale(String mode) {
    switch (mode.toLowerCase()) {
      case 'zh':
      case 'zh_cn':
      case 'chinese':
        return const Locale('zh', 'CN');
      case 'en':
      case 'english':
        return const Locale('en', 'US');
      default:
        return null;
    }
  }

  @override
  void dispose() {
    _homeRefresh.dispose();
    _library.dispose();
    super.dispose();
  }

  Widget _buildMainNavigation() {
    return MainNavigationScreen(
      bookRepository: _bookRepository,
      sessionRepository: _sessionRepository,
      reviewRepository: _reviewRepository,
      packageService: _packageService,
      environment: widget.environment,
      demoSeeder: widget.demoSeeder,
      homeRefreshSignal: _homeRefresh,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();

    return ChangeNotifierProvider<LibraryState>.value(
      value: _library,
      child: Builder(
        builder: (context) {
          final library = context.watch<LibraryState>();
          if (library.recoveryError case final error?) {
            return StartupFailureApp(
              error: error,
              exposeErrorDetails: widget.environment.exposeErrorDetails,
              onRetry: () => bootstrapApp(widget.environment),
            );
          }
          final revision = library.revision;
          return MaterialApp(
            key: ValueKey(revision),
            title: widget.environment.appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: _resolveThemeMode(settings.themeMode),
            locale: _resolveLocale(settings.locale),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            onGenerateInitialRoutes: (_) {
              final homeRoute = MaterialPageRoute<void>(
                builder: (_) => _buildMainNavigation(),
              );
              final resumeSession = widget.initialResumeSession;
              final resumeBookId = resumeSession?.bookId;
              if (resumeSession != null &&
                  resumeBookId != null &&
                  !_consumedInitialResume) {
                _consumedInitialResume = true;
                final practiceRoute = MaterialPageRoute<void>(
                  builder: (_) => PracticeScreen(
                    bookId: resumeBookId,
                    mode: resumeSession.mode,
                    scope: resumeSession.scope,
                  ),
                );
                practiceRoute.popped.then((_) {
                  if (mounted) _homeRefresh.value++;
                });
                return [homeRoute, practiceRoute];
              }
              return [homeRoute];
            },
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => _buildMainNavigation()),
          );
        },
      ),
    );
  }
}
