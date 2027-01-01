import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/build_privacy_page.dart' as privacy;

void main() {
  final page = File(privacy.pagePath)
      .readAsStringSync()
      .replaceAll('\r\n', '\n');

  test('privacy page reproduces both policy documents', () {
    expect(
      privacy.updatePrivacyPage(page),
      page,
      reason: 'Regenerate with dart run tool/build_privacy_page.dart',
    );
  });

  test('both policies have working anchors and need no external assets', () {
    final ids = RegExp(r'\bid="([^"]+)"').allMatches(page).map((m) => m[1]!);
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, containsAll(['en', 'zh']));
    final attributes = RegExp(r'<[\w:-]+\s[^<>]*?\b(?:href|src)="([^"]+)"');
    for (final match in attributes.allMatches(page)) {
      final target = match[1]!;
      if (target.startsWith('#')) {
        expect(ids, contains(target.substring(1)));
      } else {
        expect(target, anyOf(startsWith('data:'), startsWith('mailto:')));
      }
    }
  });
}
