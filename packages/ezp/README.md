# ezp

Reference implementation of the `.ezp` question-bank package format (version 2), used by the GotIt app and its tooling. Pure Dart: no Flutter dependency.

The normative specification is the [EZP Package Format reference](../../docs/reference/package-format.md); the design rationale is [ADR-0019](../../docs/adr/0019-standalone-ezp-package-and-cli.md).

## Library

```dart
import 'dart:io';

import 'package:ezp/ezp.dart';

void main() {
  final archive = const EzpReader().read(File('bank.ezp').readAsBytesSync());
  print('${archive.package.name}: ${archive.package.totalQuestions} questions');
}
```

| API | Purpose |
| :--- | :--- |
| `PackageValidator.parse` | Validate a decoded `data.json`; throws `PackageFormatException` with every `ImportIssue`. |
| `EzpReader.read` | Decode an untrusted archive within `EzpLimits`; pure and synchronous. |
| `EzpWriter.write` | Produce a validated, byte-for-byte reproducible archive. |
| `EzpSchema.encode` | The JSON Schema (draft 2020-12) of `data.json`. |
| `EzpSpec` | Normative constants shared by everything above. |

## CLI

From the repository root (a pub workspace):

```bash
dart run ezp validate path/to/bank/ other.ezp   # exit 65 if any input is invalid
dart run ezp inspect bank.ezp --format=json
dart run ezp pack path/to/bank/ -o bank.ezp     # --check to verify instead of write
dart run ezp schema -o packages/ezp/schema/ezp-v2.schema.json
```

Exit codes follow `sysexits.h`: `0` success, `1` stale output under `--check`, `64` usage, `65` invalid package, `66` missing input, `74` I/O error.

## Development

```bash
cd packages/ezp
dart analyze --fatal-infos
dart test
```

`schema/ezp-v2.schema.json` is generated. After changing `EzpSpec`, `QuestionType`, or `EzpSchema`, regenerate it with `dart run ezp schema -o schema/ezp-v2.schema.json`; `test/ezp_schema_test.dart` fails until you do.
