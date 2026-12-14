# ADR-0019: Standalone `ezp` Pure-Dart Package, CLI Toolchain, and JSON Schema

- **Status**: Accepted
- **Date**: 2026-12-14
- **Deciders**: Engineering Team
- **Amends**: [ADR-0011](0011-isolated-import-and-atomic-assets.md) (moves archive decoding and limits out of `PackagePreparer`)

---

## 1. Context

The `.ezp` v2 contract ([ADR-0005](0005-ezp-format-v2-and-hard-reset.md)) was implemented only inside the Flutter app:

1. **One implementation, one consumer.** The format model (`QuestionType`, `QuestionChoice`, `ClozeTemplate`), `PackageValidator`, and the archive-safety rules lived under `lib/data/models/` and `lib/domain/import/`. Authors could only find out whether a bank was valid by importing it on a device.
2. **Unvalidated demo archives.** `tool/build_demo_packages.sh` zipped `tool/demo_packages/*` with the system `zip` binary. Nothing validated the sources, and the archives embedded file timestamps, so rebuilding an unchanged bank produced a different content hash and a noisy binary diff.
3. **No machine-readable contract.** The [format reference](../reference/package-format.md) was prose only. Editors could not offer completion or inline errors, and nothing detected drift between the prose and `PackageValidator`.
4. **Mixed responsibilities.** `PackagePreparer` combined format decoding (ZIP signature, root `data.json`, limits, hashing) with app persistence policy (staging directories under the packages root).

---

## 2. Decision

### 2.1 Package boundary

Create `packages/ezp`, a pure-Dart package (no Flutter dependency) that owns the format:

| Module | Responsibility |
| :--- | :--- |
| `EzpSpec`, `EzpLimits` | Normative constants: format name, version, key sets, depth, default content format, archive ceilings. |
| `QuestionType`, `QuestionChoice`, `ClozeTemplate`, `ParsedPackage` | Format data model. |
| `PackageValidator`, `ImportIssue`, `PackageFormatException` | Strict validation with JSON-path issues. |
| `EzpReader`, `EzpArchive`, `EzpArchiveException` | Pure, synchronous decoding of untrusted archives within `EzpLimits`. |
| `EzpWriter` | Validated, reproducible archive encoding. |
| `EzpSchema` | JSON Schema (draft 2020-12) generated from `EzpSpec` and `QuestionType`. |
| `bin/ezp.dart` | The `ezp` CLI. |

The app depends on it through a [pub workspace](https://dart.dev/tools/pub/workspaces): the root `pubspec.yaml` lists `packages/ezp` under `workspace:`, and the package declares `resolution: workspace`. Both resolve against one `pubspec.lock`, so the app and the toolchain cannot run different dependency versions.

The app keeps only what is app policy. `PackagePreparer` (`lib/domain/import/package_preparer.dart`) runs `EzpReader` inside `Isolate.run` and writes `EzpArchive.assets` into the staging directory defined by ADR-0011. `BookImporter` and `PackageService` are unchanged apart from imports.

### 2.2 Reader hardening

`EzpReader.read` checks the ZIP signature (`PK\x03\x04` or `PK\x05\x06`) before decoding. `package:archive` 4.x returns an empty archive for arbitrary bytes, which previously surfaced as the misleading "a single data.json at the archive root is required" error for a renamed non-ZIP file.

### 2.3 Issue paths

Every `ImportIssue` carries the full JSON path of the offending field. Six issues (`type`, cloze `answer`, flashcard `front`/`back`, passage `questions`) previously reported a bare field name, which did not identify the question.

### 2.4 Reproducible writer

`EzpWriter.write` validates the manifest first, re-encodes it as two-space-indented JSON with a trailing newline, sorts entries by path, rejects unsafe, duplicate, or reserved (`data.json`) asset paths, and pins every timestamp to 1980-01-01T00:00:00Z. Equal inputs yield byte-identical archives and therefore equal content hashes.

### 2.5 CLI

| Command | Purpose | Exit codes |
| :--- | :--- | :--- |
| `ezp validate <path>...` | Validate archives, source directories, or bare `data.json` files. `--format=json` for CI. | `0` valid, `65` invalid, `66` missing input |
| `ezp inspect <path>` | Name, source kind, SHA-256, node and per-type question counts, assets. | `0`, `65`, `66` |
| `ezp pack <dir> [-o file]` | Validate and write a reproducible archive. `--check` compares instead of writing. | `0`, `1` stale, `65`, `66`, `74` I/O |
| `ezp schema [-o file]` | Print or write the JSON Schema. `--check` compares instead of writing. | `0`, `1` stale, `64` usage |

Exit codes follow BSD `sysexits.h` (`ExitCodes` in `packages/ezp/lib/src/cli/exit_codes.dart`). `EzpCli` takes injected output sinks, so `packages/ezp/test/cli_test.dart` exercises every command in-process.

### 2.6 Single source of truth for the schema

`EzpSchema.build()` derives object properties from the `EzpSpec` key sets and the type enum from `QuestionType.authorable`. The committed `packages/ezp/schema/ezp-v2.schema.json` is generated output. `ezp_schema_test.dart` fails when the file, the key sets, or the per-type branches drift. Rules JSON Schema cannot express (answers matching choice keys, balanced cloze markers, node depth, at least one answerable question) are stated in `description`s; `PackageValidator` stays authoritative.

### 2.7 Enforcement

- `tool/build_demo_packages.sh` packs every demo source with `dart run ezp pack`; `--check` fails on stale or orphaned archives.
- CI runs `dart analyze --fatal-infos` and `dart test` in `packages/ezp`, `ezp schema --check`, and `tool/build_demo_packages.sh --check`.

---

## 3. Consequences

### Positive

- Authors validate, inspect, and pack banks on any machine with the Dart SDK, with the exact rules the app enforces.
- Editors that support JSON Schema (VS Code, JetBrains) give completion and inline errors once `data.json` is mapped to the schema in editor settings. The mapping cannot live inside `data.json`: a `"$schema"` key is an unknown root field, which `PackageValidator` (and the released v1.1.0 app) rejects. Allowing it would be a format change that older apps cannot read.
- Demo archives are reproducible and validated before they ship.
- The format package is tested in isolation, without Flutter or SQLite.

### Negative / Trade-Offs

- One more package to version. `ezpToolVersion` is guarded against `pubspec.yaml` by `version_test.dart`.
- Regenerating the demo archives changed their content hashes once. Dev installs seed demos only on first launch (`DevDemoSeeder.seededPrefKey`), so existing installs are unaffected.

---

## 4. Alternatives Considered

1. **Keep the validator in the app and add a `tool/` script.** Rejected: a script importing `package:gotit` drags in Flutter, cannot run under plain `dart`, and cannot be reused by other producers of `.ezp` files.
2. **Separate repository published to pub.dev.** Rejected for now: the format and its only consumer change together. A workspace member keeps changes atomic and can still be published later because it has no path dependencies.
3. **Hand-written schema file.** Rejected: a second, unguarded definition of the format. Generating it from `EzpSpec` makes drift a test failure.

---

## 5. References

- [EZP Package Format reference](../reference/package-format.md)
- [How to Create a Question Package](../how-to/create-a-quiz-package.md)
- [ADR-0005: EZP Format v2 and Canonical-Schema Hard Reset](0005-ezp-format-v2-and-hard-reset.md)
- [ADR-0011: Isolated Package Import and Atomic Asset Installation](0011-isolated-import-and-atomic-assets.md)
