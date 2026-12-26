import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/models/backup_manifest.dart';
import '../../platform/app_paths.dart';
import 'package_service.dart';

enum BackupPhase {
  creatingSnapshot,
  hashingSnapshot,
  packingArchive,
  packingAssets,
  complete,
  readingArchive,
  validatingDatabase,
  installingBackup,
  restoreComplete,
}

class BackupException implements Exception {
  final String message;

  const BackupException(this.message);

  @override
  String toString() => message;
}

class BackupExportResult {
  final File file;
  final BackupManifest manifest;

  const BackupExportResult(this.file, this.manifest);
}

class BackupRestoreResult {
  final BackupManifest manifest;

  const BackupRestoreResult(this.manifest);
}

/// Creates and restores `.gotitbackup` archives.
///
/// The service owns only filesystem/archive mechanics. Database lifecycle is
/// injected so restore can close the live connection, swap files atomically, and
/// reopen it without coupling this class to UI or provider state.
class BackupService {
  final String databasePath;
  final Directory packagesRoot;
  final Directory workRoot;
  final Future<Database> Function() liveDatabase;
  final Future<void> Function() closeDatabase;
  final Future<void> Function() reopenDatabase;
  final String appVersion;
  final int schemaVersion;
  final DatabaseFactory factory;

  /// Upgrades a backup from an older schema in staging (ADR-0017 §2.7).
  final SchemaMigrator migrator;

  File get _restoreMarker => File('$databasePath.restore-marker');

  static const int maxArchiveBytes = 2 * 1024 * 1024 * 1024;
  static const int maxEntries = 100000;
  static const int maxTotalBytes = 4 * 1024 * 1024 * 1024;

  const BackupService({
    required this.databasePath,
    required this.packagesRoot,
    required this.workRoot,
    required this.liveDatabase,
    required this.closeDatabase,
    required this.reopenDatabase,
    required this.appVersion,
    required this.schemaVersion,
    required this.factory,
    this.migrator = AppDatabase.migrator,
  });

  static Future<BackupService> create({
    required AppPaths paths,
    required AppDatabase database,
    PackageService? packageService,
    String? appVersion,
  }) async {
    var resolvedAppVersion = appVersion ?? 'unknown';
    if (appVersion == null) {
      try {
        final packageInfo = await PackageInfo.fromPlatform();
        resolvedAppVersion =
            '${packageInfo.version}+${packageInfo.buildNumber}';
      } catch (_) {
        // Package metadata is not available in every desktop/test sandbox.
      }
    }
    final databasePath = database.path;
    if (databasePath == null) {
      throw StateError(
        'BackupService requires an AppDatabase that owns a database file.',
      );
    }
    final service =
        packageService ?? PackageService(paths: paths, database: database);
    final workRoot = await paths.workRoot();
    if (!await workRoot.exists()) {
      await workRoot.create(recursive: true);
    }
    return BackupService(
      databasePath: databasePath,
      packagesRoot: await service.packagesRoot(),
      workRoot: workRoot,
      liveDatabase: () => database.database,
      closeDatabase: database.close,
      reopenDatabase: () async {
        await database.database;
      },
      appVersion: resolvedAppVersion,
      schemaVersion: AppDatabase.schemaVersion,
      factory: database.factory!,
    );
  }

  /// Recovers files left by a process death during the narrow restore swap.
  ///
  /// A marker means the swap was in progress: both roots are rolled back to
  /// their pre-restore copies. Without a marker, a leftover rollback copy is
  /// promoted only if the live database is missing or fails `integrity_check`;
  /// otherwise it is an obsolete copy from a completed restore.
  Future<void> recoverInterruptedRestore() async {
    final databaseRollback = File('$databasePath.pre-restore');
    final packagesRollback = Directory('${packagesRoot.path}.pre-restore');
    final liveDatabase = File(databasePath);

    if (await _restoreMarker.exists()) {
      // The restore journal means the swap may have been interrupted at any
      // step. Roll both roots back to the pre-restore copies when they exist;
      // if a rollback copy was never created, the live root is still the old
      // one and must be kept.
      if (await databaseRollback.exists()) {
        if (await liveDatabase.exists()) await liveDatabase.delete();
        await databaseRollback.rename(liveDatabase.path);
      }
      if (await packagesRollback.exists()) {
        if (await packagesRoot.exists()) {
          await packagesRoot.delete(recursive: true);
        }
        await packagesRoot.parent.create(recursive: true);
        await packagesRollback.rename(packagesRoot.path);
      }
      await _restoreMarker.delete();
    }

    if (await databaseRollback.exists()) {
      var liveIsHealthy = false;
      if (await liveDatabase.exists()) {
        try {
          final db = await factory.openDatabase(
            liveDatabase.path,
            options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
          );
          try {
            final integrity = await db.rawQuery('PRAGMA integrity_check;');
            liveIsHealthy =
                integrity.isNotEmpty &&
                integrity.first.values.first?.toString().toLowerCase() == 'ok';
          } finally {
            await db.close();
          }
        } catch (_) {
          liveIsHealthy = false;
        }
      }

      if (!liveIsHealthy) {
        if (await liveDatabase.exists()) await liveDatabase.delete();
        await databaseRollback.rename(liveDatabase.path);
      } else {
        await databaseRollback.delete();
      }
    }

    if (await packagesRollback.exists()) {
      if (await packagesRoot.exists()) {
        await packagesRollback.delete(recursive: true);
      } else {
        await packagesRoot.parent.create(recursive: true);
        await packagesRollback.rename(packagesRoot.path);
      }
    }
  }

