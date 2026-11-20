import 'package:flutter/services.dart';

import 'bootstrap.dart';
import 'core/config/app_environment.dart';

Future<void> main() async {
  if (appFlavor != 'prod') {
    throw StateError(
      'lib/main_prod.dart must be run with --flavor prod (got "$appFlavor").',
    );
  }
  await bootstrapApp(const AppEnvironment.prod());
}
