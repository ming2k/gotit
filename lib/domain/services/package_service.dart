import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'book_importer.dart';

class ImportResult {
  final bool isSuccess;
  final String? packageName;
  final String? errorMessage;
  final bool isCancelled;

  const ImportResult.success(this.packageName)
      : isSuccess = true,
        errorMessage = null,
        isCancelled = false;

  const ImportResult.error(this.errorMessage)
      : isSuccess = false,
        packageName = null,
        isCancelled = false;

  const ImportResult.cancelled()
      : isSuccess = false,
        packageName = null,
        errorMessage = null,
        isCancelled = true;
}

class PackageService {
  final BookImporter _importer;
  static const List<String> supportedExtensions = [
    'ezp',
  ];

  static const List<String> demoPackageAssets = [
    'assets/demo_packages/demo-multiple-choice.ezp',
    'assets/demo_packages/demo-true-false.ezp',
    'assets/demo_packages/demo-fill-blank.ezp',
    'assets/demo_packages/demo-cloze.ezp',
    'assets/demo_packages/demo-flashcard.ezp',
    'assets/demo_packages/demo-passage.ezp',
    'assets/demo_packages/demo-comprehensive.ezp',
  ];

  PackageService([BookImporter? importer])
      : _importer = importer ?? BookImporter();

  Future<int> seedDemoPackages({
    void Function(String status, double? progress)? onProgress,
  }) async {
    int successCount = 0;
    final total = demoPackageAssets.length;
    for (int i = 0; i < total; i++) {
      final path = demoPackageAssets[i];
      final res = await importFromAssets(
        path,
        onProgress: (status, p) {
          final overall = (i + (p ?? 0.5)) / total;
          onProgress?.call(status, overall);
        },
      );
      if (res.isSuccess) successCount++;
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
        return const ImportResult.error(
          'Invalid file type. Please select a .ezp file.',
        );
      }

      onProgress?.call('Reading package...', 0.1);
      final bytes = await file.readAsBytes();

      return await _processArchiveBytes(
        bytes,
        fileName,
        onProgress: onProgress,
      );
    } catch (e) {
      return ImportResult.error('Failed to import package: $e');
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

      return await _processArchiveBytes(
        bytes,
        fileName,
        onProgress: onProgress,
      );
    } catch (e) {
      return ImportResult.error('Failed to load asset package: $e');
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

      if (files.isEmpty) {
        return const ImportResult.cancelled();
      }

      final path = files.first.path;
      if (path == null) {
        return const ImportResult.error('Unable to access file path.');
      }

      return await importFile(File(path), onProgress: onProgress);
    } catch (e) {
      return ImportResult.error('Picker error: $e');
    }
  }

  Future<ImportResult> _processArchiveBytes(
    Uint8List bytes,
    String originalName, {
    void Function(String status, double? progress)? onProgress,
  }) async {
    try {
      onProgress?.call('Extracting archive...', 0.25);
      final archive = ZipDecoder().decodeBytes(bytes);

      ArchiveFile? dataFile;
      for (final f in archive.files) {
        if (p.basename(f.name).toLowerCase() == 'data.json') {
          dataFile = f;
          break;
        }
      }

      if (dataFile == null) {
        return const ImportResult.error('Invalid package: data.json not found.');
      }

      final docDir = await getApplicationDocumentsDirectory();
      final packageName = p.basenameWithoutExtension(originalName);
      final packageId = '${packageName}_${DateTime.now().millisecondsSinceEpoch}';
      final packageDir = Directory(p.join(docDir.path, 'packages', packageId));
      await packageDir.create(recursive: true);

      // Extract image files if present
      for (final f in archive.files) {
        if (f.isFile && f != dataFile) {
          final outFile = File(p.join(packageDir.path, f.name));
          await outFile.parent.create(recursive: true);
          await outFile.writeAsBytes(f.content as List<int>);
        }
      }

      onProgress?.call('Parsing questions...', 0.5);
      final dataContent = utf8.decode(dataFile.content as List<int>);
      final dataMap = jsonDecode(dataContent) as Map<String, dynamic>;

      onProgress?.call('Importing questions...', 0.65);
      final error = await _importer.importData(
        dataMap,
        packageId,
        onProgress: (pVal) {
          onProgress?.call(
            'Importing questions (${(pVal * 100).toInt()}%)...',
            0.65 + pVal * 0.35,
          );
        },
      );

      if (error != null) {
        await packageDir.delete(recursive: true);
        return ImportResult.error(error);
      }

      onProgress?.call('Complete!', 1.0);
      return ImportResult.success(packageName);
    } catch (e) {
      return ImportResult.error('Import processing error: $e');
    }
  }

  Future<String?> getPackageImagePath(String packageId) async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docDir.path, 'packages', packageId));
      if (await dir.exists()) {
        return dir.path;
      }
    } catch (_) {
      // Fallback for headless testing environments where path_provider channel is unmocked.
    }
    return null;
  }
}
