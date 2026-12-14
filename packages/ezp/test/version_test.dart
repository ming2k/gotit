import 'dart:io';

import 'package:ezp/src/cli/version.dart';
import 'package:test/test.dart';

void main() {
  test('CLI version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(ezpToolVersion, version);
  });
}
