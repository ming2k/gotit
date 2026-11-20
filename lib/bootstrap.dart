import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/config/app_environment.dart';
import 'core/errors/crash_reporter.dart';
import 'core/state/app_data_revision.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'data/repositories/book_repository.dart';
import 'data/repositories/collection_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/study_session_repository.dart';
import 'data/security/secret_store.dart';
import 'domain/services/backup_service.dart';
import 'domain/services/package_service.dart';
import 'l10n/l10n.dart';
import 'ui/common/app_error_widget.dart';
import 'ui/screens/main_navigation_screen.dart';
import 'ui/screens/startup_failure_screen.dart';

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
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      final context = await CrashContext.load(AppDatabase.schemaVersion);
      final createdReporter = await _createReporter(context, environment);
      reporter = createdReporter;
      _installErrorHandlers(createdReporter, environment);
      await _startApp(createdReporter, environment);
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
  AppEnvironment environment,
) async {
  try {
    return await createCrashReporter(
      context,
      environment: environment.sentryEnvironment,
      flavor: environment.flavor.name,
    );
  } catch (_) {
    final fallback = LocalCrashReporter(context);
    await fallback.initialize();
    return fallback;
  }
}

void _installErrorHandlers(
  CrashReporter reporter,
  AppEnvironment environment,
) {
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
  AppEnvironment environment, {
  bool allowWithoutSecrets = false,
}) async {
  try {
    await AppDatabase.discardPreProductionDatabase();
    final settings = await SettingsRepository.create(
      secretStore: allowWithoutSecrets ? const UnavailableSecretStore() : null,
    );
    try {
      await BackupService.create().then(
        (service) => service.recoverInterruptedRestore(),
      );
      await PackageService().reconcilePendingImports();
    } catch (error, stack) {
      reporter.recordError(error, stack, operation: 'package_reconciliation');
    }
    if (environment.demoSeeder != null) {
      await environment.demoSeeder!.seedOnFirstLaunch(reporter);
    }
    await reporter.recordBreadcrumb('application_started:${environment.flavor.name}');
    runApp(
      MultiProvider(
        providers: [
          Provider<AppEnvironment>.value(value: environment),
          ChangeNotifierProvider.value(value: settings),
          Provider<CrashReporter>.value(value: reporter),
        ],
        child: GotItApp(settings: settings, environment: environment),
      ),
    );
  } catch (error, stack) {
    reporter.recordError(error, stack, operation: 'startup', fatal: true);
    runApp(
      StartupFailureApp(
        error: error,
        exposeErrorDetails: environment.exposeErrorDetails,
        onRetry: () => _startApp(reporter, environment),
        onContinueWithoutAi: () =>
            _startApp(reporter, environment, allowWithoutSecrets: true),
      ),
    );
  }
}

class GotItApp extends StatefulWidget {
  final SettingsRepository settings;
  final AppEnvironment environment;

  const GotItApp({
    super.key,
    required this.settings,
    this.environment = const AppEnvironment.prod(),
  });

  @override
  State<GotItApp> createState() => _GotItAppState();
}

class _GotItAppState extends State<GotItApp> {
  final AppDataRevision _dataRevision = AppDataRevision();
  late final BookRepository _bookRepository;
  late final StudySessionRepository _sessionRepository;
  late final CollectionRepository _collectionRepository;
  late final PackageService _packageService;

  @override
  void initState() {
    super.initState();
    _bookRepository = BookRepository();
    _sessionRepository = StudySessionRepository();
    _collectionRepository = CollectionRepository();
    _packageService = PackageService();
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
    _dataRevision.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();

    return ChangeNotifierProvider<AppDataRevision>.value(
      value: _dataRevision,
      child: Builder(
        builder: (context) {
          final revision = context.watch<AppDataRevision>().revision;
          return MaterialApp(
            title: widget.environment.appTitle,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: _resolveThemeMode(settings.themeMode),
            locale: _resolveLocale(settings.locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MainNavigationScreen(
              key: ValueKey(revision),
              bookRepository: _bookRepository,
              sessionRepository: _sessionRepository,
              collectionRepository: _collectionRepository,
              packageService: _packageService,
              environment: widget.environment,
            ),
          );
        },
      ),
    );
  }
}
