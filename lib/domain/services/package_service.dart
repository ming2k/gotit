import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ezp/ezp.dart';
import 'package:path/path.dart' as p;

import '../../data/database/app_database.dart';
import '../../data/models/book.dart';
import '../../data/repositories/book_repository.dart';
import '../../platform/app_paths.dart';
import '../../platform/file_dialog.dart';
import '../import/package_preparer.dart';
import 'book_importer.dart';

enum ImportFailure { type, size, read, archive, write }

enum ImportStatus { success, duplicate, cancelled, failure }

enum ImportPhase { readingFile, verifying, saving, complete }

class ImportResult {
  final ImportStatus status;
  final String packageName;
  final int? bookId;
  final String? errorMessage;
  final List<ImportIssue> issues;
  final ImportFailure? failure;
  final String? sourceName;

  const ImportResult._(
    this.status,
    this.packageName,
    this.bookId,
    this.errorMessage,
    this.issues, [
    this.failure,
    this.sourceName,
  ]);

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
    ImportFailure failure = ImportFailure.write,
    String? sourceName,
    List<ImportIssue> issues = const [],
  }) {
    final resolved =
        message ??
        (issues.isEmpty
            ? 'Import failed.'
            : PackageFormatException(issues).summary);
    return ImportResult._(
      ImportStatus.failure,
      '',
      null,
      resolved,
      issues,
      failure,
      sourceName,
    );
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
  final AppPaths paths;
  final BookImporter _importer;
  final BookRepository _bookRepository;
  final Directory? _rootOverride;
  final PackagePreparer _preparer;
  final FileDialogPort _fileDialog;

  static const List<String> supportedExtensions = ['ezp'];

  PackageService({
    required this.paths,
    required AppDatabase database,
    BookImporter? importer,
    BookRepository? bookRepository,
    Directory? rootDirectory,
    PackagePreparer? preparer,
    FileDialogPort? fileDialog,
  }) : _importer = importer ?? BookImporter(database),
       _bookRepository = bookRepository ?? BookRepository(database),
       _rootOverride = rootDirectory,
       _preparer = preparer ?? const PackagePreparer(),
       _fileDialog =
           fileDialog ?? const PlatformFileDialog(useNativeDialogs: false);

  /// Root directory that owns every content-hash package asset directory.
  Future<Directory> packagesRoot() async {
    if (_rootOverride != null) {
      return Directory(p.join(_rootOverride.path, 'packages'));
    }
    return paths.packagesRoot();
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
          failure: ImportFailure.type,
          message: 'Invalid file type. Please select a .ezp file.',
        );
      }

      onProgress?.call(ImportPhase.readingFile, 0.1);
      if (await file.length() > _preparer.limits.maxArchiveBytes) {
        return ImportResult.failure(
          failure: ImportFailure.size,
          message: 'Package is too large.',
        );
      }
      final bytes = await file.readAsBytes();
      return await importArchiveBytes(bytes, fileName, onProgress: onProgress);
    } catch (error) {
      return ImportResult.failure(
        failure: ImportFailure.read,
        message: 'Failed to import package: $error',
      );
    }
  }

  /// Empty selection means cancellation. Finish each archive's commit or
  /// rollback before checking the next archive for duplicate content.
  Future<List<ImportResult>> pickAndImport({
    String? dialogTitle,
    void Function(ImportPhase phase, double? progress)? onProgress,
  }) async {
    final List<File> files;
    try {
      files = await _fileDialog.pickFiles(
        extensions: supportedExtensions,
        title: dialogTitle,
      );
    } catch (error) {
      return [
        ImportResult.failure(
          failure: ImportFailure.read,
          message: 'Picker error: $error',
        ),
      ];
    }

    final results = <ImportResult>[];
    for (final (index, file) in files.indexed) {
      final result = await importFile(
        file,
        onProgress: (phase, progress) {
          onProgress?.call(
            phase,
            progress == null ? null : (index + progress) / files.length,
          );
        },
      );
      results.add(
        result.isFailure && files.length > 1
            ? ImportResult.failure(
                sourceName: p.basename(file.path),
                failure: result.failure!,
                message: '${p.basename(file.path)}: ${result.errorMessage}',
                issues: result.issues,
              )
            : result,
      );
    }
    return results;
  }

  /// Validates and installs an `.ezp` archive from raw bytes.
  Future<ImportResult> importArchiveBytes(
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
          failure: ImportFailure.archive,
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
      // A submitted paper may still own this exact archive after book deletion.
      // Never replace shared files or remove them during import rollback.
      if (prepared.hasAssets && !await finalDirectory.exists()) {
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
        await deletePackage(prepared.contentHash);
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
          if (hasAssets && !await _bookRepository.referencesPackage(hash)) {
            await _deleteDirectory(assets);
          }
        } else if (!hasAssets) {
          await _bookRepository.deleteBook(book.id);
        }
        try {
          await entity.delete();
        } catch (_) {}
      }
      await _deleteIfEmpty(pendingDirectory);
    }

    final knownHashes = await _bookRepository.referencedPackages();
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
    if (!AppDatabase.validPackageId(packageId)) return null;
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
    if (!AppDatabase.validPackageId(packageId)) return;
    try {
      if (await _bookRepository.referencesPackage(packageId)) return;
      final root = await packagesRoot();
      await _deleteDirectory(Directory(p.join(root.path, packageId)));
      final pendingDir = Directory(p.join(root.path, '.pending'));
      final pendingMarker = File(p.join(pendingDir.path, packageId));
      if (await pendingMarker.exists()) {
        await pendingMarker.delete();
      }
      await _deleteIfEmpty(pendingDir);
      await _deleteDirectory(
        Directory(p.join(root.path, '.staging', packageId)),
      );
    } catch (_) {}
  }

  Future<void> purgeAllPackages() async {
    final root = await packagesRoot();
    if (await root.exists()) await root.delete(recursive: true);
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
