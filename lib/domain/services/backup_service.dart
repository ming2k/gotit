import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../data/database/app_database.dart';
import '../../data/database/bank_transfer.dart';
import '../../data/database/round_storage.dart';
import '../../data/models/backup_manifest.dart';
import '../../data/models/book.dart';
import '../../platform/app_paths.dart';
import 'backup_asset_validator.dart';
import 'package_service.dart';
import 'restore_journal.dart';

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

enum BackupFailure {
  invalidArchive,
  missingAssets,
  inconsistentLibrary,
  unsupportedVersion,
  sizeLimit,
  exportFailed,
  installFailed,
  recoveryRequired,
  cancelled,
}

class BackupException implements Exception {
  final BackupFailure kind;
  final String message;

  const BackupException(
    this.message, {
    this.kind = BackupFailure.invalidArchive,
  });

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
      closeDatabase: database.suspend,
      reopenDatabase: database.resume,
      appVersion: resolvedAppVersion,
      schemaVersion: AppDatabase.schemaVersion,
      factory: database.factory!,
    );
  }

  /// Must run before opening the live database. Let startup fail and retry
  /// when recovery cannot complete, preserving the journal for the next run.
  Future<void> recoverInterruptedRestore() async {
    try {
      await RestoreJournal(
        databasePath,
        packagesRoot,
      ).recover(verify: _verifyRecovery);
    } catch (error) {
      throw BackupException(
        'Could not recover the library: $error',
        kind: BackupFailure.recoveryRequired,
      );
    }
  }

  /// SQLite considers an empty file a healthy database. Never let a probe
  /// create a missing library or let Android's writable corruption handler
  /// discard a damaged original while a recovery copy still exists.
  Future<void> _verifyRecovery(File file, Directory? packages) async {
    if (!await file.exists() || await file.length() == 0) {
      throw const DatabaseRecoveryRequired();
    }
    Future<void> check(Database db) async {
      await _validateConnection(db, schemaVersion);
      if (packages != null) await _validateAssets(db, packages);
    }

    try {
      final probe = await factory.openDatabase(
        file.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        final version = await probe.getVersion();
        if (version < 1 || version > schemaVersion) {
          throw const DatabaseRecoveryRequired();
        }
        if (version == schemaVersion) {
          await check(probe);
          return;
        }
      } finally {
        await probe.close();
      }
    } on DatabaseException {
      // Older SQLite engines cannot read WAL databases in read-only mode.
      // Try recovery on a disposable copy while leaving the original intact.
    }

    // Validate legacy tables and archived image references using the same
    // migrations as a restore. The original stays at its installed version.
    final work = await workRoot.createTemp('gotit-recovery-');
    try {
      final copy = p.join(work.path, 'quiz.db');
      await file.copy(copy);
      for (final suffix in ['-wal', '-journal']) {
        final sidecar = File('${file.path}$suffix');
        if (await sidecar.exists()) await sidecar.copy('$copy$suffix');
      }
      final db = await factory.openDatabase(
        copy,
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: schemaVersion,
          onConfigure: (db) async {
            final version = await db.getVersion();
            if (version < 1 || version > schemaVersion) {
              throw const DatabaseRecoveryRequired();
            }
            await _configureStaging(db);
          },
          onUpgrade: migrator.migrate,
        ),
      );
      try {
        await check(db);
      } finally {
        await db.close();
      }
    } finally {
      await _discard(work);
    }
  }

  Future<BackupExportResult> exportTo(
    File destination, {
    int? bookId,
    void Function(BackupPhase phase, double? progress)? onProgress,
  }) async {
    Directory? workingDirectory;
    Directory? outputDirectory;
    try {
      workingDirectory = await workRoot.createTemp('gotit-export-');
      onProgress?.call(BackupPhase.creatingSnapshot, 0.05);
      final snapshot = File(p.join(workingDirectory.path, 'quiz.db'));
      if (bookId == null) {
        await _createSnapshot(snapshot);
      } else {
        await _createBankSnapshot(snapshot, bookId);
      }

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
        // Full snapshots use VACUUM INTO, which copies logically incomplete
        // rows too. Check them before presenting a backup as recoverable.
        if (bookId == null) await _validateConnection(db, schemaVersion);
        if (bookId != null) await _validateBankContents(db);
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
        if (bookId != null && (bookCount != 1 || hashes.length != 1)) {
          throw StateError('A bank export must reference exactly one package.');
        }
      } finally {
        await db.close();
      }

      final manifest = BackupManifest(
        isSingleBank: bookId != null,
        schemaVersion: schemaVersion,
        appVersion: appVersion,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        databaseSha256: digest,
        bookCount: bookCount,
        questionCount: questionCount,
      );

      onProgress?.call(BackupPhase.packingArchive, 0.45);
      await destination.parent.create(recursive: true);
      // Keep the previous export intact until all bytes have been written.
      // Stage beside the destination so publishing is a same-volume rename.
      outputDirectory = await destination.parent.createTemp('gotit-output-');
      final archiveFile = File(p.join(outputDirectory.path, 'library.zip'));
      final packed = <String, int>{};
      final encoder = ZipFileEncoder();
      var encoderCreated = false;
      try {
        encoder.create(archiveFile.path);
        encoderCreated = true;
        final metadata = ArchiveFile.string(
          'manifest.json',
          jsonEncode(manifest.toJson()),
        );
        var entryCount = 2;
        var unpackedBytes = metadata.size + await snapshot.length();
        _checkLimits(entryCount, unpackedBytes);
        encoder.addArchiveFile(metadata);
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
            ++entryCount;
            final bytes = await entity.length();
            unpackedBytes += bytes;
            _checkLimits(entryCount, unpackedBytes);
            final relative = p
                .relative(entity.path, from: assetDirectory.path)
                .replaceAll(r'\', '/');
            final name = 'packages/$hash/$relative';
            await encoder.addFile(entity, name);
            packed[name] = bytes;
          }
          onProgress?.call(
            BackupPhase.packingAssets,
            0.45 + 0.45 * ((index + 1) / total),
          );
        }
      } finally {
        if (encoderCreated) await encoder.close();
      }

      if (await archiveFile.length() > maxArchiveBytes) {
        throw const BackupException(
          'Backup exceeds the maximum archive size.',
          kind: BackupFailure.sizeLimit,
        );
      }
      // Only count files the encoder picked up. A directory can disappear
      // between the SQLite snapshot and the walk of the package tree.
      final contents = await factory.openDatabase(
        snapshot.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        await BackupAssetValidator.validatePacked(contents, packed);
      } finally {
        await contents.close();
      }
      onProgress?.call(BackupPhase.complete, 1);
      await archiveFile.rename(destination.path);
      return BackupExportResult(destination, manifest);
    } on BackupAssetException {
      throw const BackupException(
        'Missing or empty question bank assets.',
        kind: BackupFailure.missingAssets,
      );
    } on BackupException catch (error) {
      if (error.kind == BackupFailure.invalidArchive) {
        throw const BackupException(
          'The local library is inconsistent.',
          kind: BackupFailure.inconsistentLibrary,
        );
      }
      rethrow;
    } catch (error) {
      throw BackupException(
        'Backup export failed: $error',
        kind: BackupFailure.exportFailed,
      );
    } finally {
      await _discard(outputDirectory);
      await _discard(workingDirectory);
    }
  }

  Future<BackupRestoreResult> restoreFrom(
    File backup, {
    Future<bool> Function(String name, bool exists)? confirmBank,
    Future<bool> Function()? confirmLibrary,
    void Function(BackupPhase phase, double? progress)? onProgress,
  }) async {
    Directory? workingDirectory;
    try {
      if (!await backup.exists()) {
        throw const BackupException('Backup file does not exist.');
      }
      if (await backup.length() > maxArchiveBytes) {
        throw const BackupException(
          'Backup exceeds the maximum archive size.',
          kind: BackupFailure.sizeLimit,
        );
      }

      workingDirectory = await workRoot.createTemp('gotit-restore-');
      final staged = Directory(p.join(workingDirectory.path, 'staged'));
      await staged.create(recursive: true);
      onProgress?.call(BackupPhase.readingArchive, 0.05);
      final backupPath = backup.path;
      final stagedPath = staged.path;
      await Isolate.run(
        () => _extractArchive(backupPath, stagedPath),
        debugName: 'backup-restore',
      );

      final manifestFile = File(p.join(staged.path, 'manifest.json'));
      if (!await manifestFile.exists()) {
        throw const BackupException('Backup is missing manifest.json.');
      }
      final BackupManifest manifest;
      try {
        final json = jsonDecode(await manifestFile.readAsString());
        if (json is Map &&
            (json['format'] == BackupManifest.formatName ||
                json['format'] == BackupManifest.bankFormatName) &&
            json['version'] is int &&
            json['version'] != BackupManifest.formatVersion) {
          throw const BackupException(
            'Unsupported backup format version.',
            kind: BackupFailure.unsupportedVersion,
          );
        }
        manifest = BackupManifest.fromJson(json);
      } on FormatException catch (error) {
        throw BackupException(error.message);
      }

      if (manifest.schemaVersion < 1 ||
          manifest.schemaVersion > schemaVersion) {
        throw BackupException(
          'This backup uses database schema v${manifest.schemaVersion}; '
          'this build supports v1 to v$schemaVersion. Update the app to '
          'restore it.',
          kind: BackupFailure.unsupportedVersion,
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
      if (manifest.schemaVersion < schemaVersion) {
        await _validateDatabase(stagedDatabase, manifest.schemaVersion);
        await _upgradeStagedDatabase(stagedDatabase);
      }
      await _validateDatabase(
        stagedDatabase,
        schemaVersion,
        manifest: manifest,
      );

      await _requireEmptyWal(stagedDatabase.path);
      File install = stagedDatabase;
      if (manifest.isSingleBank) {
        install = await _stageBankRestore(
          stagedDatabase,
          confirmBank,
          onProgress,
        );
      } else if (confirmLibrary != null && !await confirmLibrary()) {
        throw const BackupException('Cancelled', kind: BackupFailure.cancelled);
      }
      onProgress?.call(BackupPhase.installingBackup, 0.7);
      await _install(staged, install);

      // An observer cannot cancel or undo a committed restore.
      try {
        onProgress?.call(BackupPhase.restoreComplete, 1);
      } catch (_) {
        // The UI must still refresh the library after a successful commit.
      }
      return BackupRestoreResult(manifest);
    } on BackupException {
      rethrow;
    } on FileSystemException catch (error) {
      throw BackupException(
        'Backup storage is unavailable: $error',
        kind: BackupFailure.installFailed,
      );
    } catch (error) {
      throw BackupException('Restore failed: $error');
    } finally {
      await _discard(workingDirectory);
    }
  }

  static Future<void> _discard(Directory? directory) async {
    try {
      await directory?.delete(recursive: true);
    } on FileSystemException {
      // Cleanup must never change the outcome of the operation.
    }
  }

  /// A fresh database contains only the requested rows. It has no free
  /// pages, WAL frames, or unrelated tables from the learner's live file.
  Future<void> _createBankSnapshot(File file, int bookId) async {
    final target = await factory.openDatabase(
      file.path,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: schemaVersion,
        onConfigure: _configureStaging,
        onCreate: (db, _) => AppDatabase.createSchema(db),
      ),
    );
    try {
      final live = await liveDatabase();
      await live.transaction(
        (source) =>
            BankTransfer.copy(source: source, target: target, bookId: bookId),
      );
      await _validateConnection(target, schemaVersion);
    } finally {
      await target.close();
    }
    await _requireEmptyWal(file.path);
  }

  static Future<void> _configureStaging(Database db) async {
    await db.rawQuery('PRAGMA foreign_keys = ON');
    await db.rawQuery('PRAGMA journal_mode = DELETE');
  }

  /// Merge into a copy, then use the full restore journal to switch the
  /// database and assets together. No imported schema runs on the live DB.
  Future<File> _stageBankRestore(
    File incoming,
    Future<bool> Function(String, bool)? confirm,
    void Function(BackupPhase, double?)? onProgress,
  ) async {
    final source = await factory.openDatabase(
      incoming.path,
      options: OpenDatabaseOptions(singleInstance: false, readOnly: true),
    );
    try {
      final rows = await source.query('books', limit: 2);
      final hashes = await AppDatabase.referencedPackages(source);
      if (rows.length != 1 ||
          hashes.length != 1 ||
          hashes.single != rows.single['contentHash']) {
        throw const BackupException('Inconsistent question bank backup.');
      }
      final book = Book.fromMap(rows.single);
      final assets = Directory(p.join(incoming.parent.path, 'packages'));
      if (await assets.exists()) {
        await for (final entry in assets.list(followLinks: false)) {
          if (entry is! Directory ||
              p.basename(entry.path) != book.contentHash) {
            throw const BackupException('Unexpected package in bank backup.');
          }
        }
      }
      final existing = await (await liveDatabase()).query(
        'books',
        where: 'contentHash = ?',
        whereArgs: [book.contentHash],
      );
      final local = existing.isEmpty ? null : Book.fromMap(existing.single);
      onProgress?.call(BackupPhase.validatingDatabase, 0.5);
      if (confirm == null ||
          !await confirm(
            local?.displayName ?? book.displayName,
            local != null,
          )) {
        throw const BackupException('Cancelled', kind: BackupFailure.cancelled);
      }
      onProgress?.call(BackupPhase.validatingDatabase, 0.55);
      final merged = File(p.join(incoming.parent.path, 'merged.db'));
      await _createSnapshot(merged);
      final target = await factory.openDatabase(
        merged.path,
        options: OpenDatabaseOptions(
          singleInstance: false,
          onConfigure: _configureStaging,
        ),
      );
      try {
        final restoredId = await BankTransfer.copy(
          source: source,
          target: target,
          bookId: book.id,
          replace: local != null,
        );
        await _validateConnection(target, schemaVersion);
        await _mergeBankAssets(
          target,
          assets,
          book.contentHash,
          restoredId,
          onProgress,
        );
      } finally {
        await target.close();
      }
      await _requireEmptyWal(merged.path);
      return merged;
    } finally {
      await source.close();
    }
  }

  /// Build the new package tree entirely in staging. Only a surviving test
  /// can still own files from a previous instance of the restored bank.
  Future<void> _mergeBankAssets(
    Database target,
    Directory assets,
    String hash,
    int restoredId,
    void Function(BackupPhase, double?)? onProgress,
  ) async {
    if (!await packagesRoot.exists()) return;
    final retained = await AppDatabase.referencedPackages(target);
    final shared = await target.query(
      'study_sessions',
      columns: ['id'],
      where: 'testPackageHash = ? AND (bookId IS NULL OR bookId <> ?)',
      whereArgs: [hash, restoredId],
      limit: 1,
    );
    if (shared.isEmpty) retained.remove(hash);

    await for (final folder in packagesRoot.list(followLinks: false)) {
      if (folder is! Directory) continue;
      final name = p.basename(folder.path);
      final pending = name == '.pending';
      if (!pending) {
        // Exclude abandoned staging trees and unreferenced packages.
        if (!retained.contains(name)) continue;
        await Directory(p.join(assets.path, name)).create(recursive: true);
      }
      await for (final file in folder.list(
        recursive: !pending,
        followLinks: false,
      )) {
        if (file is! File) continue;
        if (pending) {
          // Startup may still need to roll back other unfinished imports.
          // The restored bank supersedes its own marker, including when
          // it is text-only and legitimately has no package directory.
          final marker = p.basename(file.path);
          if (marker == hash || !retained.contains(marker)) continue;
        }
        onProgress?.call(BackupPhase.validatingDatabase, 0.65);
        final relative = p.relative(file.path, from: packagesRoot.path);
        final destination = File(p.join(assets.path, relative));
        if (await destination.exists()) {
          if (await file.length() != await destination.length() ||
              await _sha256File(file) != await _sha256File(destination)) {
            throw const BackupException('Conflicting shared package assets.');
          }
          continue;
        }
        await destination.parent.create(recursive: true);
        await file.copy(destination.path);
      }
    }
  }

  Future<void> _createSnapshot(File snapshot) async {
    final db = await liveDatabase();
    final rows = await db.rawQuery('SELECT sqlite_version()');
    final version = (rows.single.values.single as String).split('.');
    final major = int.parse(version[0]);
    final minor = int.parse(version[1]);
    if (major > 3 || (major == 3 && minor >= 27)) {
      final escaped = snapshot.path.replaceAll("'", "''");
      await db.execute("VACUUM INTO '$escaped';");
      return;
    }

    // Older Android releases ship SQLite without VACUUM INTO. Checkpoint and
    // close under the same exclusive operation used by restore. Compact only
    // the offline copy, so free pages never enter the archive.
    await _checkpoint(db);
    try {
      await closeDatabase();
      await _requireEmptyWal(databasePath);
      await File(databasePath).copy(snapshot.path);
    } finally {
      try {
        await reopenDatabase();
      } catch (error) {
        throw BackupException(
          'Could not reopen library after export: $error',
          kind: BackupFailure.recoveryRequired,
        );
      }
    }
    final offline = await factory.openDatabase(
      snapshot.path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await offline.rawQuery('PRAGMA journal_mode = DELETE;');
      await offline.execute('VACUUM;');
    } finally {
      await offline.close();
    }
    await _requireEmptyWal(snapshot.path);
  }

  static Future<void> _checkpoint(Database db) async {
    final result = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
    final row = result.single;
    if (row['busy'] != 0 || row['log'] != row['checkpointed']) {
      throw StateError('SQLite checkpoint did not complete.');
    }
  }

  static Future<void> _requireEmptyWal(String path) async {
    final wal = File('$path-wal');
    if (await wal.exists() && await wal.length() > 0) {
      throw StateError('SQLite still has outstanding WAL frames.');
    }
  }

  Future<void> _install(Directory staged, File stagedDatabase) async {
    final journal = RestoreJournal(databasePath, packagesRoot);
    if (await journal.pending) {
      throw const BackupException(
        'A previous restore is still pending.',
        kind: BackupFailure.recoveryRequired,
      );
    }

    try {
      await _checkpoint(await liveDatabase());
      await journal.prepare();
    } catch (error) {
      throw BackupException(
        'Could not prepare restore: $error',
        kind: BackupFailure.installFailed,
      );
    }

    try {
      await closeDatabase();
      await _requireEmptyWal(databasePath);
      await journal.install(
        stagedDatabase,
        Directory(p.join(staged.path, 'packages')),
      );
      await reopenDatabase();
      await _validateConnection(await liveDatabase(), schemaVersion);
      await journal.commit();
    } catch (error) {
      try {
        await closeDatabase();
        await journal.rollBack();
        await reopenDatabase();
      } catch (recoveryError) {
        throw BackupException(
          'Restore interrupted: $error. Recovery failed: $recoveryError',
          kind: BackupFailure.recoveryRequired,
        );
      }
      throw BackupException(
        'Could not install backup: $error',
        kind: BackupFailure.installFailed,
      );
    }

    // Never enter rollback after commit, even if cleanup is interrupted.
    await journal.cleanUp();
  }

  static void _extractArchive(String backupPath, String stagedPath) {
    final input = InputFileStream(backupPath);
    try {
      final decoder = ZipDecoder();
      final archive = decoder.decodeStream(input, verify: true);
      // The decoder coalesces duplicate paths. Validate against the original
      // headers too, so no later entry can silently replace a previous one.
      if (archive.length != decoder.directory.fileHeaders.length) {
        throw const BackupException('Duplicate paths in backup.');
      }
      _validateArchive(archive);
      for (final file in archive.files) {
        if (!file.isFile) continue;
        final out = File(p.join(stagedPath, file.name.replaceAll(r'\', '/')));
        if (!p.isWithin(stagedPath, out.path)) {
          throw const BackupException('Backup entry escapes staging root.');
        }
        out.parent.createSync(recursive: true);
        final stream = OutputFileStream(out.path);
        try {
          file.writeContent(stream);
        } finally {
          stream.closeSync();
        }
      }
    } finally {
      input.closeSync();
    }
  }

  /// Apply the same bounds in both directions so every export fits the
  /// reader's limits, even when a large library compresses extremely well.
  static void _checkLimits(int entries, int bytes) {
    if (entries > maxEntries) {
      throw const BackupException(
        'Backup contains too many entries.',
        kind: BackupFailure.sizeLimit,
      );
    }
    if (bytes > maxTotalBytes) {
      throw const BackupException(
        'Backup uncompressed size is too large.',
        kind: BackupFailure.sizeLimit,
      );
    }
  }

  static void _validateArchive(Archive archive) {
    var total = 0;
    final names = <String>{};
    for (final file in archive.files) {
      final name = file.name.replaceAll(r'\', '/');
      final parts = p.posix.split(name);
      // Do not extract sidecars (e.g. quiz.db-wal) next to the digest-checked
      // database or import journals under packages/.pending.
      final rootFile =
          file.isFile && (name == 'manifest.json' || name == 'quiz.db');
      final packageEntry =
          parts.isNotEmpty &&
          parts.first == 'packages' &&
          (parts.length == 1 || AppDatabase.validPackageId(parts[1])) &&
          (!file.isFile || parts.length >= 3);
      if ((!rootFile && !packageEntry) ||
          file.isSymbolicLink ||
          parts.contains('..') ||
          parts.contains('.') ||
          !names.add(p.posix.normalize(name))) {
        throw BackupException(
          'Backup contains an unsafe path: "${file.name}".',
        );
      }
      total += file.size;
      _checkLimits(archive.length, total);
    }
    if (!names.containsAll({'manifest.json', 'quiz.db'})) {
      throw const BackupException(
        'Backup requires manifest.json and quiz.db at its root.',
      );
    }
  }

  // Passage rows are containers. The book count covers answerable items,
  // while manifest.questionCount counts all stored rows.
  static Future<void> _validateBankContents(Database db) async {
    final counts = await db.rawQuery('''
      SELECT b.totalQuestions, COUNT(q.id) AS answerable
      FROM books b LEFT JOIN questions q
        ON q.bookId = b.id AND q.questionType <> 'passage'
      GROUP BY b.id
    ''');
    if (counts.length != 1 ||
        counts.single['answerable'] == 0 ||
        counts.single['totalQuestions'] != counts.single['answerable']) {
      throw const BackupException('Incomplete question bank.');
    }
  }

  static Future<void> _validateAssets(Database db, Directory assets) async {
    try {
      await BackupAssetValidator.validate(db, assets);
    } on BackupAssetException {
      throw const BackupException(
        'Missing or invalid question bank assets.',
        kind: BackupFailure.missingAssets,
      );
    }
  }

  Future<void> _validateDatabase(
    File database,
    int expectedVersion, {
    BackupManifest? manifest,
  }) async {
    // Older SQLite releases cannot open a WAL database read-only. The path
    // is app-owned and no schema callbacks run here.
    final db = await factory.openDatabase(
      database.path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await _validateConnection(db, expectedVersion);
      if (manifest != null) {
        if (manifest.isSingleBank) await _validateBankContents(db);
        // Older library exports did not require both counts.
        if (manifest.isSingleBank || manifest.schemaVersion >= 5) {
          final counts = (await db.rawQuery('''
            SELECT (SELECT COUNT(*) FROM books) AS banks,
                   (SELECT COUNT(*) FROM questions) AS questions
          ''')).single;
          if (counts['banks'] != manifest.bookCount ||
              counts['questions'] != manifest.questionCount) {
            throw const BackupException('Backup record counts do not match.');
          }
        }
        await _validateAssets(
          db,
          Directory(p.join(database.parent.path, 'packages')),
        );
      }
    } finally {
      await db.close();
    }
  }

  Future<void> _validateConnection(Database db, int expectedVersion) async {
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
    if (expectedVersion == schemaVersion) {
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table'",
      );
      final present = tables.map((row) => row['name']).toSet();
      if (!present.containsAll(AppDatabase.tablesInDropOrder)) {
        throw const BackupException(
          'Backup is missing required database tables.',
        );
      }
      if ((await db.rawQuery('PRAGMA foreign_key_check;')).isNotEmpty) {
        throw const BackupException('Backup has broken foreign keys.');
      }
      if (schemaVersion >= 5 && !await RoundStorage.isConsistent(db)) {
        throw const BackupException('Backup has inconsistent practice rounds.');
      }
    }
  }

  /// Runs the same migrations an app upgrade runs, on the staged copy only,
  /// so a failure leaves the live database untouched.
  Future<void> _upgradeStagedDatabase(File database) async {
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
      await _checkpoint(db);
    } finally {
      await db.close();
    }
  }

  static Future<String> _sha256File(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }
}
