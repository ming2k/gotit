# Backup Format Reference

## Overview

GotIt exports a complete library backup as a single ZIP container with the `.gotitbackup` extension. The archive is created only when the user requests it from **Settings → Data & Storage → Backup & Restore**. It is handed to the platform share sheet and is never uploaded by the application.

The format is implemented by `BackupService` (`lib/domain/services/backup_service.dart`) and the manifest model in `lib/data/models/backup_manifest.dart`.

---

## Archive Layout

```text
manifest.json
quiz.db
packages/<contentHash>/...
```

| Entry | Required | Description |
| :--- | :--- | :--- |
| `manifest.json` | Yes | UTF-8 JSON metadata and integrity digest. |
| `quiz.db` | Yes | A consistent SQLite snapshot created with `VACUUM INTO`. |
| `packages/<contentHash>/...` | No | Image and media assets referenced by imported question banks or archived tests. |

There must be exactly one root-level `manifest.json` and exactly one root-level `quiz.db`. Nested copies are rejected.

---

## Manifest

```json
{
  "format": "gotit-backup",
  "version": 1,
  "schemaVersion": 4,
  "appVersion": "1.0.0+1",
  "createdAt": 1780000000000,
  "databaseSha256": "64 lowercase hex characters",
  "bookCount": 3,
  "questionCount": 420
}
```

| Field | Type | Meaning |
| :--- | :--- | :--- |
| `format` | String | Must be exactly `gotit-backup`. |
| `version` | Integer | Backup format version. This build writes and reads `1`. |
| `schemaVersion` | Integer | SQLite schema version of `quiz.db`. Must be between `1` and the running application's `AppDatabase.schemaVersion`. |
| `appVersion` | String | Human-readable application version and build number. |
| `createdAt` | Integer | Unix epoch milliseconds at export time. |
| `databaseSha256` | String | SHA-256 of the `quiz.db` entry. |
| `bookCount` | Integer | Number of rows in `books` at export time. |
| `questionCount` | Integer | Number of rows in `questions` at export time. |

A backup from a newer `schemaVersion` is rejected; update the app to restore it. A backup from an older `schemaVersion` is upgraded in staging with `AppDatabase.migrator`, the same migrations an app upgrade runs, before it replaces the live database ([ADR-0017](../adr/0017-practice-centered-review-loop.md) §2.7). Version 3 discards obsolete review schedules from the staged copy ([ADR-0021](../adr/0021-retire-scheduling.md)). Version 4 reconstructs [test papers](../explanation/database-design.md) from the question data available in the backup. Export reads package references from the SQLite snapshot and includes each package directory once, even when only a submitted test references it.

---

## Validation and Safety Limits

Restore validates the archive before touching live data:

- Maximum compressed archive size: 2 GiB.
- Maximum uncompressed size: 4 GiB.
- Maximum entries: 100,000.
- Absolute paths, `..` traversal, and backslash-normalized escapes are rejected.
- The manifest format and version must match.
- `quiz.db` must match the manifest SHA-256.
- SQLite `PRAGMA integrity_check` must return `ok`.
- SQLite `PRAGMA user_version` must match the manifest's `schemaVersion`.
- An older database is then migrated in staging and must pass `integrity_check` again at `AppDatabase.schemaVersion`.

If any check fails, the live database and package directories are left unchanged.

---

## Atomic Restore

Restore is staged in a temporary directory and then installed:

1. The live database is renamed to `quiz.db.pre-restore`.
2. The validated staged database is copied into place.
3. The live package directory is renamed to `packages.pre-restore`.
4. The staged package directory is moved into place.
5. The database is reopened and the UI reloads through `AppDataRevision`.
6. Rollback copies are deleted only after the reopen succeeds.

Any failure during steps 1–5 restores the rollback files before surfacing the error. A restore marker is written before the swap; if the process dies mid-swap, the next startup rolls both the database and package roots back to their pre-restore copies before opening the database.

---

## Privacy

Backups contain the complete local library, including answer history, starred questions, test history, and AI conversation logs. They do not contain API keys: credentials live exclusively in the platform secure store and are not part of `quiz.db` or the manifest.

---

## Related

- [ADR-0006: Production Data Lifecycle, Versioned Migrations, and Backup/Restore](../adr/0006-production-data-lifecycle-and-backup.md)
- [Database Design](../explanation/database-design.md)
- [EZP Package Format](package-format.md)
