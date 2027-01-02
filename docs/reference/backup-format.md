# Backup Format Reference

## Overview

A `.gotitbackup` file is a ZIP archive. Choose **Restore from Backup** in
**Settings → Data & Storage** or on an empty Library. The confirmation dialog
identifies what will change.

| Scope | How to export | What restoring changes |
| :--- | :--- | :--- |
| One bank | Library → bank’s **Quick Actions** → **Export bank and progress** | Adds the selected bank. If its package already exists, asks before replacing that bank and its records. |
| Whole library | Settings → Data & Storage → **Export Library Backup** | Replaces all banks and records, including archived test history. |

A [question bank package](package-format.md) adds questions without personal
learning records. Choose a backup to transfer progress, history and assets.

## Export and sharing

GotIt creates a temporary archive before opening the system share sheet.
Check the destination before removing any local data.

| Share result | Meaning |
| :--- | :--- |
| Shared | The system reported a handoff to the selected app. Check that the app saved the file. |
| Dismissed | The file remains in temporary storage. Retry starts a new export. |
| Unconfirmed | The platform could not confirm the handoff. Check the destination or retry. |

A full export reads package references from the database snapshot. It includes each
referenced package directory once, even when only an archived test uses it.
SQLite 3.27 and later use `VACUUM INTO`. Older engines checkpoint the
write-ahead log, close the database briefly and compact a copy offline.
Both paths produce the same archive format.

A single-bank export copies the selected bank into a fresh SQLite database
and packs only that bank’s resources. It includes the chapter tree, questions,
rounds, drafts, answer history, stars, tests and tutor conversations linked
to the bank. Tests retained after deleting a bank belong to the full library.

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

This example shows a schema 5 backup from an earlier release. New exports use schema 6.

```json
{
  "format": "gotit-backup",
  "version": 1,
  "schemaVersion": 5,
  "appVersion": "1.4.0+14",
  "createdAt": 1798761600000,
  "databaseSha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "bookCount": 3,
  "questionCount": 420
}
```

| Field | Type | Meaning |
| :--- | :--- | :--- |
| `format` | String | `gotit-backup` for the whole library or `gotit-bank` for one bank. Older readers reject the latter. |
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
available in the archive. Schema 5 preserves [practice rounds](../explanation/database-design.md#upgrading-practice-data),
including the fixed question order, resume position, drafts and answer
history. Schema 6 repairs comparisons and progress after earlier question
resets while retaining all submissions. The archive format stays at version 1.
The source archive remains unchanged.

For libraries from before schema 5, each question can contribute only its
last saved answer. An active bookmark becomes round 1 in its scope. Restoring
an earlier backup cannot recover answers already overwritten before export.

## Validation and Safety Limits

Export and restore allow up to **2 GiB compressed**, **4 GiB uncompressed**
and **100,000 entries**. Restore unpacks into a private staging directory
and checks the following before replacing live data.

- ZIP verification must succeed. The reader rejects duplicate paths,
  symbolic links, path traversal and entries outside the archive layout,
  including SQLite sidecar files and pending import markers.
- The manifest must identify a supported format and schema. Its digest must
  match the extracted `quiz.db`.
- For schema 5 and later, the manifest must report the stored bank and question row
  counts. A single-bank archive must include at least one answerable question.
  Its bank total excludes passage containers.
- Local Markdown images used by questions and archived test papers must have
  nonempty entries in the export and nonempty files in staging. The check
  skips web images and literal examples. It does not decode every image.
- SQLite `integrity_check` must return `ok`. The database `user_version`
  must match the manifest.
- After any migration, the staged database must pass integrity and version
  checks for the current schema. All required tables must exist and
  `foreign_key_check` must find no violations.
- A practice round must contain its recorded number of questions in consecutive
  positions. Each result must refer to the correct question and round.
  A previous answer must still count and come from outside the current round.
  A completed round must have a result for every item. Each stored draft must
  decode to a JSON array of strings.

If validation fails or the learner cancels before installation, the current
library stays in place. Cancellation takes effect at the next progress update.

## Single-bank restore

The archive must contain exactly one bank. Counts must match the manifest.
Every asset directory must belong to that bank. A matching package hash
requires explicit replacement confirmation, even if the two copies have
different names. A duplicate name alone causes no replacement. Export the
local copy first to keep both versions.

GotIt allocates fresh IDs in a staged copy of the local library, reconnects
all records, preserves unrelated resources and validates the merged database.
Allow space for the extracted archive and a copy of the current library.
The same atomic installation procedure then applies to both kinds of backup.

An old unfinished-import marker for the restored bank must not survive the
restore. Other pending imports still undergo startup reconciliation. If an
archived test shares an image path with the incoming bank, the two files must
have identical contents. A conflict stops installation.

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

A backup contains practice rounds, unsubmitted drafts, answer history,
starred questions, test history, AI conversations and package assets.
Both backup types retain submitted responses that **Reset this question**
removed from the visible history. Restoring a backup keeps those responses
out of progress and comparisons.
Treat it as private. GotIt hands the file
to the system share sheet and never uploads it itself. The platform secure
store keeps AI credentials outside the archive.

## Related

- [ADR-0006 on production data and backups](../adr/0006-production-data-lifecycle-and-backup.md)
- [ADR-0017 on cross-version restore](../adr/0017-practice-centered-review-loop.md)
- [Proposed ADR-0022 on library maintenance and recovery](../adr/0022-library-maintenance-and-recovery.md)
- [Proposed ADR-0027 on single-bank transfers](../adr/0027-single-bank-backup.md)
