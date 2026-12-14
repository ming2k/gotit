import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../model/parsed_package.dart';

/// A non-manifest file carried inside an `.ezp` archive (typically an image).
@immutable
final class EzpAsset {
  /// Normalised, archive-relative POSIX path, e.g. `images/cell.png`.
  final String path;

  /// Uncompressed file contents.
  final Uint8List bytes;

  /// Creates an asset.
  const EzpAsset(this.path, this.bytes);
}

/// The fully decoded and validated contents of an `.ezp` archive.
@immutable
final class EzpArchive {
  /// Lower-case hex SHA-256 of the archive bytes exactly as received.
  ///
  /// Identical files hash identically, which makes the hash a stable identity
  /// for idempotent imports.
  final String contentHash;

  /// The validated manifest.
  final ParsedPackage package;

  /// Every safe non-manifest file, sorted by [EzpAsset.path].
  final List<EzpAsset> assets;

  /// Creates a decoded archive.
  const EzpArchive({
    required this.contentHash,
    required this.package,
    required this.assets,
  });

  /// Whether the archive carries any asset besides the manifest.
  bool get hasAssets => assets.isNotEmpty;
}

/// The archive container is unusable: too large, not a ZIP, unsafe paths, or
/// no single root `data.json`. Manifest content errors are reported through
/// `PackageFormatException` instead.
final class EzpArchiveException implements Exception {
  /// Human-readable reason.
  final String message;

  /// Creates an exception with [message].
  const EzpArchiveException(this.message);

  @override
  String toString() => message;
}
