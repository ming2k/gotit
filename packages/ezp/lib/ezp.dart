/// Reference implementation of the `.ezp` question-bank package format.
///
/// - [PackageValidator] parses and strictly validates a `data.json` manifest.
/// - [EzpReader] decodes an untrusted `.ezp` archive within [EzpLimits].
/// - [EzpWriter] produces deterministic, validated archives.
/// - [EzpSchema] exposes the JSON Schema that editors can use for authoring.
library;

export 'src/archive/ezp_archive.dart';
export 'src/archive/ezp_reader.dart';
export 'src/archive/ezp_writer.dart';
export 'src/model/cloze_template.dart';
export 'src/model/parsed_package.dart';
export 'src/model/question_choice.dart';
export 'src/model/question_type.dart';
export 'src/schema/ezp_schema.dart';
export 'src/spec.dart';
export 'src/validation/import_issue.dart';
export 'src/validation/package_validator.dart';