  Future<BackupExportResult> exportTo(
    File destination, {
    void Function(BackupPhase phase, double? progress)? onProgress,
  }) async {
    final workingDirectory = await workRoot.createTemp('gotit-export-');
    try {
      onProgress?.call(BackupPhase.creatingSnapshot, 0.05);
      final snapshot = File(p.join(workingDirectory.path, 'quiz.db'));
      await _vacuumInto(snapshot);

      onProgress?.call(BackupPhase.hashingSnapshot, 0.2);
      final digest = await _sha256File(snapshot);

      final db = await factory.openDatabase(
        snapshot.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      final int bookCount;
      final int questionCount;
      final List<String> hashes;
      try {
        bookCount =
            Sqflite.firstIntValue(
              await db.rawQuery('SELECT COUNT(*) FROM books'),
            ) ??
            0;
        questionCount =
            Sqflite.firstIntValue(
              await db.rawQuery('SELECT COUNT(*) FROM questions'),
            ) ??
            0;
        hashes = (await AppDatabase.referencedPackages(db)).toList();
      } finally {
        await db.close();
      }

      final manifest = BackupManifest(
        schemaVersion: schemaVersion,
        appVersion: appVersion,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        databaseSha256: digest,
        bookCount: bookCount,
        questionCount: questionCount,
      );

      onProgress?.call(BackupPhase.packingArchive, 0.45);
      await destination.parent.create(recursive: true);
      if (await destination.exists()) await destination.delete();

      final encoder = ZipFileEncoder();
      var encoderCreated = false;
      try {
        encoder.create(destination.path);
        encoderCreated = true;
        encoder.addArchiveFile(
          ArchiveFile.string('manifest.json', jsonEncode(manifest.toJson())),
        );
        await encoder.addFile(snapshot, 'quiz.db');

        final total = hashes.isEmpty ? 1 : hashes.length;
        for (var index = 0; index < hashes.length; index++) {
          final hash = hashes[index];
          final assetDirectory = Directory(p.join(packagesRoot.path, hash));
          if (!await assetDirectory.exists()) continue;
          await for (final entity in assetDirectory.list(
            recursive: true,
            followLinks: false,
          )) {
            if (entity is! File) continue;
            final relative = p
                .relative(entity.path, from: assetDirectory.path)
                .replaceAll(r'\', '/');
            await encoder.addFile(entity, 'packages/$hash/$relative');
          }
          onProgress?.call(
            BackupPhase.packingAssets,
            0.45 + 0.45 * ((index + 1) / total),
          );
        }
      } finally {
        if (encoderCreated) await encoder.close();
      }

      onProgress?.call(BackupPhase.complete, 1);
      final size = await destination.length();
      if (size > maxArchiveBytes) {
        await destination.delete();
        throw const BackupException('Backup exceeds the maximum archive size.');
      }
      return BackupExportResult(destination, manifest);
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException('Backup export failed: $error');
    } finally {
      try {
        await workingDirectory.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<BackupRestoreResult> restoreFrom(
    File backup, {
    void Function(BackupPhase phase, double? progress)? onProgress,
  }) async {
    if (!await backup.exists()) {
      throw const BackupException('Backup file does not exist.');
    }
    if (await backup.length() > maxArchiveBytes) {
      throw const BackupException('Backup exceeds the maximum archive size.');
    }

    final workingDirectory = await workRoot.createTemp('gotit-restore-');
    final staged = Directory(p.join(workingDirectory.path, 'staged'));
    await staged.create(recursive: true);

    try {
      onProgress?.call(BackupPhase.readingArchive, 0.05);
      final input = InputFileStream(backup.path);
      try {
        final archive = ZipDecoder().decodeStream(input);
        _validateArchive(archive);
        await _extractArchive(archive, staged);
      } finally {
        await input.close();
      }

      final manifestFile = File(p.join(staged.path, 'manifest.json'));
      if (!await manifestFile.exists()) {
        throw const BackupException('Backup is missing manifest.json.');
      }
      final BackupManifest manifest;
      try {
        manifest = BackupManifest.fromJson(
          jsonDecode(await manifestFile.readAsString()),
        );
      } on FormatException catch (error) {
        throw BackupException(error.message);
      }

      if (manifest.schemaVersion < 1 ||
          manifest.schemaVersion > schemaVersion) {
        throw BackupException(
          'This backup uses database schema v${manifest.schemaVersion}; '
          'this build supports v1 to v$schemaVersion. Update the app to '
          'restore it.',
        );
      }

      final stagedDatabase = File(p.join(staged.path, 'quiz.db'));
      if (!await stagedDatabase.exists()) {
        throw const BackupException('Backup is missing quiz.db.');
      }

      onProgress?.call(BackupPhase.validatingDatabase, 0.45);
      final digest = await _sha256File(stagedDatabase);
      if (digest != manifest.databaseSha256) {
        throw const BackupException(
          'Backup database digest does not match its manifest. The archive is corrupt.',
        );
      }
      await _validateDatabase(stagedDatabase, manifest.schemaVersion);
      if (manifest.schemaVersion < schemaVersion) {
        await _upgradeStagedDatabase(stagedDatabase, manifest.schemaVersion);
        await _validateDatabase(stagedDatabase, schemaVersion);
      }

      onProgress?.call(BackupPhase.installingBackup, 0.7);
      await _install(staged, stagedDatabase, manifest);

      onProgress?.call(BackupPhase.restoreComplete, 1);
      return BackupRestoreResult(manifest);
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException('Restore failed: $error');
    } finally {
      try {
        await workingDirectory.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _vacuumInto(File snapshot) async {
    if (await snapshot.exists()) await snapshot.delete();
    final db = await liveDatabase();
    final escaped = snapshot.path.replaceAll("'", "''");
    await db.execute("VACUUM INTO '$escaped';");
  }

  Future<void> _install(
    Directory staged,
    File stagedDatabase,
    BackupManifest manifest,
  ) async {
    final liveDatabaseFile = File(databasePath);
    final databaseRollback = File('$databasePath.pre-restore');
    final packagesRollback = Directory('${packagesRoot.path}.pre-restore');
    final stagedPackages = Directory(p.join(staged.path, 'packages'));

    var databaseMoved = false;
    var packagesMoved = false;

    await closeDatabase();
    try {
      await _restoreMarker.writeAsString(
        jsonEncode({'startedAt': DateTime.now().toUtc().toIso8601String()}),
        flush: true,
      );
      // Closing the last SQLite connection normally checkpoints and removes
      // these, but a stale sidecar must never be replayed into the restored
      // database if the platform left one behind.
      await _deleteDatabaseSidecars();

      if (await databaseRollback.exists()) await databaseRollback.delete();
      if (await liveDatabaseFile.exists()) {
        await liveDatabaseFile.rename(databaseRollback.path);
        databaseMoved = true;
      }
      await stagedDatabase.copy(liveDatabaseFile.path);

      if (await packagesRollback.exists()) {
        await packagesRollback.delete(recursive: true);
      }
      if (await packagesRoot.exists()) {
        await packagesRoot.rename(packagesRollback.path);
        packagesMoved = true;
      }
      await packagesRoot.parent.create(recursive: true);
      if (await stagedPackages.exists()) {
        await _moveDirectory(stagedPackages, packagesRoot);
      } else {
        await packagesRoot.create(recursive: true);
      }

      await reopenDatabase();

      await _restoreMarker.delete();
      if (await databaseRollback.exists()) {
        await databaseRollback.delete();
      }
      if (await packagesRollback.exists()) {
        await packagesRollback.delete(recursive: true);
      }
    } catch (error) {
      try {
        await closeDatabase();
        if (databaseMoved && await liveDatabaseFile.exists()) {
          await liveDatabaseFile.delete();
        }
        if (databaseMoved && await databaseRollback.exists()) {
          await databaseRollback.rename(liveDatabaseFile.path);
        }
        if (packagesMoved && await packagesRoot.exists()) {
          await packagesRoot.delete(recursive: true);
        }
        if (packagesMoved && await packagesRollback.exists()) {
          await packagesRoot.parent.create(recursive: true);
          await packagesRollback.rename(packagesRoot.path);
        }
        if (await _restoreMarker.exists()) await _restoreMarker.delete();
        await reopenDatabase();
      } catch (_) {
        // Keep the original error; the next launch will surface a startup
        // failure rather than silently opening a partial restore.
      }
      throw BackupException(
        'Could not install backup for schema v${manifest.schemaVersion}: $error',
      );
    }
  }

  void _validateArchive(Archive archive) {
    if (archive.files.isEmpty) {
      throw const BackupException('Backup archive is empty.');
    }
    if (archive.files.length > maxEntries) {
      throw const BackupException('Backup contains too many entries.');
    }
    var total = 0;
    for (final file in archive.files) {
      if (!_isSafeEntryName(file.name)) {
        throw BackupException(
          'Backup contains an unsafe path: "${file.name}".',
        );
      }
      total += file.size;
      if (total > maxTotalBytes) {
        throw const BackupException('Backup uncompressed size is too large.');
      }
    }

    final manifestEntries = archive.files
        .where((file) => p.normalize(file.name) == 'manifest.json')
        .toList();
    final databaseEntries = archive.files
        .where((file) => p.normalize(file.name) == 'quiz.db')
        .toList();
    if (manifestEntries.length != 1 || databaseEntries.length != 1) {
      throw const BackupException(
        'Backup must contain exactly one manifest.json and one quiz.db at its root.',
      );
    }
  }

  Future<void> _extractArchive(Archive archive, Directory root) async {
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final normalized = p.normalize(file.name.replaceAll(r'\', '/'));
      final out = File(p.join(root.path, normalized));
      if (!p.isWithin(root.path, out.path)) {
        throw BackupException(
          'Backup entry escapes staging root: ${file.name}',
        );
      }
      await out.parent.create(recursive: true);
      await out.writeAsBytes(file.content as List<int>, flush: true);
    }
  }

  Future<void> _validateDatabase(File database, int expectedVersion) async {
    final db = await factory.openDatabase(
      database.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check;');
      if (integrity.isEmpty ||
          integrity.first.values.first?.toString().toLowerCase() != 'ok') {
        throw const BackupException('Backup database failed integrity_check.');
      }
      final versionRows = await db.rawQuery('PRAGMA user_version;');
      final version = versionRows.isEmpty
          ? -1
          : (versionRows.first.values.first as num?)?.toInt() ?? -1;
      if (version != expectedVersion) {
        throw BackupException(
          'Backup database reports schema v$version, expected v$expectedVersion.',
        );
      }
    } finally {
      await db.close();
    }
  }

  /// Runs the same migrations an app upgrade runs, on the staged copy only,
  /// so a failure leaves the live database untouched.
  Future<void> _upgradeStagedDatabase(File database, int fromVersion) async {
    final db = await factory.openDatabase(
      database.path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        singleInstance: false,
        onConfigure: AppDatabase.configureConnection,
        onUpgrade: (db, oldVersion, newVersion) =>
            migrator.migrate(db, oldVersion, newVersion),
      ),
    );
    try {
      // Fold the WAL back into the file so the staged copy is self-contained.
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    } finally {
      await db.close();
    }
    for (final suffix in const ['-wal', '-shm']) {
      final sidecar = File('${database.path}$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
  }

  Future<void> _deleteDatabaseSidecars() async {
    for (final suffix in const ['-wal', '-shm']) {
      final file = File('$databasePath$suffix');
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
  }

  /// Moves [source] to [destination], falling back to a recursive copy when
  /// [workRoot] and [packagesRoot] reside on different mount points (EXDEV).
  static Future<void> _moveDirectory(
    Directory source,
    Directory destination,
  ) async {
    try {
      await source.rename(destination.path);
    } on FileSystemException {
      await destination.create(recursive: true);
      await for (final entity in source.list(
        recursive: true,
        followLinks: false,
      )) {
        final relative = p.relative(entity.path, from: source.path);
        final targetPath = p.join(destination.path, relative);
        if (entity is Directory) {
          await Directory(targetPath).create(recursive: true);
        } else if (entity is File) {
          await File(targetPath).parent.create(recursive: true);
          await entity.copy(targetPath);
        }
      }
      await source.delete(recursive: true);
    }
  }

  static bool _isSafeEntryName(String name) {
    if (name.isEmpty) return false;
    final normalized = p.normalize(name.replaceAll(r'\', '/'));
    if (p.isAbsolute(normalized)) return false;
    if (normalized == '..' || normalized.startsWith('../')) return false;
    return true;
  }

  static Future<String> _sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
