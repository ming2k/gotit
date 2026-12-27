# Changelog

## Unreleased

- Verify ZIP structure and checksums for the manifest and assets using `archive` 4.7.1 or later.
- Report unreadable ZIP content as `EzpArchiveException`. Reject duplicate normalized paths and symbolic links before importing a bank.

## 2.0.0

- Initial release as a standalone package, implementing `.ezp` format version 2.
- `EzpReader` and `EzpWriter` with ZIP-signature checking, archive limits, and reproducible output.
- Full JSON paths on every `ImportIssue`.
- Generated JSON Schema (draft 2020-12) and the `ezp` CLI (`validate`, `inspect`, `pack`, `schema`).
