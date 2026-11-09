import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'core/errors/crash_reporter.dart';
import 'core/state/app_data_revision.dart';
import 'l10n/l10n.dart';
import 'core/theme/app_theme.dart';
import 'data/database/app_database.dart';
import 'data/repositories/book_repository.dart';
import 'data/repositories/collection_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/security/secret_store.dart';
import 'data/repositories/study_session_repository.dart';
import 'domain/services/backup_service.dart';
import 'domain/services/package_service.dart';
import 'ui/common/app_error_widget.dart';
import 'ui/screens/main_navigation_screen.dart';
import 'ui/screens/startup_failure_screen.dart';

Future<void> main() async {
  CrashReporter? reporter;

  await runZonedGuarded(
    () async {
      // Binding initialization and runApp must happen in the same zone.
      WidgetsFlutterBinding.ensureInitialized();
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      final context = await CrashContext.load(AppDatabase.schemaVersion);
      final createdReporter = await _createReporter(context);
      reporter = createdReporter;
      _installErrorHandlers(createdReporter);
      await _startApp(createdReporter);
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

Future<CrashReporter> _createReporter(CrashContext context) async {
  try {
    return await createCrashReporter(context);
  } catch (_) {
    final fallback = LocalCrashReporter(context);
    await fallback.initialize();
    return fallback;
  }
}

void _installErrorHandlers(CrashReporter reporter) {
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
    if (kDebugMode) {
      return const AppErrorWidget(debugMessage: 'A widget failed to build.');
    }
    return const AppErrorWidget();
  };
}

Future<void> _startApp(
  CrashReporter reporter, {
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
    await reporter.recordBreadcrumb('application_started');
    runApp(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          Provider<CrashReporter>.value(value: reporter),
        ],
        child: GotItApp(settings: settings),
      ),
    );
  } catch (error, stack) {
    reporter.recordError(error, stack, operation: 'startup', fatal: true);
    runApp(
      StartupFailureApp(
        error: error,
        onRetry: () => _startApp(reporter),
        onContinueWithoutAi: () =>
            _startApp(reporter, allowWithoutSecrets: true),
      ),
    );
  }
}

class GotItApp extends StatefulWidget {
  final SettingsRepository settings;

  const GotItApp({super.key, required this.settings});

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
            title: 'GotIt',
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
            ),
          );
        },
      ),
    );
  }
}
