import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ezp/ezp.dart';
import 'package:path/path.dart' as p;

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

/// Decodes an `.ezp` archive with [EzpReader] and extracts its assets into a
/// private staging directory, all off the UI isolate.
///
/// Format parsing, validation, hashing, and archive-safety limits belong to
/// `package:ezp`; this class owns only the app's staging protocol
/// (ADR-0011). The returned [PreparedImport] points at the staging directory.
/// The caller owns that directory: it either renames it to the content-hash
/// package directory after the database commit, or deletes it on failure.
class PackagePreparer {
  /// Archive ceilings applied to user-supplied files.
  final EzpLimits limits;

  const PackagePreparer({this.limits = const EzpLimits()});

  Future<PackagePreparationResult> prepare({
    required Uint8List bytes,
    required Directory packagesRoot,
  }) async {
    final transferable = TransferableTypedData.fromList([bytes]);
    final rootPath = packagesRoot.path;
    final limits = this.limits;
    return Isolate.run(
      () => _prepareInIsolate(transferable, rootPath, limits),
      debugName: 'ezp-import',
    );
  }

  static PackagePreparationResult _prepareInIsolate(
    TransferableTypedData transferable,
    String packagesRootPath,
    EzpLimits limits,
  ) {
    try {
      final archive = EzpReader(limits: limits)
          .read(transferable.materialize().asUint8List());
      return PackagePreparationResult.success(
        _stage(archive, packagesRootPath),
      );
    } on PackageFormatException catch (error) {
      return PackagePreparationResult.failure(error.summary, error.issues);
    } on EzpArchiveException catch (error) {
      return PackagePreparationResult.failure(error.message);
    } on PackagePreparationException catch (error) {
      return PackagePreparationResult.failure(error.message);
    } catch (error) {
      return PackagePreparationResult.failure('Import failed: $error');
    }
  }

  static PreparedImport _stage(EzpArchive archive, String packagesRootPath) {
    final staging = Directory(
      p.join(packagesRootPath, '.staging', archive.contentHash),
    );
    if (staging.existsSync()) {
      staging.deleteSync(recursive: true);
    }
    staging.createSync(recursive: true);

    for (final asset in archive.assets) {
      final output = File(p.joinAll([staging.path, ...asset.path.split('/')]));
      if (!p.isWithin(staging.path, output.path)) {
        throw PackagePreparationException(
          'Package contains an unsafe path: "${asset.path}".',
        );
      }
      output.parent.createSync(recursive: true);
      output.writeAsBytesSync(asset.bytes, flush: true);
    }

    return PreparedImport(
      contentHash: archive.contentHash,
      package: archive.package,
      stagingPath: staging.path,
      hasAssets: archive.hasAssets,
    );
  }
}
