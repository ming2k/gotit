import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/repositories/book_repository.dart';
import '../import/import_issue.dart';
import '../import/import_validator.dart';
import '../import/parsed_package.dart';
import 'book_importer.dart';

enum ImportStatus { success, duplicate, cancelled, failure }

class ImportResult {
  final ImportStatus status;
  final String packageName;
  final int? bookId;
  final String? errorMessage;
  final List<ImportIssue> issues;

  const ImportResult._(
    this.status,
    this.packageName,
    this.bookId,
    this.errorMessage,
    this.issues,
  );

  factory ImportResult.success(String packageName, int bookId) =>
      ImportResult._(ImportStatus.success, packageName, bookId, null, const []);

  factory ImportResult.duplicate(String packageName, int bookId) =>
      ImportResult._(ImportStatus.duplicate, packageName, bookId, null, const []);

  factory ImportResult.cancelled() =>
      const ImportResult._(ImportStatus.cancelled, '', null, null, []);

  factory ImportResult.failure({String? message, List<ImportIssue> issues = const []}) {
    final resolved = message ??
        (issues.isEmpty ? 'Import failed.' : PackageFormatException(issues).summary);
    return ImportResult._(ImportStatus.failure, '', null, resolved, issues);
  }

  bool get isSuccess => status == ImportStatus.success;
  bool get isDuplicate => status == ImportStatus.duplicate;
  bool get isCancelled => status == ImportStatus.cancelled;
  bool get isFailure => status == ImportStatus.failure;
}

/// Turns `.ezp` archives into books: verifies the archive, validates its
/// `data.json`, persists it, and atomically installs its assets.
class PackageService {
  final BookImporter _importer;
  final BookRepository _bookRepository;
  final Directory? _rootOverride;

  static const List<String> supportedExtensions = ['ezp'];

  // Archive safety limits.
  static const int maxArchiveBytes = 100 * 1024 * 1024;
  static const int maxEntries = 5000;
  static const int maxEntryBytes = 50 * 1024 * 1024;
  static const int maxTotalBytes = 200 * 1024 * 1024;

  static const List<String> demoPackageAssets = [
    'assets/demo_packages/demo-multiple-choice.ezp',
    'assets/demo_packages/demo-true-false.ezp',
    'assets/demo_packages/demo-fill-blank.ezp',
    'assets/demo_packages/demo-cloze.ezp',
    'assets/demo_packages/demo-flashcard.ezp',
    'assets/demo_packages/demo-passage.ezp',
    'assets/demo_packages/demo-comprehensive.ezp',
  ];

  PackageService([
    BookImporter? importer,
    BookRepository? bookRepository,
    Directory? rootDirectory,
  ])  : _importer = importer ?? BookImporter(),
        _bookRepository = bookRepository ?? BookRepository(),
        _rootOverride = rootDirectory;

