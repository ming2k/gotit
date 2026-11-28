import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:integration_test/integration_test.dart';

/// Runs the real platform composition root on a physical/desktop device.
///
/// This is the regression guard for the class of bug where a Linux build
/// compiles and launches but the database layer still uses the mobile plugin.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('composition root opens an on-disk WAL database', (tester) async {
    final services = await createAppServices();

    if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
      expect(services.capabilities.desktopWindow, isTrue);
    } else {
      expect(services.capabilities.systemChrome, isTrue);
    }
    expect(services.databaseFactory, isNotNull);

    final root = await Directory.systemTemp.createTemp('gotit_it_');
    addTearDown(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });
    final paths = DirectoryAppPaths(root);
    final appDb = AppDatabase(
      factory: services.databaseFactory,
      path: await paths.databaseFile(),
    );
    addTearDown(appDb.close);

    final db = await appDb.database;
    final mode = await db.rawQuery('PRAGMA journal_mode;');
    expect((mode.first.values.first as String).toLowerCase(), 'wal');
    expect(AppCapabilities.desktop.haptics, isFalse);
  });
}
