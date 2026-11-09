# ADR-0011: Isolated Package Import and Atomic Asset Installation

- **Status**: Accepted
- **Date**: 2026-11-09
- **Deciders**: Engineering Team

---

## 1. Context

The `.ezp` importer already validates archive paths, entry counts, and uncompressed sizes, and it writes questions inside one database transaction. Two production gaps remained:

1. Archive hashing, ZIP decoding, JSON parsing, and asset extraction ran on the Flutter UI isolate. A permitted 100 MB archive (200 MB uncompressed) could block frames, trigger an ANR, or exhaust memory on a low-end device.
2. The database transaction committed before the asset directory was installed. If the final rename failed, the app reported an import failure but left a book row with missing images.

---

## 2. Decision

### 2.1 Isolate boundary

- Move byte hashing, ZIP decoding, manifest validation, JSON parsing, and asset extraction into a background isolate using `Isolate.run` with transferable bytes.
- The isolate returns a serializable `PreparedImport` value: content hash, validated `ParsedPackage`, archive metadata, and a staged asset directory path.
- Database persistence stays on the main isolate because `sqflite` is platform-channel based.

### 2.2 Atomic install with compensation

- Assets are extracted into a unique staging directory under `packages/.staging/<uuid>`.
- The database import runs in one transaction that also records the book's content hash.
- Only after the transaction commits is the staging directory renamed to `packages/<contentHash>`.
- If the rename fails, the importer deletes the newly created book (cascading all child rows) and the staging directory, then reports failure. The database never references a missing asset directory.
- If the process dies between commit and rename, startup reconciliation removes book rows whose asset directory is absent **and** whose archive declared assets. The manifest records whether assets were expected.
- A duplicate content hash is detected before extraction and returns the existing book without writing anything.

### 2.3 Resource limits

- Archive: 100 MB compressed, 200 MB uncompressed, 5,000 entries, 50 MB per entry.
- Reject absolute paths, `..` traversal, backslash-normalized escapes, symlinks, and entries outside the staging root.
- Validate the EZP manifest and all question types before any database write.
- Report progress through a `ValueNotifier`/callback that is safe to marshal across the isolate boundary.

### 2.4 Tests

- Unit tests cover path traversal, oversized archives, duplicate imports, malformed manifests, and asset rollback.
- A failure-injection test makes the final rename fail and asserts that no book row remains.
- A large-package test verifies that the UI isolate is not used for archive decoding (the isolate entry point is invoked directly in tests).

---

## 3. Consequences

### Positive

- Importing large packages no longer blocks the UI or risks an ANR.
- The database and asset directory cannot diverge after a reported failure.
- Import behavior is deterministic and testable without a device.

### Negative / Trade-offs

- Isolate transfer copies or transfers large byte buffers; peak memory remains bounded by the archive limits.
- Startup reconciliation adds work on first launch after an interrupted import.
- The importer has more moving parts, so failure-injection tests are mandatory.

---

## 4. Alternatives Considered

- **Use `compute` with a top-level function and pass file paths instead of bytes.** Rejected: file access in a background isolate is fine, but passing paths makes tests and platform channel mocking more complex; transferring bytes keeps the isolate pure and hermetic.
- **Install assets before the database transaction.** Rejected: a database failure would leave orphan files, and duplicate detection would require filesystem scans.
- **Accept eventual inconsistency and clean up later.** Rejected: missing images are user-visible corruption and would make backup/restore unreliable.

---

## 5. Related

- [EZP Package Format](../reference/package-format.md)
- [Architecture Overview](../explanation/architecture-overview.md)
- [ADR-0006: Production Data Lifecycle, Versioned Migrations, and Backup/Restore](0006-production-data-lifecycle-and-backup.md)
