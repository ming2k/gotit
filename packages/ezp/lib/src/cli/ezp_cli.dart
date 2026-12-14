import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../archive/ezp_archive.dart';
import '../archive/ezp_writer.dart';
import '../model/parsed_package.dart';
import '../model/question_type.dart';
import '../schema/ezp_schema.dart';
import '../spec.dart';
import '../validation/import_issue.dart';
import 'exit_codes.dart';
import 'package_source.dart';
import 'version.dart';

/// Entry point of the `ezp` command-line toolchain.
///
/// Output streams are injected so tests can run the CLI in-process.
final class EzpCli {
  /// Destination of normal output.
  final StringSink out;

  /// Destination of diagnostics and errors.
  final StringSink err;

  /// Creates a CLI writing to [out] and [err].
  EzpCli({required this.out, required this.err});

  /// Runs [args] and returns the process exit code (see [ExitCodes]).
  Future<int> run(List<String> args) async {
    final runner =
        CommandRunner<int>(
            'ezp',
            'Author, validate, and pack .ezp question-bank packages '
                '(format version ${EzpSpec.version}).',
          )
          ..argParser.addFlag(
            'version',
            negatable: false,
            help: 'Print the toolchain version.',
          )
          ..addCommand(_ValidateCommand(this))
          ..addCommand(_InspectCommand(this))
          ..addCommand(_PackCommand(this))
          ..addCommand(_SchemaCommand(this));

    try {
      final parsed = runner.parse(args);
      if (parsed['version'] == true) {
        out.writeln('ezp $ezpToolVersion (format v${EzpSpec.version})');
        return ExitCodes.ok;
      }
      return await runner.runCommand(parsed) ?? ExitCodes.ok;
    } on UsageException catch (error) {
      err
        ..writeln(error.message)
        ..writeln()
        ..writeln(error.usage);
      return ExitCodes.usage;
    }
  }
}

abstract base class _EzpCommand extends Command<int> {
  final EzpCli cli;

  _EzpCommand(this.cli);

  StringSink get out => cli.out;
  StringSink get err => cli.err;

  ArgResults get args => argResults!;

  bool get jsonOutput => args['format'] == 'json';

  void addFormatOption() {
    argParser.addOption(
      'format',
      allowed: ['text', 'json'],
      defaultsTo: 'text',
      help: 'Output format. `json` is stable for scripts and CI.',
    );
  }

  List<String> requirePaths({int? exactly}) {
    final rest = args.rest;
    if (rest.isEmpty || (exactly != null && rest.length != exactly)) {
      usageException(
        exactly == 1
            ? 'Expected exactly one path.'
            : 'Expected at least one path.',
      );
    }
    return rest;
  }

  void writeJson(Object? value) =>
      out.writeln(const JsonEncoder.withIndent('  ').convert(value));
}

Map<String, int> _countByType(ParsedPackage package) {
  final counts = <String, int>{
    for (final type in QuestionType.authorable) type.protocolValue: 0,
  };
  void visitQuestion(ParsedQuestion question) {
    counts.update(question.type.protocolValue, (n) => n + 1);
    question.children.forEach(visitQuestion);
  }

  void visitNode(ParsedNode node) {
    node.questions.forEach(visitQuestion);
    node.children.forEach(visitNode);
  }

  package.nodes.forEach(visitNode);
  counts.removeWhere((_, n) => n == 0);
  return counts;
}

final class _ValidateCommand extends _EzpCommand {
  _ValidateCommand(super.cli) {
    addFormatOption();
  }

  @override
  String get name => 'validate';

  @override
  String get description =>
      'Validate .ezp archives, source directories, or data.json manifests.';

  @override
  String get invocation => 'ezp validate <path>...';

