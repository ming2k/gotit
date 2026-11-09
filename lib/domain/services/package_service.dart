import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/models/book.dart';
import '../../data/repositories/book_repository.dart';
import '../import/import_issue.dart';
import '../import/package_preparer.dart';
import 'book_importer.dart';

enum ImportStatus { success, duplicate, cancelled, failure }

enum ImportPhase { readingFile, loadingAsset, verifying, saving, complete }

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
      ImportResult._(
        ImportStatus.duplicate,
        packageName,
        bookId,
        null,
        const [],
      );

  factory ImportResult.cancelled() =>
      const ImportResult._(ImportStatus.cancelled, '', null, null, []);

  factory ImportResult.failure({
    String? message,
    List<ImportIssue> issues = const [],
  }) {
    final resolved =
        message ??
        (issues.isEmpty
            ? 'Import failed.'
            : PackageFormatException(issues).summary);
    return ImportResult._(ImportStatus.failure, '', null, resolved, issues);
  }

  bool get isSuccess => status == ImportStatus.success;
  bool get isDuplicate => status == ImportStatus.duplicate;
  bool get isCancelled => status == ImportStatus.cancelled;
  bool get isFailure => status == ImportStatus.failure;
}

/// Turns `.ezp` archives into books.
///
/// Hashing, ZIP decoding, validation, and asset extraction run in a background
/// isolate. The database write and asset commit are coordinated with a pending
/// marker so an interrupted import can be reconciled on the next launch instead
/// of leaving a book that points at missing images.
class PackageService {
  final BookImporter _importer;
  final BookRepository _bookRepository;
  final Directory? _rootOverride;
  final PackagePreparer _preparer;

