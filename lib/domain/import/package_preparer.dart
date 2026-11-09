import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'import_issue.dart';
import 'import_validator.dart';
import 'parsed_package.dart';

class PackagePreparationException implements Exception {
  final String message;

  const PackagePreparationException(this.message);

  @override
  String toString() => message;
}

class PreparedImport {
  final String contentHash;
  final ParsedPackage package;
  final String stagingPath;
  final bool hasAssets;

  const PreparedImport({
    required this.contentHash,
    required this.package,
    required this.stagingPath,
    required this.hasAssets,
  });
}

/// Serializable result crossing the isolate boundary.
///
/// Errors are returned as data rather than thrown so validation issues survive
/// the isolate boundary instead of degrading into an opaque `RemoteError`.
class PackagePreparationResult {
  final PreparedImport? prepared;
  final String? errorMessage;
  final List<ImportIssue> issues;

  const PackagePreparationResult._(
    this.prepared,
    this.errorMessage,
    this.issues,
  );

  factory PackagePreparationResult.success(PreparedImport prepared) =>
      PackagePreparationResult._(prepared, null, const []);

  factory PackagePreparationResult.failure(
    String message, [
    List<ImportIssue> issues = const [],
  ]) => PackagePreparationResult._(null, message, issues);

  bool get isSuccess => prepared != null;
}

/// Parses, validates, hashes, and extracts an `.ezp` archive off the UI isolate.
///
/// The returned [PreparedImport] points at a private staging directory. The
/// caller owns that directory: it either renames it to the content-hash package
/// directory after the database commit, or deletes it on failure.
class PackagePreparer {
  static const int maxArchiveBytes = 100 * 1024 * 1024;
  static const int maxEntries = 5000;
  static const int maxEntryBytes = 50 * 1024 * 1024;
  static const int maxTotalBytes = 200 * 1024 * 1024;

  const PackagePreparer();

  Future<PackagePreparationResult> prepare({
    required Uint8List bytes,
    required Directory packagesRoot,
  }) async {
    final transferable = TransferableTypedData.fromList([bytes]);
    final rootPath = packagesRoot.path;
    return Isolate.run(
      () => _prepareInIsolate(transferable, rootPath),
      debugName: 'ezp-import',
    );
  }

  static PackagePreparationResult _prepareInIsolate(
    TransferableTypedData transferable,
    String packagesRootPath,
  ) {
    try {
      return PackagePreparationResult.success(
        _prepareValidated(transferable, packagesRootPath),
      );
    } on PackageFormatException catch (error) {
      return PackagePreparationResult.failure(error.summary, error.issues);
    } on PackagePreparationException catch (error) {
      return PackagePreparationResult.failure(error.message);
    } catch (error) {
      return PackagePreparationResult.failure('Import failed: $error');
    }
  }

  static PreparedImport _prepareValidated(
    TransferableTypedData transferable,
    String packagesRootPath,
  ) {
    final bytes = transferable.materialize().asUint8List();
    if (bytes.lengthInBytes > maxArchiveBytes) {
      throw PackagePreparationException(
        'Package is too large (limit ${_mb(maxArchiveBytes)} MB).',
      );
    }

    final contentHash = sha256.convert(bytes).toString();
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (error) {
      throw PackagePreparationException('Invalid ZIP archive: $error');
    }

    final safetyIssue = _checkArchiveSafety(archive);
    if (safetyIssue != null) {
      throw PackagePreparationException(safetyIssue);
    }

    final dataFile = _locateDataFile(archive);
    if (dataFile == null) {
      throw const PackagePreparationException(
        'Invalid package: a single data.json at the archive root is required.',
      );
    }

    final String decoded;
    try {
      decoded = utf8.decode(dataFile.content as List<int>);
    } catch (error) {
      throw PackagePreparationException('data.json is not valid UTF-8: $error');
    }

    final dynamic raw;
    try {
      raw = jsonDecode(decoded);
    } catch (error) {
      throw PackagePreparationException('data.json is not valid JSON: $error');
    }
    if (raw is! Map) {
      throw const PackagePreparationException(
        'data.json must be a JSON object.',
      );
    }

    final parsedPackage = PackageValidator.parse(
      Map<String, dynamic>.from(raw),
    );

    final staging = Directory(
      p.join(packagesRootPath, '.staging', contentHash),
    );
    if (staging.existsSync()) {
      staging.deleteSync(recursive: true);
    }
    staging.createSync(recursive: true);

    var hasAssets = false;
    for (final file in archive.files) {
      if (!file.isFile || file == dataFile) continue;
      final relative = p.normalize(file.name.replaceAll(r'\', '/'));
      if (!_isSafeEntryName(relative)) continue;
      final output = File(p.join(staging.path, relative));
      if (!p.isWithin(staging.path, output.path)) continue;
      output.parent.createSync(recursive: true);
      output.writeAsBytesSync(file.content as List<int>, flush: true);
      hasAssets = true;
    }

    return PreparedImport(
      contentHash: contentHash,
      package: parsedPackage,
      stagingPath: staging.path,
      hasAssets: hasAssets,
    );
  }

  static String? _checkArchiveSafety(Archive archive) {
    if (archive.files.length > maxEntries) {
      return 'Package contains too many files (limit $maxEntries).';
    }
    var total = 0;
    for (final file in archive.files) {
      if (file.size > maxEntryBytes) {
        return 'File "${file.name}" exceeds the ${_mb(maxEntryBytes)} MB limit.';
      }
      total += file.size;
      if (total > maxTotalBytes) {
        return 'Package uncompressed size exceeds the ${_mb(maxTotalBytes)} MB limit.';
      }
      if (file.isFile && !_isSafeEntryName(file.name)) {
        return 'Package contains an unsafe path: "${file.name}".';
      }
    }
    return null;
  }

  static ArchiveFile? _locateDataFile(Archive archive) {
    final namedData = archive.files
        .where(
          (file) =>
              p.basename(file.name.replaceAll(r'\', '/')).toLowerCase() ==
              'data.json',
        )
        .toList();
    if (namedData.isEmpty) return null;
    final rootData = namedData
        .where(
          (file) => p.normalize(file.name.replaceAll(r'\', '/')) == 'data.json',
        )
        .toList();
    if (rootData.length != 1 || namedData.length != rootData.length) {
      return null;
    }
    return rootData.first;
  }

  static bool _isSafeEntryName(String name) {
    if (name.isEmpty) return false;
    final normalized = p.normalize(name.replaceAll(r'\', '/'));
    if (p.isAbsolute(normalized)) return false;
    if (normalized == '..' || normalized.startsWith('../')) return false;
    return true;
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(0);
}
