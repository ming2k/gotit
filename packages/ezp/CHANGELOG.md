# Changelog

## 2.0.0

- Initial release as a standalone package, implementing `.ezp` format version 2.
- `EzpReader` and `EzpWriter` with ZIP-signature checking, archive limits, and reproducible output.
- Full JSON paths on every `ImportIssue`.
- Generated JSON Schema (draft 2020-12) and the `ezp` CLI (`validate`, `inspect`, `pack`, `schema`).
