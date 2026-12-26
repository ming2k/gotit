import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/theme/app_icons.dart';
import 'package:material_ui/material_ui.dart' show Icons;

const _catalog = 'lib/core/theme/app_icons.dart';

final _commentsAndStrings = RegExp(
  r'''//[^\n]*|/\*.*?\*/|(["']{3}|["'])(?:\\.|(?!\1).)*\1''',
  dotAll: true,
);
final _directIcon = RegExp(r'\b(?:(?:Cupertino)?Icons\s*\.|IconData\s*\()');

Iterable<int> _violationLines(String source) sync* {
  // Keep newlines intact so diagnostics point to the original source.
  final code = source.replaceAllMapped(
    _commentsAndStrings,
    (match) => match[0]!.replaceAll(RegExp(r'[^\n]+'), ' '),
  );
  for (final match in _directIcon.allMatches(code)) {
    yield code.substring(0, match.start).split('\n').length;
  }
}

void main() {
  test('file arrows point into the app on import and out on export', () {
    expect(AppIcons.importFile, Icons.file_download_rounded);
    expect(AppIcons.exportFile, Icons.file_upload_rounded);
  });

  test('icon scan distinguishes direct references from types and prose', () {
    const sample = '''
final IconData? icon = AppIcons.next;
// Icons.search
/* CupertinoIcons.star
   IconData(0xe001) */
final label = 'Icons.book';
final first = Icons.search_rounded;
final second = cupertino.CupertinoIcons.star;
final third = const IconData(0xe000);
''';
    expect(_violationLines(sample), [6, 7, 8]);
  });

  test('app code obtains icon glyphs only from AppIcons', () {
    expect(File(_catalog).existsSync(), isTrue);
    final violations = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File) continue;
      final path = file.path.replaceAll(Platform.pathSeparator, '/');
      if (!path.endsWith('.dart') ||
          path == _catalog ||
          path.startsWith('lib/l10n/app_localizations') ||
          path.endsWith('.g.dart') ||
          path.endsWith('.freezed.dart')) {
        continue;
      }
      final source = file.readAsStringSync();
      if (source.startsWith('// GENERATED CODE')) continue;
      for (final line in _violationLines(source)) {
        violations.add('$path:$line');
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'Define icons in $_catalog and use AppIcons at each call site.',
    );
  });
}
