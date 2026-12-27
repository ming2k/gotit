# Backup Format Reference

## Overview

A `.gotitbackup` file is a ZIP archive of the local library. Export is
available in **Settings → Data & Storage → Backup & Restore**. Choose
**Restore from Backup** there or on the empty Library screen. Both entry
points require confirmation. **Restore replaces the whole library**, including
test history that may remain after all question banks have been deleted.

A [question bank package](package-format.md) adds one bank to the library.
Use the backup format to transfer progress, history and associated assets.

## Export and sharing

GotIt creates a temporary archive before opening the system share sheet.
Check the destination before removing any local data.

| Share result | Meaning |
| :--- | :--- |
| Shared | The system reported a handoff to the selected app. Check that the app saved the file. |
| Dismissed | The file remains in temporary storage. Retry starts a new export. |
| Unconfirmed | The platform could not confirm the handoff. Check the destination or retry. |

Export reads package references from the database snapshot. It includes each
referenced package directory once, even when only an archived test uses it.
SQLite 3.27 and later use `VACUUM INTO`. Older engines checkpoint the
write-ahead log, close the database briefly and compact a copy offline.
Both paths produce the same archive format.

The app finishes writing and checking the archive before renaming it into
place. Cancelling before that rename preserves any existing destination file.

## Archive Layout

```text
manifest.json
quiz.db
packages/<contentHash>/...
```

| Entry | Required | Description |
| :--- | :--- | :--- |
| `manifest.json` | Yes | UTF-8 JSON metadata and database digest. |
| `quiz.db` | Yes | A complete SQLite snapshot that can open without a separate write-ahead log. |
| `packages/<contentHash>/...` | No | Images and other assets for question banks and archived tests. |

The archive must contain exactly one root-level manifest and database.
Package directory names use letters, digits, hyphens and underscores.

## Manifest

```json
{
  "format": "gotit-backup",
  "version": 1,
  "schemaVersion": 4,
  "appVersion": "1.2.2+8",
  "createdAt": 1798416000000,
  "databaseSha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "bookCount": 3,
  "questionCount": 420
}
```

| Field | Type | Meaning |
| :--- | :--- | :--- |
| `format` | String | Always `gotit-backup`. |
| `version` | Integer | The archive format version. This build reads and writes version `1`. |
| `schemaVersion` | Integer | SQLite schema version, from `1` through the current `AppDatabase.schemaVersion`. |
| `appVersion` | String | Application version and build number at export. |
| `createdAt` | Integer | Unix epoch milliseconds at export. |
| `databaseSha256` | String | SHA-256 digest of `quiz.db` as 64 lowercase hexadecimal characters. |
| `bookCount` | Integer | Number of rows in `books` at export. |
| `questionCount` | Integer | Number of rows in `questions` at export. |

A newer schema requires an updated app. For an older schema, GotIt runs
the same migrations as an app upgrade on a temporary copy. Schema 3 removes
[obsolete schedules](../adr/0021-retire-scheduling.md). Schema 4 reconstructs
[test papers](../explanation/database-design.md) using the question data
available in the archive. The source archive remains unchanged.

## Validation and Safety Limits

Export and restore allow up to **2 GiB compressed**, **4 GiB uncompressed**
and **100,000 entries**. Restore unpacks into a private staging directory
and checks the following before replacing live data.

- ZIP verification must succeed. The reader rejects duplicate paths,
  symbolic links, path traversal and entries outside the archive layout,
  including SQLite sidecar files and pending import markers.
- The manifest must identify a supported format and schema. Its digest must
  match the extracted `quiz.db`.
- SQLite `integrity_check` must return `ok`. The database `user_version`
  must match the manifest.
- After any migration, the staged database must pass integrity and version
  checks for the current schema. All required tables must exist and
  `foreign_key_check` must find no violations.

If validation fails or the learner cancels before installation, the current
library stays in place. Cancellation takes effect at the next progress update.

## Atomic Restore

The app blocks navigation and other library maintenance during installation.
The replacement spans two filesystem locations. A journal lets the app
recover both after an interruption.

1. Checkpoint SQLite and remove stale rollback copies. Close the database
   and confirm that its write-ahead log is empty or absent.
2. Write and flush `quiz.db.restore-marker`. Rename the live database to
   `quiz.db.pre-restore` and copy the validated database into place.
3. Rename the live package directory to `packages.pre-restore`. Install the
   staged assets or create an empty directory when the backup has none.
4. Reopen and validate the installed database. **Deleting the marker commits
   the restore.** The app then discards old copies and refreshes every tab.

Before commit, a failure restores each available rollback copy. A marker
at startup triggers the same recovery before normal database access. If
recovery cannot finish, GotIt stops access and offers a retry. Keep the
backup until recovery succeeds.

After commit, a cleanup failure leaves the new library active. GotIt retries
cleanup at startup and requires it to finish before another installation.
The previous copies provide no user-facing undo after commit.

## Privacy

A backup contains answer records, starred questions, test history, AI
conversations and package assets. Treat it as private. GotIt hands the file
to the system share sheet and never uploads it itself. The platform secure
store keeps AI credentials outside the archive.

## Related

- [ADR-0006 on production data and backups](../adr/0006-production-data-lifecycle-and-backup.md)
- [ADR-0017 on cross-version restore](../adr/0017-practice-centered-review-loop.md)
- [Proposed ADR-0022 on library maintenance and recovery](../adr/0022-library-maintenance-and-recovery.md)
