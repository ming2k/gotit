import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:ezp/ezp.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

void main() {
  const reader = EzpReader();

  test('reads a writer-produced archive with sorted assets and its hash', () {
    final bytes = const EzpWriter().write(
      validManifest(),
      assets: {
        'images/b.png': [2],
        'images/a.png': [1],
      },
    );

    final archive = reader.read(bytes);

    expect(archive.package.name, 'Bank');
    expect(archive.package.totalQuestions, 1);
    expect(archive.assets.map((a) => a.path), ['images/a.png', 'images/b.png']);
    expect(archive.assets.first.bytes, [1]);
    expect(archive.hasAssets, isTrue);
    expect(archive.contentHash, sha256.convert(bytes).toString());
  });

  test('normalises Windows separators in entry names', () {
    final bytes = rawZip({
      'data.json': jsonBytes(validManifest()),
      r'images\a.png': [1],
    });
    expect(reader.read(bytes).assets.single.path, 'images/a.png');
  });

  group('rejects an unusable container', () {
    void expectArchiveError(Uint8List bytes, Matcher message) {
      expect(
        () => reader.read(bytes),
        throwsA(
          isA<EzpArchiveException>().having(
            (e) => e.message,
            'message',
            message,
          ),
        ),
      );
    }

    test('bytes that are not a ZIP', () {
      expectArchiveError(
        Uint8List.fromList(utf8.encode('not a zip')),
        startsWith('Invalid ZIP archive'),
      );
    });

    test('truncated ZIP with an intact local signature', () {
      final bytes = rawZip({'data.json': jsonBytes(validManifest())});
      expectArchiveError(
        Uint8List.sublistView(bytes, 0, bytes.length - 22),
        startsWith('Invalid ZIP archive'),
      );
    });

    for (final payload in ['Bank', 'asset-bytes']) {
      test('wraps a checksum failure when reading $payload', () {
        // Keep the manifest valid and the length intact so only the ZIP
        // checksum distinguishes this from a usable package.
        final archive = Archive()
          ..add(
            ArchiveFile.bytes('data.json', jsonBytes(validManifest()))
              ..compression = CompressionType.none,
          )
          ..add(
            ArchiveFile.string('image.bin', 'asset-bytes')
              ..compression = CompressionType.none,
          );
        final bytes = ZipEncoder().encodeBytes(archive);
        final index = latin1.decode(bytes).indexOf(payload);
        expect(index, isNonNegative);
        bytes[index] ^= 1;
        expectArchiveError(bytes, startsWith('Invalid ZIP archive'));
      });
    }

    for (final name in ['data.json', 'image.bin']) {
      test('exact duplicate entry $name', () {
        // Write directly to the encoder. Archive.add would deduplicate the
        // fixture before the reader sees it.
        final output = OutputMemoryStream();
        ZipEncoder()
          ..startEncode(output)
          ..add(ArchiveFile.bytes('data.json', jsonBytes(validManifest())))
          ..add(ArchiveFile.bytes('image.bin', [1]))
          ..add(ArchiveFile.bytes(name, jsonBytes(validManifest())))
          ..endEncode();
        expectArchiveError(output.getBytes(), contains('Duplicate ZIP entry'));
      });
    }

    test('distinct names that normalize to the same asset', () {
      expectArchiveError(
        rawZip({
          'data.json': jsonBytes(validManifest()),
          'images/a.png': [1],
          'images/./a.png': [2],
        }),
        contains('Duplicate ZIP entry'),
      );
    });

    test('symbolic links cannot stand in for assets', () {
      final archive = Archive()
        ..add(ArchiveFile.bytes('data.json', jsonBytes(validManifest())))
        ..add(ArchiveFile.symlink('images/link', 'other.png'));
      expectArchiveError(
        ZipEncoder().encodeBytes(archive),
        contains('Symbolic links'),
      );
    });

    test('missing data.json', () {
      expectArchiveError(
        rawZip({
          'readme.txt': [1],
        }),
        contains('single data.json'),
      );
    });

    test('data.json nested below the root', () {
      expectArchiveError(
        rawZip({'bank/data.json': jsonBytes(validManifest())}),
        contains('single data.json'),
      );
    });

    test('a second data.json anywhere in the tree', () {
      expectArchiveError(
        rawZip({
          'data.json': jsonBytes(validManifest()),
          'extra/DATA.JSON': jsonBytes(validManifest()),
        }),
        contains('single data.json'),
      );
    });

    for (final unsafe in ['../escape.txt', '/abs.txt', 'C:/win.txt']) {
      test('unsafe entry path $unsafe', () {
        expectArchiveError(
          rawZip({
            'data.json': jsonBytes(validManifest()),
            unsafe: [1],
          }),
          contains('unsafe path'),
        );
      });
    }

    test('manifest that is not UTF-8', () {
      expectArchiveError(
        rawZip({
          'data.json': [0xff, 0xfe, 0x00],
        }),
        contains('not valid UTF-8'),
      );
    });

    test('manifest that is not JSON', () {
      expectArchiveError(
        rawZip({'data.json': utf8.encode('{nope')}),
        contains('not valid JSON'),
      );
    });

    test('manifest that is not an object', () {
      expectArchiveError(
        rawZip({
          'data.json': jsonBytes([1, 2]),
        }),
        contains('must be a JSON object'),
      );
    });
  });

  group('enforces limits', () {
    final bytes = rawZip({
      'data.json': jsonBytes(validManifest()),
      'a.bin': List.filled(64, 0),
      'b.bin': List.filled(64, 0),
    });

    test('archive size', () {
      expect(
        () =>
            EzpReader(limits: EzpLimits(maxArchiveBytes: bytes.length - 1))
                .read(bytes),
        throwsA(isA<EzpArchiveException>()),
      );
    });

    test('entry count', () {
      expect(
        () => const EzpReader(limits: EzpLimits(maxEntries: 2)).read(bytes),
        throwsA(isA<EzpArchiveException>()),
      );
    });

    test('single entry size', () {
      expect(
        () => const EzpReader(limits: EzpLimits(maxEntryBytes: 63)).read(bytes),
        throwsA(isA<EzpArchiveException>()),
      );
    });

    test('total uncompressed size', () {
      expect(
        () =>
            const EzpReader(limits: EzpLimits(maxTotalBytes: 100)).read(bytes),
        throwsA(isA<EzpArchiveException>()),
      );
    });
  });

  test('surfaces manifest violations as PackageFormatException', () {
    final manifest = validManifest()..['version'] = 1;
    expect(
      () => reader.read(rawZip({'data.json': jsonBytes(manifest)})),
      throwsA(
        isA<PackageFormatException>().having(
          (e) => e.issues.single.path,
          'path',
          'version',
        ),
      ),
    );
  });

  group('normalizeEntryName', () {
    test('accepts and normalises relative paths', () {
      expect(EzpReader.normalizeEntryName('a/./b/../c.png'), 'a/c.png');
    });

    test('rejects empty, root, and escaping paths', () {
      for (final name in ['', '.', '..', '../x', '/x', 'D:/x']) {
        expect(EzpReader.normalizeEntryName(name), isNull, reason: name);
      }
    });
  });
}
