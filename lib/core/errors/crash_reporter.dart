import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../platform/app_paths.dart';

final RegExp _secretPattern = RegExp(
  r'(sk-[A-Za-z0-9_-]{8,}|AIza[0-9A-Za-z_-]{20,}|Bearer\s+[A-Za-z0-9._-]{8,})',
);

String _redactSecrets(String value) =>
    value.replaceAll(_secretPattern, '[redacted]');

/// Application metadata attached to every diagnostic record.
class CrashContext {
  final String appVersion;
  final String buildNumber;
  final int schemaVersion;
  final String platform;

  const CrashContext({
    required this.appVersion,
    required this.buildNumber,
    required this.schemaVersion,
    required this.platform,
  });

  Map<String, dynamic> toJson() => {
    'appVersion': appVersion,
    'buildNumber': buildNumber,
    'schemaVersion': schemaVersion,
    'platform': platform,
  };

  static Future<CrashContext> load(
    int schemaVersion, {
    String? platform,
  }) async {
    var appVersion = 'unknown';
    var buildNumber = '0';
    try {
      final info = await PackageInfo.fromPlatform();
      appVersion = info.version;
      buildNumber = info.buildNumber;
    } catch (_) {
      // Package metadata can be unavailable in desktop/test sandboxes.
    }
    return CrashContext(
      appVersion: appVersion,
      buildNumber: buildNumber,
      schemaVersion: schemaVersion,
      platform: platform ?? Platform.operatingSystem,
    );
  }
}

/// Crash/error reporting port.
///
/// Implementations must never throw from [recordError] and must never include
/// credentials, prompts, question content, or backup data in a report.
abstract class CrashReporter {
  Future<void> initialize();

  void recordError(
    Object error,
    StackTrace? stack, {
    String? operation,
    bool fatal = false,
  });

  Future<void> recordBreadcrumb(String message);

  Future<File?> diagnosticsFile();

  Future<void> dispose();
}

/// Size-capped JSONL diagnostics that always work on-device.
class LocalCrashReporter implements CrashReporter {
  static const int maxBytes = 5 * 1024 * 1024;

  final CrashContext context;
  final AppPaths? paths;
  Future<void> _writeQueue = Future.value();
  File? _file;

  LocalCrashReporter(this.context, {this.paths});

  @override
  Future<void> initialize() async {
    final Directory directory;
    if (paths != null) {
      directory = await paths!.diagnosticsRoot();
    } else {
      final support = await getApplicationSupportDirectory();
      directory = Directory(p.join(support.path, 'diagnostics'));
    }
    await directory.create(recursive: true);
    _file = File(p.join(directory.path, 'crash.log'));
  }

  @override
  void recordError(
    Object error,
    StackTrace? stack, {
    String? operation,
    bool fatal = false,
  }) {
    final payload = {
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'fatal': fatal,
      'operation': operation == null ? null : _redactSecrets(operation),
      'error': _redactSecrets(error.toString()),
      'stack': stack == null ? null : _redactSecrets(stack.toString()),
      ...context.toJson(),
    };
    _append(jsonEncode(payload));
  }

  @override
  Future<void> recordBreadcrumb(String message) async {
    _append(
      jsonEncode({
        'timestamp': DateTime.now().toUtc().toIso8601String(),
        'breadcrumb': _redactSecrets(message),
        ...context.toJson(),
      }),
    );
  }

  void _append(String line) {
    final file = _file;
    if (file == null) return;
    _writeQueue = _writeQueue.then((_) async {
      try {
        if (await file.exists() && await file.length() > maxBytes) {
          final rotated = File('${file.path}.1');
          if (await rotated.exists()) await rotated.delete();
          await file.rename(rotated.path);
        }
        await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
      } catch (_) {
        // Diagnostics must never destabilize the application.
      }
    });
  }

  @override
  Future<File?> diagnosticsFile() async {
    await _writeQueue;
    return _file;
  }

  @override
  Future<void> dispose() async {
    await _writeQueue;
  }
}

/// Optional Sentry sink, enabled only when a DSN is injected at build time.
class SentryCrashReporter implements CrashReporter {
  final String dsn;
  final CrashContext context;
  final String environment;
  final String flavor;

  SentryCrashReporter({
    required this.dsn,
    required this.context,
    this.environment = kReleaseMode ? 'production' : 'development',
    this.flavor = 'prod',
  });

  @override
  Future<void> initialize() async {
    await SentryFlutter.init((options) {
      options
        ..dsn = dsn
        ..release = '${context.appVersion}+${context.buildNumber}'
        ..environment = environment
        ..tracesSampleRate = 0
        ..attachScreenshot = false
        ..sendDefaultPii = false
        ..debug = false;
    });
  }

  @override
  void recordError(
    Object error,
    StackTrace? stack, {
    String? operation,
    bool fatal = false,
  }) {
    final redacted = _redactSecrets(error.toString());
    final safeError = redacted == error.toString()
        ? error
        : Exception(redacted);
    Sentry.captureException(
      safeError,
      stackTrace: stack,
      withScope: (scope) {
        scope.setTag('schema_version', '${context.schemaVersion}');
        scope.setTag('platform', context.platform);
        scope.setTag('flavor', flavor);
        if (operation != null) scope.setTag('operation', operation);
        scope.level = fatal ? SentryLevel.fatal : SentryLevel.error;
      },
    );
  }

  @override
  Future<void> recordBreadcrumb(String message) async {
    await Sentry.addBreadcrumb(Breadcrumb(message: message));
  }

  @override
  Future<File?> diagnosticsFile() async => null;

  @override
  Future<void> dispose() async {}
}

class CompositeCrashReporter implements CrashReporter {
  final List<CrashReporter> reporters;

  const CompositeCrashReporter(this.reporters);

  @override
  Future<void> initialize() async {
    for (final reporter in reporters) {
      try {
        await reporter.initialize();
      } catch (_) {}
    }
  }

  @override
  void recordError(
    Object error,
    StackTrace? stack, {
    String? operation,
    bool fatal = false,
  }) {
    for (final reporter in reporters) {
      try {
        reporter.recordError(error, stack, operation: operation, fatal: fatal);
      } catch (_) {}
    }
  }

  @override
  Future<void> recordBreadcrumb(String message) async {
    for (final reporter in reporters) {
      try {
        await reporter.recordBreadcrumb(message);
      } catch (_) {}
    }
  }

  @override
  Future<File?> diagnosticsFile() async {
    for (final reporter in reporters) {
      final file = await reporter.diagnosticsFile();
      if (file != null) return file;
    }
    return null;
  }

  @override
  Future<void> dispose() async {
    for (final reporter in reporters) {
      try {
        await reporter.dispose();
      } catch (_) {}
    }
  }
}

Future<CrashReporter> createCrashReporter(
  CrashContext context, {
  AppPaths? paths,
  String? environment,
  String flavor = 'prod',
}) async {
  final local = LocalCrashReporter(context, paths: paths);
  const dsn = String.fromEnvironment('SENTRY_DSN');
  if (dsn.isEmpty) {
    await local.initialize();
    return local;
  }
  final reporter = CompositeCrashReporter([
    local,
    SentryCrashReporter(
      dsn: dsn,
      context: context,
      environment: environment ?? (kReleaseMode ? 'production' : 'development'),
      flavor: flavor,
    ),
  ]);
  await reporter.initialize();
  return reporter;
}
