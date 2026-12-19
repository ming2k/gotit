import 'package:flutter/services.dart';

import 'bootstrap.dart';
import 'core/config/app_environment.dart';
import 'data/repositories/book_repository.dart';
import 'dev/dev_demo_seeder.dart';
import 'dev/simulated_tutor.dart';
import 'domain/services/package_service.dart';

Future<void> main() async {
  if (appFlavor != 'dev') {
    throw StateError(
      'lib/main_dev.dart must be run with --flavor dev (got "$appFlavor").',
    );
  }
  await bootstrapApp(
    AppEnvironment.dev(
      practiceTutorFactory: const bool.fromEnvironment('MOCK_AI_STREAM')
          ? (settings) => (
              service: SimulatedTutor(settings),
              repository: MemoryChatRepository(),
            )
          : null,
      demoSeederFactory: (services) => DevDemoSeeder(
        packageService: PackageService(
          paths: services.paths,
          database: services.database,
          fileDialog: services.fileDialog,
        ),
        bookRepository: BookRepository(services.database),
      ),
    ),
  );
}
