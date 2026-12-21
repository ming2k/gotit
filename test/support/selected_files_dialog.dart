import 'dart:io';

import 'package:gotit/platform/file_dialog.dart';

class SelectedFilesDialog extends PlatformFileDialog {
  SelectedFilesDialog(this.files) : super(useNativeDialogs: false);

  final List<File> files;
  List<String>? requestedExtensions;

  @override
  Future<List<File>> pickFiles({
    required List<String> extensions,
    String? title,
  }) async {
    requestedExtensions = extensions;
    return files;
  }
}
