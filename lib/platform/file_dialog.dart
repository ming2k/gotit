import 'dart:io';

import 'package:file_picker/file_picker.dart' as picker;
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Native file chooser and "save as" contract.
///
/// Mobile has no concept of a user-visible save location, so [_saveFallback]
/// hands back a temporary file that callers share through the OS share sheet.
/// Desktop uses native `file_selector` dialogs; mobile uses `file_picker`.
abstract interface class FileDialogPort {
  Future<File?> pickFile({required List<String> extensions, String? title});

  /// Opens a multi-select dialog, preferring Downloads where supported.
  Future<List<File>> pickFiles({
    required List<String> extensions,
    String? title,
  });

  /// Returns `null` when the user cancels.
  Future<File?> saveFile({
    required String suggestedName,
    required List<String> extensions,
    String? title,
  });
}

class PlatformFileDialog implements FileDialogPort {
  /// `true` on Windows/macOS, `false` on mobile.
  final bool useNativeDialogs;

  const PlatformFileDialog({required this.useNativeDialogs});

  @override
  Future<File?> pickFile({
    required List<String> extensions,
    String? title,
  }) async {
    if (useNativeDialogs) {
      final file = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(label: title ?? 'Supported files', extensions: extensions),
        ],
      );
      return file == null ? null : File(file.path);
    }

    final picked = await picker.FilePicker.pickFile(
      type: picker.FileType.custom,
      allowedExtensions: extensions,
      dialogTitle: title,
    );
    final path = picked?.path;
    return path == null ? null : File(path);
  }

  @override
  Future<List<File>> pickFiles({
    required List<String> extensions,
    String? title,
  }) async {
    if (useNativeDialogs) {
      final files = await openFiles(
        initialDirectory: await _downloadsPath(),
        acceptedTypeGroups: [
          XTypeGroup(label: title ?? 'Supported files', extensions: extensions),
        ],
      );
      return [for (final file in files) File(file.path)];
    }

    // Mobile document providers control the starting folder. Keep the
    // original extension even when Android reports a generic MIME type.
    final files = await picker.FilePicker.pickFiles(
      type: picker.FileType.custom,
      allowedExtensions: extensions,
      dialogTitle: title,
    );
    return [
      for (final file in files)
        if (file.path case final path?) File(path),
    ];
  }

  Future<String?> _downloadsPath() async {
    try {
      final downloads = await getDownloadsDirectory();
      if (downloads != null && await downloads.exists()) return downloads.path;
    } catch (_) {
      // The native dialog can still open at its default location.
    }
    return null;
  }

  @override
  Future<File?> saveFile({
    required String suggestedName,
    required List<String> extensions,
    String? title,
  }) async {
    if (useNativeDialogs) {
      final location = await getSaveLocation(
        suggestedName: suggestedName,
        acceptedTypeGroups: [
          XTypeGroup(label: title ?? 'Supported files', extensions: extensions),
        ],
      );
      return location == null ? null : File(location.path);
    }

    final directory = await getTemporaryDirectory();
    return File(p.join(directory.path, suggestedName));
  }
}
