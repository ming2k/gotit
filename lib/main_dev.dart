import 'package:flutter/services.dart';

import 'bootstrap.dart';
import 'core/config/app_environment.dart';
import 'dev/dev_demo_seeder.dart';

Future<void> main() async {
  if (appFlavor != 'dev') {
    throw StateError(
      'lib/main_dev.dart must be run with --flavor dev (got "$appFlavor").',
    );
  }
  await bootstrapApp(AppEnvironment.dev(demoSeeder: DevDemoSeeder()));
}
