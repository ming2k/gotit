import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../data/database/app_database.dart';

/// Resolves every filesystem location the application owns.
///
/// Path policy is platform-specific and must never leak into repositories,
/// services, or widgets:
///
/// * Mobile keeps the historical layout (SQLite's databases directory and
///   `Documents/packages`) so existing installations need no migration.
/// * Desktop stores everything under the OS application-support directory
///   (`getApplicationSupportDirectory()`) because `Documents` is user-visible
///   and the current working directory is not stable across launches.
abstract interface class AppPaths {
  /// Absolute path of the live SQLite database file.
  Future<String> databaseFile();

  /// Root that owns content-hash package asset directories.
  Future<Directory> packagesRoot();

  /// Scratch space for atomic export/restore staging.
  Future<Directory> workRoot();

  /// Directory that holds rotating diagnostic logs.
  Future<Directory> diagnosticsRoot();
}

/// Android/iOS path policy. Deliberately unchanged from the pre-desktop layout.
class MobileAppPaths implements AppPaths {
  const MobileAppPaths();

  @override
  Future<String> databaseFile() async {
    final databasesPath = await getDatabasesPath();
    return p.join(databasesPath, AppDatabase.databaseName);
  }

  @override
  Future<Directory> packagesRoot() async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(p.join(documents.path, 'packages'));
  }

  @override
  Future<Directory> workRoot() => getTemporaryDirectory();

  @override
  Future<Directory> diagnosticsRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'diagnostics'));
  }
}

/// Desktop (Windows/macOS) path policy.
///
/// All mutable application state lives under a single support root:
///
/// ```text
/// <application-support>/<application-id>/
///   db/quiz.db
///   db/quiz.db-wal
///   packages/<content-hash>/...
///   diagnostics/crash.log
/// ```
class DesktopAppPaths implements AppPaths {
  const DesktopAppPaths();

  Future<Directory> _supportRoot() => getApplicationSupportDirectory();

  @override
  Future<String> databaseFile() async {
    final support = await _supportRoot();
    return p.join(support.path, 'db', AppDatabase.databaseName);
  }

  @override
  Future<Directory> packagesRoot() async {
    final support = await _supportRoot();
    return Directory(p.join(support.path, 'packages'));
  }

  @override
  Future<Directory> workRoot() => getTemporaryDirectory();

  @override
  Future<Directory> diagnosticsRoot() async {
    final support = await _supportRoot();
    return Directory(p.join(support.path, 'diagnostics'));
  }
}

/// In-memory/test path policy rooted at a caller-owned temporary directory.
class DirectoryAppPaths implements AppPaths {
  final Directory root;

  const DirectoryAppPaths(this.root);

  @override
  Future<String> databaseFile() async =>
      p.join(root.path, 'db', AppDatabase.databaseName);

  @override
  Future<Directory> packagesRoot() async =>
      Directory(p.join(root.path, 'packages'));

  @override
  Future<Directory> workRoot() async => Directory(p.join(root.path, 'work'));

  @override
  Future<Directory> diagnosticsRoot() async =>
      Directory(p.join(root.path, 'diagnostics'));
}
