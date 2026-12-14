import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../archive/ezp_archive.dart';
import '../archive/ezp_reader.dart';
import '../model/parsed_package.dart';
import '../spec.dart';

/// What a CLI path argument resolved to.
enum PackageSourceKind {
  /// A packed `.ezp` archive (any file that is not `.json`).
  archive,

  /// A source directory containing `data.json` and assets.
  directory,

  /// A bare `data.json` (or any `.json`) manifest.
  manifest,
}

/// A loaded and validated package plus where it came from.
final class LoadedPackage {
  /// The resolved kind of input.
  final PackageSourceKind kind;

  /// The validated manifest.
  final ParsedPackage package;

  /// SHA-256 of the archive bytes; only set for [PackageSourceKind.archive].
  final String? contentHash;

  /// Archive-relative asset path → size in bytes.
  final Map<String, int> assets;

  /// Creates a loaded package.
  const LoadedPackage({
    required this.kind,
    required this.package,
    required this.assets,
    this.contentHash,
  });
}

/// Resolves a CLI path into a validated package.
///
/// Throws [PathNotFoundException] for a missing path, and lets
/// `EzpArchiveException` / `PackageFormatException` propagate for bad input.
LoadedPackage loadPackage(String path, {EzpReader reader = const EzpReader()}) {
  final type = FileSystemEntity.typeSync(path);
  switch (type) {
    case FileSystemEntityType.directory:
      final data = File(p.join(path, EzpSpec.dataFileName));
      if (!data.existsSync()) {
        throw EzpArchiveException(
          'Directory "$path" has no ${EzpSpec.dataFileName}.',
        );
      }
      return LoadedPackage(
        kind: PackageSourceKind.directory,
        package: reader.parseManifestBytes(data.readAsBytesSync()),
        assets: {
          for (final entry in collectAssets(Directory(path)).entries)
            entry.key: entry.value.lengthSync(),
        },
      );
    case FileSystemEntityType.file:
      if (p.extension(path).toLowerCase() == '.json') {
        return LoadedPackage(
          kind: PackageSourceKind.manifest,
          package: reader.parseManifestBytes(File(path).readAsBytesSync()),
          assets: const {},
        );
      }
      final archive = reader.read(
        Uint8List.fromList(File(path).readAsBytesSync()),
      );
      return LoadedPackage(
        kind: PackageSourceKind.archive,
        package: archive.package,
        contentHash: archive.contentHash,
        assets: {for (final a in archive.assets) a.path: a.bytes.length},
      );
    default:
      throw PathNotFoundException(
        path,
        const OSError('No such file or directory', 2),
      );
  }
}

/// Every packable asset under [root]: regular files except the manifest and
/// anything hidden (a path segment starting with `.`), keyed by sorted POSIX
/// path relative to [root].
Map<String, File> collectAssets(Directory root) {
  final result = <String, File>{};
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final relative = p
        .relative(entity.path, from: root.path)
        .replaceAll(r'\', '/');
    if (relative == EzpSpec.dataFileName) continue;
    if (relative.split('/').any((segment) => segment.startsWith('.'))) {
      continue;
    }
    result[relative] = entity;
  }
  final sorted = result.keys.toList()..sort();
  return {for (final key in sorted) key: result[key]!};
}
