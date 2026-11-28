import 'dart:io';

import 'package:file_picker/file_picker.dart' as picker;
import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Native file chooser and "save as" contract.
///
/// Mobile has no concept of a user-visible save location, so [_saveFallback]
/// hands back a temporary file that callers share through the OS share sheet.
/// Desktop uses native GTK/portal dialogs instead of shelling out to `zenity`.
abstract interface class FileDialogPort {
  Future<File?> pickFile({required List<String> extensions, String? title});

  /// Returns `null` when the user cancels.
  Future<File?> saveFile({
    required String suggestedName,
    required List<String> extensions,
    String? title,
  });
}

class PlatformFileDialog implements FileDialogPort {
  /// `true` on Linux/macOS/Windows, `false` on mobile.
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

    final picked = await picker.FilePicker.pickFiles(
      type: picker.FileType.custom,
      allowedExtensions: extensions,
      dialogTitle: title,
    );
    final path = picked.isEmpty ? null : picked.first.path;
    return path == null ? null : File(path);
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
