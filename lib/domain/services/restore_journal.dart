import 'dart:io';

import 'package:path/path.dart' as p;

/// Owns the two live roots while SQLite is closed. Every swap uses the same
/// rollback routine on failure and after a process restart. Marker removal is
/// the commit point. Leftovers from a committed restore are never authoritative
/// while a live root exists.
final class RestoreJournal {
  final File _database;
  final Directory _packages;
  final File _previousDatabase;
  final Directory _previousPackages;
  final File _marker;

  RestoreJournal(String databasePath, Directory packages)
    : _database = File(databasePath),
      _packages = packages,
      _previousDatabase = File('$databasePath.pre-restore'),
      _previousPackages = Directory('${packages.path}.pre-restore'),
      _marker = File('$databasePath.restore-marker');

  Future<bool> get pending => _marker.exists();

  /// Called on startup before opening SQLite. Older releases may have left a
  /// rollback file without a marker. Use it only to fill a missing root.
  Future<void> recover({
    required Future<void> Function(File database, Directory? packages) verify,
  }) async {
    final interrupted = await pending;
    final savedDatabase = await _previousDatabase.exists();
    final savedPackages = await _previousPackages.exists();
    if (!interrupted && !savedDatabase && !savedPackages) return;
    await _requireStandalonePreviousDatabase();

    if (interrupted || (savedDatabase && !await _database.exists())) {
      // Rollback can itself have been interrupted after restoring either
      // root. Check the pair that will survive before replacing either one.
      await verify(
        savedDatabase ? _previousDatabase : _database,
        savedPackages ? _previousPackages : null,
      );
      if (!interrupted) await _marker.writeAsString('{}', flush: true);
      await rollBack();
      return;
    }

    // Cleanup removes the old database first. Even if only the old images
    // remain, prove the live library can use its own assets before deletion.
    final promoteAssets = savedPackages && !await _packages.exists();
    await verify(
      _database,
      savedPackages ? (promoteAssets ? _previousPackages : _packages) : null,
    );
    if (promoteAssets) await _previousPackages.rename(_packages.path);
    await cleanUp();
  }

  /// Complete all housekeeping before journaling. Otherwise an interruption
  /// could roll the library back to a stale copy from an earlier restore.
  Future<void> prepare() async {
    await _removePrevious();
    // A fresh library may have no packages directory. Giving it an empty one
    // lets rollback use the same rename protocol in every case.
    await _packages.create(recursive: true);
  }

  Future<void> install(File database, Directory packages) async {
    await _marker.writeAsString('{}', flush: true);
    await _removeSidecars();
    await _database.rename(_previousDatabase.path);
    await database.copy(_database.path);
    await _packages.rename(_previousPackages.path);
    if (await packages.exists()) {
      await _moveDirectory(packages, _packages);
    } else {
      await _packages.create();
    }
  }

  Future<void> commit() => _marker.delete();

  /// Each completed rename removes its source. This makes retries safe even
  /// when interrupted between the two renames or before marker removal.
  Future<void> rollBack() async {
    if (await _previousDatabase.exists()) await _restoreDatabase();
    if (!await _database.exists()) {
      throw const FileSystemException('Missing database during rollback.');
    }
    if (await _previousPackages.exists()) {
      if (await _packages.exists()) await _packages.delete(recursive: true);
      await _previousPackages.rename(_packages.path);
    }
    if (await pending) await _marker.delete();
  }

  Future<void> _restoreDatabase() async {
    await _requireStandalonePreviousDatabase();
    await _removeSidecars();
    // Rename directly over the partial copy on Android and iOS. Never unlink
    // the live database before the saved copy is known to be available.
    await _previousDatabase.rename(_database.path);
  }

  /// Installation checkpoints and closes SQLite before saving the original.
  /// A sidecar with data is unexpected. A probe could see committed changes
  /// in it that would disappear after renaming just the main file.
  Future<void> _requireStandalonePreviousDatabase() async {
    for (final suffix in const ['-wal', '-journal']) {
      final sidecar = File('${_previousDatabase.path}$suffix');
      if (await sidecar.exists() && await sidecar.length() > 0) {
        throw const FileSystemException(
          'Recovery database has pending changes.',
        );
      }
    }
  }

  Future<void> _removeSidecars() async {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final file = File('${_database.path}$suffix');
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> cleanUp() async {
    try {
      await _removePrevious();
    } on FileSystemException {
      // Retry on startup and require success before the next swap.
    }
  }

  Future<void> _removePrevious() async {
    await _requireStandalonePreviousDatabase();
    if (await _previousDatabase.exists()) await _previousDatabase.delete();
    if (await _previousPackages.exists()) {
      await _previousPackages.delete(recursive: true);
    }
  }

  /// Temporary storage and Documents may be on different mount points.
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
      // The caller disposes the staging directory after commit or rollback.
    }
  }
}
