import 'dart:convert';
import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:ezp/src/cli/exit_codes.dart';
import 'package:ezp/src/cli/ezp_cli.dart';
import 'package:ezp/src/cli/version.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fixtures.dart';

final class _Run {
  final int code;
  final String out;
  final String err;

  _Run(this.code, this.out, this.err);
}

Future<_Run> _ezp(List<String> args) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await EzpCli(out: out, err: err).run(args);
  return _Run(code, out.toString(), err.toString());
}

void main() {
  late Directory tmp;
  late Directory source;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ezp_cli_test');
    source = Directory(p.join(tmp.path, 'bank'))..createSync();
    File(p.join(source.path, 'data.json'))
        .writeAsStringSync(jsonEncode(validManifest()));
    File(p.join(source.path, 'images', 'a.png'))
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    File(p.join(source.path, '.DS_Store')).writeAsBytesSync([0]);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  test('--version prints the toolchain and format version', () async {
    final run = await _ezp(['--version']);
    expect(run.code, ExitCodes.ok);
    expect(run.out, contains('ezp $ezpToolVersion (format v2)'));
  });

  test('unknown command is a usage error', () async {
    final run = await _ezp(['frobnicate']);
    expect(run.code, ExitCodes.usage);
    expect(run.err, contains('Could not find a command'));
  });

  group('pack', () {
    test('writes a reproducible archive next to the source, skipping hidden '
        'files', () async {
      final run = await _ezp(['pack', source.path]);
      expect(run.code, ExitCodes.ok, reason: run.err);

      final archive = File(p.join(tmp.path, 'bank.ezp'));
      final first = archive.readAsBytesSync();
      final decoded = const EzpReader().read(first);
      expect(decoded.assets.map((a) => a.path), ['images/a.png']);

      await _ezp(['pack', source.path]);
      expect(archive.readAsBytesSync(), first);
    });

    test('--check passes when current and fails when stale', () async {
      final out = p.join(tmp.path, 'out.ezp');
      expect(
        (await _ezp(['pack', source.path, '-o', out, '--check'])).code,
        ExitCodes.stale,
      );

      await _ezp(['pack', source.path, '-o', out]);
      expect(
        (await _ezp(['pack', source.path, '-o', out, '--check'])).code,
        ExitCodes.ok,
      );

      File(p.join(source.path, 'images', 'a.png')).writeAsBytesSync([9]);
      final stale = await _ezp(['pack', source.path, '-o', out, '--check']);
      expect(stale.code, ExitCodes.stale);
      expect(stale.err, contains('out of date'));
    });

    test('rejects an invalid manifest without writing', () async {
      File(p.join(source.path, 'data.json'))
          .writeAsStringSync('{"format":"ezp"}');
      final run = await _ezp(['pack', source.path]);
      expect(run.code, ExitCodes.dataError);
      expect(run.err, contains('Package format error'));
      expect(File(p.join(tmp.path, 'bank.ezp')).existsSync(), isFalse);
    });

    test('missing directory', () async {
      final run = await _ezp(['pack', p.join(tmp.path, 'nope')]);
      expect(run.code, ExitCodes.noInput);
    });
  });

  group('validate', () {
    test('accepts archives, directories, and bare manifests', () async {
      await _ezp(['pack', source.path]);
      final run = await _ezp([
        'validate',
        p.join(tmp.path, 'bank.ezp'),
        source.path,
        p.join(source.path, 'data.json'),
      ]);
      expect(run.code, ExitCodes.ok, reason: run.out);
      expect('PASS'.allMatches(run.out), hasLength(3));
    });

    test('reports every issue with its path and exits 65', () async {
      final manifest = validManifest();
      final question =
          ((manifest['nodes'] as List).single as Map)['questions'] as List;
      (question.single as Map)
        ..['answer'] = 'Z'
        ..['front'] = 'x';
      File(p.join(source.path, 'data.json'))
          .writeAsStringSync(jsonEncode(manifest));

      final run = await _ezp(['validate', source.path]);
      expect(run.code, ExitCodes.dataError);
      expect(run.out, contains('FAIL'));
      expect(run.out, contains('nodes[0].questions[0].answer'));
      expect(run.out, contains('nodes[0].questions[0].front'));
    });

    test('--format=json is machine readable', () async {
      final run = await _ezp([
        'validate',
        '--format=json',
        source.path,
        p.join(tmp.path, 'missing.ezp'),
      ]);
      expect(run.code, ExitCodes.noInput);
      final results =
          (jsonDecode(run.out) as Map<String, Object?>)['results']! as List;
      expect((results[0] as Map)['valid'], isTrue);
      expect((results[1] as Map)['valid'], isFalse);
    });

    test('requires a path', () async {
      expect((await _ezp(['validate'])).code, ExitCodes.usage);
    });
  });

  group('inspect', () {
    test('summarises structure, hash, and assets as JSON', () async {
      await _ezp(['pack', source.path]);
      final run = await _ezp([
        'inspect',
        '--format=json',
        p.join(tmp.path, 'bank.ezp'),
      ]);
      expect(run.code, ExitCodes.ok, reason: run.err);
      final summary = jsonDecode(run.out) as Map<String, Object?>;
      expect(summary['name'], 'Bank');
      expect(summary['source'], 'archive');
      expect(summary['questions'], 1);
      expect(summary['questionsByType'], {'multiple_choice': 1});
      expect(summary['contentHash'], hasLength(64));
      expect(summary['assets'], [
        {'path': 'images/a.png', 'bytes': 3},
      ]);
    });

    test('text output for a directory', () async {
      final run = await _ezp(['inspect', source.path]);
      expect(run.code, ExitCodes.ok);
      expect(run.out, contains('Name:        Bank'));
      expect(run.out, contains('images/a.png (3 bytes)'));
    });
  });

  group('schema', () {
    test('prints the schema to stdout', () async {
      final run = await _ezp(['schema']);
      expect(run.out, EzpSchema.encode());
    });

    test('--check detects a stale file', () async {
      final file = p.join(tmp.path, 'schema.json');
      expect(
        (await _ezp(['schema', '-o', file, '--check'])).code,
        ExitCodes.stale,
      );
      await _ezp(['schema', '-o', file]);
      expect(
        (await _ezp(['schema', '-o', file, '--check'])).code,
        ExitCodes.ok,
      );
    });

    test('--check without --output is a usage error', () async {
      expect((await _ezp(['schema', '--check'])).code, ExitCodes.usage);
    });
  });
}
