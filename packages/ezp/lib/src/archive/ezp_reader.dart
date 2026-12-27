import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../model/parsed_package.dart';
import '../spec.dart';
import '../validation/import_issue.dart';
import '../validation/package_validator.dart';
import 'ezp_archive.dart';

/// Decodes untrusted `.ezp` archives.
///
/// The reader is pure and synchronous: it never touches the file system and
/// never spawns isolates, so callers decide where the work runs and where the
/// assets land. Use it from a background isolate for user-supplied files.
final class EzpReader {
  /// Ceilings enforced before and during decoding.
  final EzpLimits limits;

  /// Creates a reader with production [limits] unless overridden.
  const EzpReader({this.limits = const EzpLimits()});

  /// Decodes and validates [bytes].
  ///
  /// Throws [EzpArchiveException] when the container is unusable and
  /// [PackageFormatException] when the manifest is invalid.
  EzpArchive read(Uint8List bytes) {
    if (bytes.lengthInBytes > limits.maxArchiveBytes) {
      throw EzpArchiveException(
        'Package is too large (limit ${_mb(limits.maxArchiveBytes)} MB).',
      );
    }

    // Keep a distinct diagnostic for non-ZIP files.
    if (!_hasZipSignature(bytes)) {
      throw const EzpArchiveException(
        'Invalid ZIP archive: the file does not start with a ZIP signature.',
      );
    }

    final decoder = ZipDecoder();
    final archive = _readZip(() => decoder.decodeBytes(bytes, verify: true));
    // Archive.add replaces an earlier entry with the same name. Check the
    // original directory before relying on the decoded list of files.
    if (decoder.directory.fileHeaders.length != archive.length) {
      throw const EzpArchiveException('Duplicate ZIP entry name.');
    }
    _checkSafety(archive);

    final dataFile = _locateDataFile(archive);
    if (dataFile == null) {
      throw const EzpArchiveException(
        'Invalid package: a single ${EzpSpec.dataFileName} at the archive '
        'root is required.',
      );
    }

    final package = parseManifestBytes(_readZip(() => dataFile.content));

    final assets = <EzpAsset>[];
    for (final file in archive.files) {
      if (!file.isFile || identical(file, dataFile)) continue;
      final path = normalizeEntryName(file.name);
      if (path == null) continue;
      assets.add(
        EzpAsset(path, Uint8List.fromList(_readZip(() => file.content))),
      );
    }
    assets.sort((a, b) => a.path.compareTo(b.path));

    return EzpArchive(
      contentHash: sha256.convert(bytes).toString(),
      package: package,
      assets: List.unmodifiable(assets),
    );
  }

  // The ZIP decoder verifies payloads lazily when .content is read. Keep
  // manifest parsing outside this boundary so validation issues survive.
  static T _readZip<T>(T Function() read) {
    try {
      return read();
    } catch (error) {
      throw EzpArchiveException('Invalid ZIP archive: $error');
    }
  }

  /// Decodes and validates a UTF-8 `data.json` payload.
  ///
  /// Throws [EzpArchiveException] for encoding or JSON syntax errors and
  /// [PackageFormatException] for format violations.
  ParsedPackage parseManifestBytes(List<int> bytes) {
    final String source;
    try {
      source = utf8.decode(bytes);
    } on FormatException catch (error) {
      throw EzpArchiveException(
        '${EzpSpec.dataFileName} is not valid UTF-8: ${error.message}',
      );
    }
    return parseManifest(source);
  }

  /// Decodes and validates a `data.json` document.
  ParsedPackage parseManifest(String source) {
    final Object? raw;
    try {
      raw = jsonDecode(source);
    } on FormatException catch (error) {
      throw EzpArchiveException(
        '${EzpSpec.dataFileName} is not valid JSON: ${error.message}',
      );
    }
    if (raw is! Map<String, dynamic>) {
      throw const EzpArchiveException(
        '${EzpSpec.dataFileName} must be a JSON object.',
      );
    }
    return PackageValidator.parse(raw);
  }

  /// Returns the normalised POSIX path of an archive entry, or `null` when the
  /// name is empty, absolute, or escapes the archive root.
  static String? normalizeEntryName(String name) {
    final posix = name.replaceAll(r'\', '/');
    if (posix.isEmpty) return null;
    final normalized = p.posix.normalize(posix);
    if (p.posix.isAbsolute(normalized) || _hasDrivePrefix(normalized)) {
      return null;
    }
    if (normalized == '.' ||
        normalized == '..' ||
        normalized.startsWith('../')) {
      return null;
    }
    return normalized;
  }

  /// `PK\x03\x04` (first local file header) or `PK\x05\x06` (empty archive).
  static bool _hasZipSignature(Uint8List bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4b &&
      ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
          (bytes[2] == 0x05 && bytes[3] == 0x06));

  static bool _hasDrivePrefix(String path) =>
      path.length >= 2 &&
      path[1] == ':' &&
      RegExp('[A-Za-z]').hasMatch(path[0]);

  void _checkSafety(Archive archive) {
    if (archive.files.length > limits.maxEntries) {
      throw EzpArchiveException(
        'Package contains too many files (limit ${limits.maxEntries}).',
      );
    }
    final paths = <String>{};
    var total = 0;
    for (final file in archive.files) {
      if (file.isSymbolicLink) {
        throw const EzpArchiveException('Symbolic links are not allowed.');
      }
      if (file.size > limits.maxEntryBytes) {
        throw EzpArchiveException(
          'File "${file.name}" exceeds the ${_mb(limits.maxEntryBytes)} MB '
          'limit.',
        );
      }
      total += file.size;
      if (total > limits.maxTotalBytes) {
        throw EzpArchiveException(
          'Package uncompressed size exceeds the '
          '${_mb(limits.maxTotalBytes)} MB limit.',
        );
      }
      final path = normalizeEntryName(file.name);
      if (path == null) {
        if (!file.isFile) continue;
        throw EzpArchiveException(
          'Package contains an unsafe path: "${file.name}".',
        );
      }
      if (!paths.add(path)) {
        throw EzpArchiveException('Duplicate ZIP entry path: "$path".');
      }
    }
  }

  static ArchiveFile? _locateDataFile(Archive archive) {
    final named = archive.files
        .where(
          (file) =>
              file.isFile &&
              p.posix.basename(file.name.replaceAll(r'\', '/')).toLowerCase() ==
                  EzpSpec.dataFileName,
        )
        .toList();
    if (named.length != 1) return null;
    final only = named.single;
    return normalizeEntryName(only.name) == EzpSpec.dataFileName ? only : null;
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(0);
}