  static const List<String> supportedExtensions = ['ezp'];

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
    PackagePreparer? preparer,
  ]) : _importer = importer ?? BookImporter(),
       _bookRepository = bookRepository ?? BookRepository(),
       _rootOverride = rootDirectory,
       _preparer = preparer ?? const PackagePreparer();

  /// Root directory that owns every content-hash package asset directory.
  Future<Directory> packagesRoot() async {
    final base = _rootOverride ?? await getApplicationDocumentsDirectory();
    return Directory(p.join(base.path, 'packages'));
  }

  Future<int> seedDemoPackages({
    void Function(ImportPhase phase, double? progress)? onProgress,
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
    void Function(ImportPhase phase, double? progress)? onProgress,
  }) async {
    try {
      final fileName = p.basename(file.path);
      final ext = p.extension(file.path).replaceAll('.', '').toLowerCase();
      if (!supportedExtensions.contains(ext)) {
        return ImportResult.failure(
          message: 'Invalid file type. Please select a .ezp file.',
        );
      }

      onProgress?.call(ImportPhase.readingFile, 0.1);
      final bytes = await file.readAsBytes();
      return await _processArchiveBytes(
        bytes,
        fileName,
        onProgress: onProgress,
      );
    } catch (error) {
      return ImportResult.failure(message: 'Failed to import package: $error');
    }
  }

  Future<ImportResult> importFromAssets(
    String assetPath, {
    void Function(ImportPhase phase, double? progress)? onProgress,
  }) async {
    try {
      final fileName = p.basename(assetPath);
      onProgress?.call(ImportPhase.loadingAsset, 0.1);
      final byteData = await rootBundle.load(assetPath);
      final bytes = byteData.buffer.asUint8List();
      return await _processArchiveBytes(
        bytes,
        fileName,
        onProgress: onProgress,
      );
    } catch (error) {
      return ImportResult.failure(
        message: 'Failed to load asset package: $error',
      );
    }
  }

  Future<ImportResult> pickAndImport({
    void Function(ImportPhase phase, double? progress)? onProgress,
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
    } catch (error) {
      return ImportResult.failure(message: 'Picker error: $error');
    }
  }

  Future<ImportResult> _processArchiveBytes(
    Uint8List bytes,
    String sourceName, {
    void Function(ImportPhase phase, double? progress)? onProgress,
  }) async {
    final root = await packagesRoot();
    await root.create(recursive: true);
    final pendingDirectory = Directory(p.join(root.path, '.pending'));

    PreparedImport? prepared;
    Book? importedBook;
    var assetsCommitted = false;
    File? marker;

    try {
      onProgress?.call(ImportPhase.verifying, 0.15);
      final result = await _preparer.prepare(bytes: bytes, packagesRoot: root);
      if (!result.isSuccess) {
        return ImportResult.failure(
          message: result.errorMessage,
          issues: result.issues,
        );
      }
      prepared = result.prepared!;

      final existing = await _bookRepository.getBookByContentHash(
        prepared.contentHash,
      );
      if (existing != null) {
        await _deleteDirectory(Directory(prepared.stagingPath));
        return ImportResult.duplicate(existing.displayName, existing.id);
      }

      // The marker is written before the database commit. If the process dies
      // at any point after this, startup reconciliation removes the incomplete
      // book or preserves the completed one.
      await pendingDirectory.create(recursive: true);
      marker = File(p.join(pendingDirectory.path, prepared.contentHash));
      await marker.writeAsString(
        jsonEncode({
          'sourceName': sourceName,
          'createdAt': DateTime.now().toIso8601String(),
        }),
        flush: true,
      );

      onProgress?.call(ImportPhase.saving, 0.7);
      final outcome = await _importer.import(
        package: prepared.package,
        contentHash: prepared.contentHash,
        sourceName: sourceName,
      );
      importedBook = outcome.book;

      if (outcome.wasDuplicate) {
        await _deleteDirectory(Directory(prepared.stagingPath));
        await _deleteIfEmpty(Directory(p.join(root.path, '.staging')));
        await marker.delete();
        await _deleteIfEmpty(pendingDirectory);
        return ImportResult.duplicate(
          outcome.book.displayName,
          outcome.book.id,
        );
      }

      final finalDirectory = Directory(p.join(root.path, prepared.contentHash));
      if (prepared.hasAssets) {
        if (await finalDirectory.exists()) {
          await finalDirectory.delete(recursive: true);
        }
        await Directory(prepared.stagingPath).rename(finalDirectory.path);
        assetsCommitted = true;
      } else {
        await _deleteDirectory(Directory(prepared.stagingPath));
      }
      await _deleteIfEmpty(Directory(p.join(root.path, '.staging')));

      await marker.delete();
      await _deleteIfEmpty(pendingDirectory);
      onProgress?.call(ImportPhase.complete, 1.0);
      return ImportResult.success(outcome.book.displayName, outcome.book.id);
    } catch (error) {
      if (importedBook != null) {
        try {
          await _bookRepository.deleteBook(importedBook.id);
        } catch (_) {}
      }
      if (assetsCommitted && prepared != null) {
        await _deleteDirectory(
          Directory(p.join(root.path, prepared.contentHash)),
        );
      }
      if (prepared != null) {
        await _deleteDirectory(Directory(prepared.stagingPath));
      }
      try {
        if (marker != null && await marker.exists()) await marker.delete();
        await _deleteIfEmpty(pendingDirectory);
        await _deleteIfEmpty(Directory(p.join(root.path, '.staging')));
      } catch (_) {}
      return ImportResult.failure(message: 'Import processing error: $error');
    }
  }

  /// Reconciles imports interrupted by process death and removes orphan asset
  /// directories. Runs once at startup before the library is displayed.
  Future<void> reconcilePendingImports() async {
    final root = await packagesRoot();
    if (!await root.exists()) return;

    await _deleteDirectory(Directory(p.join(root.path, '.staging')));

    final pendingDirectory = Directory(p.join(root.path, '.pending'));
    if (await pendingDirectory.exists()) {
      await for (final entity in pendingDirectory.list(followLinks: false)) {
        if (entity is! File) continue;
        final hash = p.basename(entity.path);
        final book = await _bookRepository.getBookByContentHash(hash);
        final assets = Directory(p.join(root.path, hash));
        final hasAssets = await assets.exists();

        if (book == null) {
          if (hasAssets) await _deleteDirectory(assets);
        } else if (!hasAssets) {
          await _bookRepository.deleteBook(book.id);
        }
        try {
          await entity.delete();
        } catch (_) {}
      }
      await _deleteIfEmpty(pendingDirectory);
    }

    final books = await _bookRepository.getBooks();
    final knownHashes = books.map((book) => book.contentHash).toSet();
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (name == '.pending' || name == '.staging') continue;
      if (!knownHashes.contains(name)) {
        await _deleteDirectory(entity);
      }
    }
  }

  Future<String?> getPackageImagePath(String packageId) async {
    try {
      final root = await packagesRoot();
      final dir = Directory(p.join(root.path, packageId));
      if (await dir.exists()) return dir.path;
    } catch (_) {
      // Headless test environments may not have path_provider initialized.
    }
    return null;
  }

  Future<void> deletePackage(String packageId) async {
    if (packageId.isEmpty) return;
    try {
      final root = await packagesRoot();
      await _deleteDirectory(Directory(p.join(root.path, packageId)));
      await _deleteDirectory(
        Directory(p.join(root.path, '.pending', packageId)),
      );
      await _deleteDirectory(
        Directory(p.join(root.path, '.staging', packageId)),
      );
    } catch (_) {}
  }

  Future<void> purgeAllPackages() async {
    try {
      final root = await packagesRoot();
      if (await root.exists()) await root.delete(recursive: true);
    } catch (_) {}
  }

  static Future<void> _deleteIfEmpty(Directory directory) async {
    try {
      if (await directory.exists() &&
          await directory.list(followLinks: false).isEmpty) {
        await directory.delete();
      }
    } catch (_) {}
  }

  static Future<void> _deleteDirectory(Directory directory) async {
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {}
  }
}
