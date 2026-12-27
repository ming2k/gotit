import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/database/app_database.dart';
import 'package:gotit/domain/services/backup_service.dart';
import 'package:gotit/platform/app_capabilities.dart';
import 'package:gotit/platform/app_paths.dart';
import 'package:gotit/platform/app_services.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

/// Runs the real platform composition root on a physical device or simulator.
///
/// This is the regression guard for the class of bug where a build compiles and
/// launches but the database layer still uses the wrong plugin factory.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('composition root opens an on-disk WAL database', (tester) async {
    final services = await createAppServices();

    if (Platform.isMacOS || Platform.isWindows) {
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

  testWidgets('platform SQLite round-trips a live WAL update and image', (
    tester,
  ) async {
    final services = await createAppServices();
    final root = await Directory.systemTemp.createTemp('gotit_backup_it_');
    addTearDown(() => root.delete(recursive: true));
    final paths = DirectoryAppPaths(root);
    final app = AppDatabase(
      factory: services.databaseFactory,
      path: await paths.databaseFile(),
    );
    addTearDown(app.close);
    final backup = await BackupService.create(
      paths: paths,
      database: app,
      appVersion: 'integration',
    );
    final db = await app.database;
    await db.insert('books', {
      'contentHash': 'test-package',
      'sourceName': 'snapshot.ezp',
      'createdAt': 1,
      'updatedAt': 1,
    });
    final asset = File(
      p.join(backup.packagesRoot.path, 'test-package', 'images', 'diagram.png'),
    );
    await asset.parent.create(recursive: true);
    await asset.writeAsBytes([1, 2, 3]);
    await db.update('books', {'name': 'Latest WAL update'});

    final archive = File(p.join(root.path, 'library.gotitbackup'));
    final exported = await backup.exportTo(archive);
    expect(exported.manifest.bookCount, 1);
    await (await app.database).delete('books');
    await asset.delete();
    await backup.restoreFrom(archive);
    final books = await (await app.database).query('books');
    expect(books.single['name'], 'Latest WAL update');
    expect(await asset.readAsBytes(), [1, 2, 3]);
  });
}
