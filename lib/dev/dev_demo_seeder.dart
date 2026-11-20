import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_environment.dart';
import '../core/errors/crash_reporter.dart';
import '../data/repositories/book_repository.dart';
import '../domain/services/package_service.dart';

/// Development-only seeder that installs bundled `.ezp` demo question banks.
///
/// This file must never be imported by `lib/main_prod.dart` or shared runtime
/// modules; the underlying assets are restricted to the `dev` flavor in
/// `pubspec.yaml`.
class DevDemoSeeder implements DemoSeedPort {
  static const String seededPrefKey = 'dev_initial_demo_seeded_v1';

  static const List<String> demoPackageAssets = [
    'assets/demo_packages/demo-multiple-choice.ezp',
    'assets/demo_packages/demo-true-false.ezp',
    'assets/demo_packages/demo-fill-blank.ezp',
    'assets/demo_packages/demo-cloze.ezp',
    'assets/demo_packages/demo-flashcard.ezp',
    'assets/demo_packages/demo-passage.ezp',
    'assets/demo_packages/demo-comprehensive.ezp',
  ];

  final PackageService _packageService;
  final BookRepository _bookRepository;
  final AssetBundle _bundle;

  DevDemoSeeder({
    PackageService? packageService,
    BookRepository? bookRepository,
    AssetBundle? bundle,
  }) : _packageService = packageService ?? PackageService(),
       _bookRepository = bookRepository ?? BookRepository(),
       _bundle = bundle ?? rootBundle;

  @override
  Future<void> seedOnFirstLaunch(CrashReporter reporter) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(seededPrefKey) ?? false) return;

      final existingBooks = await _bookRepository.getBooks();
      if (existingBooks.isNotEmpty) {
        await prefs.setBool(seededPrefKey, true);
        return;
      }

      final seededCount = await _seedAll(
        onFailure: (assetPath, message) {
          reporter.recordError(
            StateError('Demo seed failed for $assetPath: $message'),
            null,
            operation: 'dev_demo_seed',
          );
        },
      );
      if (seededCount > 0) {
        await prefs.setBool(seededPrefKey, true);
      }
    } catch (error, stack) {
      reporter.recordError(error, stack, operation: 'dev_demo_seed');
    }
  }

  @override
  Future<int> seedDemoPackages({DemoSeedProgressCallback? onProgress}) async {
    final seededCount = await _seedAll(onProgress: onProgress);
    if (seededCount > 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(seededPrefKey, true);
      } catch (_) {}
    }
    return seededCount;
  }

  Future<int> _seedAll({
    DemoSeedProgressCallback? onProgress,
    void Function(String assetPath, String message)? onFailure,
  }) async {
    var successCount = 0;
    final total = demoPackageAssets.length;
    for (var i = 0; i < total; i++) {
      final assetPath = demoPackageAssets[i];
      try {
        final byteData = await _bundle.load(assetPath);
        final bytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        final result = await _packageService.importArchiveBytes(
          bytes,
          p.basename(assetPath),
          onProgress: (phase, progress) {
            onProgress?.call(phase, (i + (progress ?? 0.5)) / total);
          },
        );
        if (result.isSuccess || result.isDuplicate) {
          successCount++;
        } else {
          onFailure?.call(assetPath, result.errorMessage ?? 'Unknown error');
        }
      } catch (error) {
        onFailure?.call(assetPath, '$error');
      }
    }
    return successCount;
  }
}