  @override
  Future<int> run() async {
    final results = <Map<String, Object?>>[];
    var exitCode = ExitCodes.ok;

    for (final path in requirePaths()) {
      final result = <String, Object?>{'path': path};
      try {
        final loaded = loadPackage(path);
        result
          ..['valid'] = true
          ..['name'] = loaded.package.name
          ..['questions'] = loaded.package.totalQuestions
          ..['nodes'] = loaded.package.totalNodes;
      } on PathNotFoundException {
        result
          ..['valid'] = false
          ..['error'] = 'No such file or directory.';
        exitCode = ExitCodes.noInput;
      } on PackageFormatException catch (error) {
        result
          ..['valid'] = false
          ..['issues'] = [for (final issue in error.issues) issue.toJson()];
        if (exitCode == ExitCodes.ok) exitCode = ExitCodes.dataError;
      } on EzpArchiveException catch (error) {
        result
          ..['valid'] = false
          ..['error'] = error.message;
        if (exitCode == ExitCodes.ok) exitCode = ExitCodes.dataError;
      }
      results.add(result);
    }

    if (jsonOutput) {
      writeJson({'results': results});
      return exitCode;
    }

    for (final result in results) {
      final path = result['path'];
      if (result['valid'] == true) {
        out.writeln(
          'PASS $path: "${result['name']}", ${result['questions']} '
          'questions in ${result['nodes']} nodes',
        );
        continue;
      }
      out.writeln('FAIL $path');
      final issues = result['issues'] as List<Object?>?;
      if (issues != null) {
        for (final issue in issues.cast<Map<String, String>>()) {
          final at = issue['path']!;
          out.writeln('  - ${at.isEmpty ? '' : '$at: '}${issue['message']}');
        }
      } else {
        out.writeln('  - ${result['error']}');
      }
    }
    return exitCode;
  }
}

final class _InspectCommand extends _EzpCommand {
  _InspectCommand(super.cli) {
    addFormatOption();
  }

  @override
  String get name => 'inspect';

  @override
  String get description =>
      'Summarise a valid package: identity, structure, and assets.';

  @override
  String get invocation => 'ezp inspect <path>';

  @override
  Future<int> run() async {
    final path = requirePaths(exactly: 1).single;
    final LoadedPackage loaded;
    try {
      loaded = loadPackage(path);
    } on PathNotFoundException {
      err.writeln('$path: No such file or directory.');
      return ExitCodes.noInput;
    } on PackageFormatException catch (error) {
      err.writeln(error.summary);
      return ExitCodes.dataError;
    } on EzpArchiveException catch (error) {
      err.writeln(error.message);
      return ExitCodes.dataError;
    }

    final package = loaded.package;
    final byType = _countByType(package);
    if (jsonOutput) {
      writeJson({
        'path': path,
        'source': loaded.kind.name,
        'format': EzpSpec.formatName,
        'version': EzpSpec.version,
        'name': package.name,
        'description': package.description,
        'contentHash': loaded.contentHash,
        'nodes': package.totalNodes,
        'questions': package.totalQuestions,
        'questionsByType': byType,
        'assets': [
          for (final entry in loaded.assets.entries)
            {'path': entry.key, 'bytes': entry.value},
        ],
      });
      return ExitCodes.ok;
    }

    out
      ..writeln('Name:        ${package.name}')
      ..writeln('Source:      ${loaded.kind.name}');
    if (package.description case final description?
        when description.isNotEmpty) {
      out.writeln('Description: $description');
    }
    if (loaded.contentHash case final hash?) {
      out.writeln('SHA-256:     $hash');
    }
    out
      ..writeln('Nodes:       ${package.totalNodes}')
      ..writeln('Questions:   ${package.totalQuestions}');
    for (final entry in byType.entries) {
      out.writeln('  ${entry.key.padRight(16)}${entry.value}');
    }
    out.writeln('Assets:      ${loaded.assets.length}');
    for (final entry in loaded.assets.entries) {
      out.writeln('  ${entry.key} (${entry.value} bytes)');
    }
    return ExitCodes.ok;
  }
}

final class _PackCommand extends _EzpCommand {
  _PackCommand(super.cli) {
    argParser
      ..addOption(
        'output',
        abbr: 'o',
        help:
            'Archive to write. Defaults to <directory>.ezp next to the '
            'source directory.',
      )
      ..addFlag(
        'check',
        negatable: false,
        help:
            'Write nothing; exit ${ExitCodes.stale} if the output is '
            'missing or differs from a fresh pack.',
      );
  }