  Future<Directory> _packagesRoot() async {
    final base = _rootOverride ?? await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'packages'));
  }

  Future<int> seedDemoPackages({
    void Function(String status, double? progress)? onProgress,
  }) async {
    var successCount = 0;
    final total = demoPackageAssets.length;
    for (var i = 0; i < total; i++) {
      final assetPath = demoPackageAssets[i];
      final res = await importFromAssets(
        assetPath,
        onProgress: (status, progress) {
          onProgress?.call(status, (i + (progress ?? 0.5)) / total);
        },
      );
      if (res.isSuccess || res.isDuplicate) successCount++;
    }
    return successCount;
  }

  Future<ImportResult> importFile(
    File file, {
    void Function(String status, double? progress)? onProgress,
  }) async {
    try {
      final fileName = p.basename(file.path);
      final ext = p.extension(file.path).replaceAll('.', '').toLowerCase();
      if (!supportedExtensions.contains(ext)) {
        return ImportResult.failure(
          message: 'Invalid file type. Please select a .ezp file.',
        );
      }

      onProgress?.call('Reading package...', 0.1);
      final bytes = await file.readAsBytes();
      return await _processArchiveBytes(bytes, fileName, onProgress: onProgress);
    } catch (e) {
      return ImportResult.failure(message: 'Failed to import package: $e');
    }
  }

  Future<ImportResult> importFromAssets(
    String assetPath, {
    void Function(String status, double? progress)? onProgress,
  }) async {
    try {
      final fileName = p.basename(assetPath);
      onProgress?.call('Loading built-in package...', 0.1);
      final byteData = await rootBundle.load(assetPath);
      final bytes = byteData.buffer.asUint8List();
      return await _processArchiveBytes(bytes, fileName, onProgress: onProgress);
    } catch (e) {
      return ImportResult.failure(message: 'Failed to load asset package: $e');
    }
  }

  Future<ImportResult> pickAndImport({
    void Function(String status, double? progress)? onProgress,
  }) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: supportedExtensions,
      );
      if (files.isEmpty) return ImportResult.cancelled();

      final path = files.first.path;
      if (path == null) {
        return ImportResult.failure(message: 'Unable to access file path.');
      }
      return await importFile(File(path), onProgress: onProgress);
    } catch (e) {
      return ImportResult.failure(message: 'Picker error: $e');
    }
  }

  Future<ImportResult> _processArchiveBytes(
    Uint8List bytes,
    String sourceName, {
    void Function(String status, double? progress)? onProgress,
  }) async {
    Directory? tempDir;
    try {
      if (bytes.lengthInBytes > maxArchiveBytes) {
        return ImportResult.failure(
          message: 'Package is too large (limit ${_mb(maxArchiveBytes)} MB).',
        );
      }

      onProgress?.call('Verifying package...', 0.15);
      final contentHash = sha256.convert(bytes).toString();

      final existing = await _bookRepository.getBookByContentHash(contentHash);
      if (existing != null) {
        return ImportResult.duplicate(existing.displayName, existing.id);
      }

      final archive = ZipDecoder().decodeBytes(bytes);

      final safetyIssue = _checkArchiveSafety(archive);
      if (safetyIssue != null) return ImportResult.failure(message: safetyIssue);

      final dataFile = _locateDataFile(archive);
      if (dataFile == null) {
        return ImportResult.failure(
          message: 'Invalid package: a single data.json at the archive root is required.',
        );
      }

      onProgress?.call('Parsing questions...', 0.3);
      final decoded = utf8.decode(dataFile.content as List<int>);
      final dynamic raw;
      try {
        raw = jsonDecode(decoded);
      } catch (e) {
        return ImportResult.failure(message: 'data.json is not valid JSON: $e');
      }
      if (raw is! Map) {
        return ImportResult.failure(message: 'data.json must be a JSON object.');
      }

      final ParsedPackage parsed;
      try {
        parsed = PackageValidator.parse(Map<String, dynamic>.from(raw));
      } on PackageFormatException catch (e) {
        return ImportResult.failure(issues: e.issues, message: e.summary);
      }

      // Extract assets to a temp dir first so a failed import never leaves a
      // half-written package directory behind.
      onProgress?.call('Extracting assets...', 0.5);
      final root = await _packagesRoot();
      await root.create(recursive: true);
      tempDir = Directory(p.join(root.path, '.tmp-$contentHash'));
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
      await tempDir.create(recursive: true);
      await _extractAssets(archive, dataFile, tempDir);

      onProgress?.call('Saving questions...', 0.7);
      final outcome = await _importer.import(
        package: parsed,
        contentHash: contentHash,
        sourceName: sourceName,
      );

      if (outcome.wasDuplicate) {
        await tempDir.delete(recursive: true);
        tempDir = null;
        return ImportResult.duplicate(outcome.book.displayName, outcome.book.id);
      }

      // Commit assets only if the archive actually carried any.
      final finalDir = Directory(p.join(root.path, contentHash));
      if (await _hasAssets(archive, dataFile)) {
        if (await finalDir.exists()) await finalDir.delete(recursive: true);
        await tempDir.rename(finalDir.path);
      } else {
        await tempDir.delete(recursive: true);
      }
      tempDir = null;

      onProgress?.call('Complete!', 1.0);
      return ImportResult.success(outcome.book.displayName, outcome.book.id);
    } catch (e) {
      if (tempDir != null && await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
      return ImportResult.failure(message: 'Import processing error: $e');
    }
  }

  String? _checkArchiveSafety(Archive archive) {
    if (archive.files.length > maxEntries) {
      return 'Package contains too many files (limit $maxEntries).';
    }
    var total = 0;
    for (final f in archive.files) {
      if (f.size > maxEntryBytes) {
        return 'File "${f.name}" exceeds the ${_mb(maxEntryBytes)} MB limit.';
      }
      total += f.size;
      if (total > maxTotalBytes) {
        return 'Package uncompressed size exceeds the ${_mb(maxTotalBytes)} MB limit.';
      }
      if (f.isFile && !_isSafeEntryName(f.name)) {
        return 'Package contains an unsafe path: "${f.name}".';
      }
    }
    return null;
  }

  static bool _isSafeEntryName(String name) {
    if (name.isEmpty) return false;
    final normalized = p.normalize(name.replaceAll('\\', '/'));
    if (p.isAbsolute(normalized)) return false;
    if (normalized == '..' || normalized.startsWith('../')) return false;
    return true;
  }

  ArchiveFile? _locateDataFile(Archive archive) {
    final namedData = archive.files
        .where((f) => p.basename(f.name.replaceAll('\\', '/')).toLowerCase() == 'data.json')
        .toList();
    if (namedData.isEmpty) return null;
    final rootData =
        namedData.where((f) => p.normalize(f.name.replaceAll('\\', '/')) == 'data.json').toList();
    // Exactly one, and nothing but root-level data.json files.
    if (rootData.length != 1 || namedData.length != rootData.length) return null;
    return rootData.first;
  }

  Future<bool> _hasAssets(Archive archive, ArchiveFile dataFile) async {
    return archive.files.any((f) => f.isFile && f != dataFile);
  }

  Future<void> _extractAssets(Archive archive, ArchiveFile dataFile, Directory dir) async {
    for (final f in archive.files) {
      if (!f.isFile || f == dataFile) continue;
      final relative = p.normalize(f.name.replaceAll('\\', '/'));
      if (!_isSafeEntryName(relative)) continue;
      final outFile = File(p.join(dir.path, relative));
      if (!p.isWithin(dir.path, outFile.path)) continue;
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(f.content as List<int>);
    }
  }

  Future<String?> getPackageImagePath(String packageId) async {
    try {
      final root = await _packagesRoot();
      final dir = Directory(p.join(root.path, packageId));
      if (await dir.exists()) return dir.path;
    } catch (_) {
      // Fallback for headless testing environments where path_provider is unmocked.
    }
    return null;
  }

  Future<void> deletePackage(String packageId) async {
    if (packageId.isEmpty) return;
    try {
      final root = await _packagesRoot();
      final dir = Directory(p.join(root.path, packageId));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> purgeAllPackages() async {
    try {
      final root = await _packagesRoot();
      if (await root.exists()) await root.delete(recursive: true);
    } catch (_) {}
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(0);
}
