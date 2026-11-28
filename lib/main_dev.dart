import 'package:flutter/services.dart';

import 'bootstrap.dart';
import 'core/config/app_environment.dart';
import 'data/repositories/book_repository.dart';
import 'dev/dev_demo_seeder.dart';
import 'domain/services/package_service.dart';

Future<void> main() async {
  if (appFlavor != 'dev') {
    throw StateError(
      'lib/main_dev.dart must be run with --flavor dev (got "$appFlavor").',
    );
  }
  await bootstrapApp(
    AppEnvironment.dev(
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