  @override
  String get name => 'pack';

  @override
  String get description =>
      'Validate a source directory and pack it into a reproducible .ezp.';

  @override
  String get invocation => 'ezp pack <directory> [-o <file.ezp>] [--check]';

  @override
  Future<int> run() async {
    final source = requirePaths(exactly: 1).single;
    final root = Directory(source);
    if (!root.existsSync()) {
      err.writeln('$source: No such directory.');
      return ExitCodes.noInput;
    }
    final manifestFile = File(p.join(source, EzpSpec.dataFileName));
    if (!manifestFile.existsSync()) {
      err.writeln('$source: missing ${EzpSpec.dataFileName}.');
      return ExitCodes.noInput;
    }

    final output =
        args['output'] as String? ??
        p.join(
          p.dirname(p.normalize(p.absolute(source))),
          '${p.basename(p.normalize(p.absolute(source)))}${EzpSpec.fileExtension}',
        );

    final Object? manifest;
    try {
      manifest = jsonDecode(manifestFile.readAsStringSync());
    } on FormatException catch (error) {
      err.writeln('${manifestFile.path}: invalid JSON: ${error.message}');
      return ExitCodes.dataError;
    }
    if (manifest is! Map<String, dynamic>) {
      err.writeln('${manifestFile.path}: must be a JSON object.');
      return ExitCodes.dataError;
    }

    final assets = {
      for (final entry in collectAssets(root).entries)
        entry.key: entry.value.readAsBytesSync(),
    };

    final List<int> bytes;
    try {
      bytes = const EzpWriter().write(manifest, assets: assets);
    } on PackageFormatException catch (error) {
      err.writeln(error.summary);
      return ExitCodes.dataError;
    } on EzpArchiveException catch (error) {
      err.writeln(error.message);
      return ExitCodes.dataError;
    }

    final target = File(output);
    if (args['check'] == true) {
      final current = target.existsSync() ? target.readAsBytesSync() : null;
      if (current == null || !_sameBytes(current, bytes)) {
        err.writeln(
          '$output is out of date. Run `ezp pack $source -o $output`.',
        );
        return ExitCodes.stale;
      }
      out.writeln('UP-TO-DATE $output');
      return ExitCodes.ok;
    }

    try {
      target.parent.createSync(recursive: true);
      target.writeAsBytesSync(bytes, flush: true);
    } on FileSystemException catch (error) {
      err.writeln('$output: ${error.message}');
      return ExitCodes.ioError;
    }
    out.writeln(
      'PACKED $output (${bytes.length} bytes, ${assets.length} assets)',
    );
    return ExitCodes.ok;
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

final class _SchemaCommand extends _EzpCommand {
  _SchemaCommand(super.cli) {
    argParser
      ..addOption(
        'output',
        abbr: 'o',
        help: 'Write the schema to this file instead of stdout.',
      )
      ..addFlag(
        'check',
        negatable: false,
        help: 'With --output: exit ${ExitCodes.stale} if the file differs.',
      );
  }

  @override
  String get name => 'schema';

  @override
  String get description =>
      'Print the JSON Schema (draft 2020-12) of data.json.';

  @override
  Future<int> run() async {
    final schema = EzpSchema.encode();
    final output = args['output'] as String?;
    if (output == null) {
      if (args['check'] == true) usageException('--check requires --output.');
      out.write(schema);
      return ExitCodes.ok;
    }
    final file = File(output);
    if (args['check'] == true) {
      if (!file.existsSync() || file.readAsStringSync() != schema) {
        err.writeln('$output is out of date. Run `ezp schema -o $output`.');
        return ExitCodes.stale;
      }
      out.writeln('UP-TO-DATE $output');
      return ExitCodes.ok;
    }
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(schema, flush: true);
    } on FileSystemException catch (error) {
      err.writeln('$output: ${error.message}');
      return ExitCodes.ioError;
    }
    out.writeln('WROTE $output');
    return ExitCodes.ok;
  }
}
