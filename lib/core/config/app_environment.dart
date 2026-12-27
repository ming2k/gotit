import 'package:flutter/foundation.dart';

import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/services/ai_service.dart';
import '../../domain/services/package_service.dart';
import '../errors/crash_reporter.dart';
import '../../platform/app_services.dart';

/// Application build flavor governing app identity and feature isolation.
enum AppFlavor {
  dev,
  prod;

  bool get isDev => this == AppFlavor.dev;
  bool get isProd => this == AppFlavor.prod;
}

/// Progress callback emitted while seeding development sample packages.
typedef DemoSeedProgressCallback = void Function(
  ImportPhase phase,
  double? progress,
);

/// Builds the development seeder after the composition root has resolved
/// platform services, so the seeder shares the application's database and
/// package paths instead of creating its own.
typedef DemoSeederFactory = DemoSeedPort Function(AppServices services);

/// Development-only port for installing built-in sample question banks.
///
/// Production entrypoints always inject `null` so demo assets and QA seeding
/// UI are completely excluded from production builds.
abstract interface class DemoSeedPort {
  /// Automatically seeds demo question banks once on a fresh dev installation.
  Future<void> seedOnFirstLaunch(CrashReporter reporter);

  /// Imports all built-in demo question banks on explicit developer request.
  Future<int> seedDemoPackages({DemoSeedProgressCallback? onProgress});
}

typedef PracticeTutor = ({AiService service, ChatRepository repository});

typedef PracticeTutorFactory = ({
  bool Function(SettingsRepository settings) enabled,
  PracticeTutor Function(SettingsRepository settings) create,
});

/// Immutable runtime configuration injected by the flavor entrypoint.
class AppEnvironment {
  final AppFlavor flavor;
  final String appTitle;
  final bool exposeErrorDetails;
  final DemoSeederFactory? demoSeederFactory;
  final PracticeTutorFactory? practiceTutorFactory;

  const AppEnvironment._({
    required this.flavor,
    required this.appTitle,
    required this.exposeErrorDetails,
    this.demoSeederFactory,
    this.practiceTutorFactory,
  });

  /// Pure production configuration without demo data or debug error leaks.
  const AppEnvironment.prod()
    : this._(
        flavor: AppFlavor.prod,
        appTitle: 'GotIt',
        exposeErrorDetails: false,
        demoSeederFactory: null,
      );

  /// Development configuration with isolated app ID and sample data tooling.
  const AppEnvironment.dev({
    required DemoSeederFactory demoSeederFactory,
    PracticeTutorFactory? practiceTutorFactory,
  }) : this._(
         flavor: AppFlavor.dev,
         appTitle: 'GotIt Dev',
         exposeErrorDetails: true,
         demoSeederFactory: demoSeederFactory,
         practiceTutorFactory: practiceTutorFactory,
       );

  bool get isDev => flavor.isDev;
  bool get isProd => flavor.isProd;
  bool get supportsDemoData => demoSeederFactory != null;

  /// Only release builds of the production flavor report as `production`.
  String get sentryEnvironment =>
      isProd && kReleaseMode ? 'production' : 'development';
}
