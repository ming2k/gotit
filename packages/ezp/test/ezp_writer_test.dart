import 'package:ezp/ezp.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  const writer = EzpWriter();

  test('output is byte-for-byte reproducible regardless of asset order', () {
    final first = writer.write(
      validManifest(),
      assets: {
        'images/a.png': [1],
        'images/b.png': [2],
      },
    );
    final second = writer.write(
      validManifest(),
      assets: {
        'images/b.png': [2],
        'images/a.png': [1],
      },
    );
    expect(second, first);
  });

  test('refuses to pack an invalid manifest', () {
    expect(
      () => writer.write(validManifest()..remove('nodes')),
      throwsA(isA<PackageFormatException>()),
    );
  });

  test('refuses unsafe, reserved, and duplicate asset paths', () {
    for (final assets in [
      {
        '../x.png': [1],
      },
      {
        'data.json': [1],
      },
      {
        'nested/DATA.json': [1],
      },
      {
        'a/b.png': [1],
        'a/./b.png': [2],
      },
    ]) {
      expect(
        () => writer.write(validManifest(), assets: assets),
        throwsA(isA<EzpArchiveException>()),
        reason: assets.keys.join(', '),
      );
    }
  });
}
