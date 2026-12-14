import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../model/parsed_package.dart';
import '../spec.dart';
import '../validation/package_validator.dart';
import 'ezp_archive.dart';
import 'ezp_reader.dart';

/// Produces `.ezp` archives that are valid by construction and reproducible.
///
/// Two calls with the same manifest and assets return byte-identical output:
/// entries are sorted, timestamps are pinned, and the manifest is re-encoded
/// canonically. Reproducible archives give stable content hashes, which keeps
/// re-imports idempotent and makes demo-package diffs reviewable.
final class EzpWriter {
  /// Modification time stamped on every entry (the ZIP/DOS epoch).
  static final DateTime pinnedTimestamp = DateTime.utc(1980);

  /// Creates a writer.
  const EzpWriter();

  /// Validates [manifest] and packs it with [assets] (archive-relative POSIX
  /// path → bytes).
  ///
  /// Throws `PackageFormatException` for an invalid manifest and
  /// [EzpArchiveException] for an unsafe or reserved asset path.
  Uint8List write(
    Map<String, dynamic> manifest, {
    Map<String, List<int>> assets = const {},
  }) {
    final ParsedPackage _ = PackageValidator.parse(manifest);

    final archive = Archive();
    final data = utf8.encode(
      '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
    );
    archive.add(_entry(EzpSpec.dataFileName, data));

    final paths = assets.keys.toList()..sort();
    final seen = <String>{};
    for (final path in paths) {
      final normalized = EzpReader.normalizeEntryName(path);
      if (normalized == null) {
        throw EzpArchiveException('Unsafe asset path: "$path".');
      }
      if (normalized.toLowerCase() == EzpSpec.dataFileName ||
          normalized.toLowerCase().endsWith('/${EzpSpec.dataFileName}')) {
        throw EzpArchiveException(
          'Asset "$path" collides with the reserved ${EzpSpec.dataFileName}.',
        );
      }
      if (!seen.add(normalized)) {
        throw EzpArchiveException('Duplicate asset path: "$normalized".');
      }
      archive.add(_entry(normalized, assets[path]!));
    }

    return ZipEncoder().encodeBytes(archive, modified: pinnedTimestamp);
  }

  static ArchiveFile _entry(String name, List<int> bytes) {
    // `modified` passed to the encoder pins the ZIP header time; pinning the
    // Unix mtime as well keeps any extended-timestamp field reproducible.
    return ArchiveFile.bytes(name, bytes)
      ..lastModTime = pinnedTimestamp.millisecondsSinceEpoch ~/ 1000;
  }
}
