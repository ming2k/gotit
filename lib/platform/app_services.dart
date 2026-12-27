import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/database/app_database.dart';
import '../data/security/secret_store.dart';
import 'app_capabilities.dart';
import 'app_paths.dart';
import 'file_dialog.dart';

/// Composition root for every platform-dependent dependency.
///
/// This is the **only** place in `lib/` that is allowed to branch on the
/// operating system. Everything below the composition root receives already
/// resolved ports, so domain, data, and UI code stays platform-agnostic and
/// testable.
class AppServices {
  final AppPaths paths;
  final AppCapabilities capabilities;
  final DatabaseFactory databaseFactory;
  final SecretStore secretStore;
  final AppDatabase database;
  final FileDialogPort fileDialog;
  final Future<ShareResult> Function(ShareParams) share;

  /// Human-readable platform name used in diagnostics and crash context.
  final String platformName;

  const AppServices({
    required this.paths,
    required this.capabilities,
    required this.databaseFactory,
    required this.secretStore,
    required this.database,
    required this.fileDialog,
    this.share = _share,
    required this.platformName,
  });
}

Future<ShareResult> _share(ShareParams params) =>
    SharePlus.instance.share(params);

/// Selects the database factory, path policy, capability set, and credential
/// backend for the current platform.
///
/// Must be called after `WidgetsFlutterBinding.ensureInitialized()` because the
/// path policy queries platform channels.
Future<AppServices> createAppServices() async {
  final isDesktop = !kIsWeb && (Platform.isWindows || Platform.isMacOS);

  final AppPaths paths;
  final AppCapabilities capabilities;
  final DatabaseFactory factory;

  if (isDesktop) {
    // Registers sqlite3 so `databaseFactoryFfi` can open on-disk databases.
    // The factory is injected explicitly; the process-wide `databaseFactory`
    // is deliberately left untouched.
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
    paths = const DesktopAppPaths();
    capabilities = AppCapabilities.desktop;
  } else {
    factory = sqflite.databaseFactory;
    paths = const MobileAppPaths();
    capabilities = AppCapabilities.mobile;
  }

  final database = AppDatabase(
    factory: factory,
    path: await paths.databaseFile(),
  );

  return AppServices(
    paths: paths,
    capabilities: capabilities,
    databaseFactory: factory,
    secretStore: const FlutterSecureSecretStore(),
    database: database,
    fileDialog: PlatformFileDialog(useNativeDialogs: isDesktop),
    platformName: Platform.operatingSystem,
  );
}
