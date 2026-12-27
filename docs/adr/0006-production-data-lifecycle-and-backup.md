# ADR-0006: Production Data Lifecycle, Versioned Migrations, and Backup/Restore

- **Status**: Accepted; cross-version restore amended by [ADR-0017](0017-practice-centered-review-loop.md) §2.7
- **Proposed amendment** [ADR-0022: Library maintenance and recovery](0022-library-maintenance-and-recovery.md)
- **Date**: 2026-11-09
- **Deciders**: Engineering Team
- **Supersedes**: The destructive upgrade policy in [ADR-0005](0005-ezp-format-v2-and-hard-reset.md)

---

## 1. Context

ADR-0005 deliberately implemented a canonical-schema hard reset: every `schemaVersion` change dropped all tables and rebuilt the database. That policy was acceptable only while the application was pre-1.0 and had no production users. It is incompatible with a production learning application because a single schema change would erase every imported question bank, answer record, SRS schedule, study session, collection, and AI conversation.

The application also has no user-initiated backup or restore path. Users invest hours in imported packages and review history; storing that data in one device-local SQLite file without export is an unacceptable data-loss risk.

The current schema is version 22. No production build has shipped, so preserving those databases would perpetuate a pre-production artifact rather than protect real users.

---

## 2. Decision

### 2.1 Clean baseline, append-only migrations

- The first production schema becomes **`schemaVersion = 1`**. Existing pre-production v22 databases are explicitly unsupported and are discarded once by `AppDatabase.discardPreProductionDatabase`. No migration from version 22 is written. This is a deliberate clean break, not a compatibility layer; any other unexpected version is left untouched and rejected by the normal downgrade guard.
- `AppDatabase` keeps a single `onCreate` baseline schema and an ordered, append-only migration registry:

```dart
typedef SchemaMigration = Future<void> Function(DatabaseExecutor db);

const Map<int, SchemaMigration> migrations = {
  // 2: _migrateToV2,
};
```

- `onUpgrade` runs every migration from `oldVersion + 1` through `newVersion` inside one transaction. If any step fails, the transaction rolls back and the app surfaces a startup failure rather than opening a half-migrated database.
- `onDowngrade` **throws** `UnsupportedError`. It never deletes user data. A downgrade is a deployment error, not a data-reset command.
- `PRAGMA foreign_keys = ON`, `PRAGMA journal_mode = WAL`, and `PRAGMA busy_timeout = 5000` are applied on every connection. Documentation must match the executable code.
- Every migration is covered by a test that creates the previous schema, runs the migration, and verifies both structure and representative user data.

### 2.2 User-initiated backup and restore

The production backup format is **`.gotitbackup`**, a ZIP container with a strict manifest:

```text
manifest.json
quiz.db
packages/<contentHash>/...
```

- `manifest.json` declares `format: "gotit-backup"`, `version: 1`, `createdAt`, `appVersion`, `schemaVersion`, and a SHA-256 digest of `quiz.db`.
- Export captures a consistent database snapshot using SQLite `VACUUM INTO` and copies only package asset directories referenced by `books.contentHash`.
- Restore validates archive entry count, uncompressed size, path safety, manifest version, schema version, and the database digest **before** touching the live database.
- Restore is staged and atomic: the live database is renamed to a rollback file, the staged database is moved into place, and the old file is deleted only after the new database opens and passes an integrity check. On any failure, the rollback file is restored.
- A backup produced by a newer schema version is rejected with an explicit message. A backup from an older schema is upgraded in staging with the same migrations as an app upgrade (amended by [ADR-0017](0017-practice-centered-review-loop.md) §2.7).
- Restore is a user-initiated operation available only from Settings → Data & Storage. It is never triggered implicitly by an update.

### 2.3 Data ownership

- Backups contain all local data, including AI chat history. They are created only when the user requests them and are never uploaded by the application.
- Export and restore progress is visible and cancellable before the destructive swap begins.
- The existing "Reset All Data" action remains, but it is not a substitute for backup and must state that no recovery is possible.

---

## 3. Consequences

### Positive

- Future schema changes preserve user data and can be reviewed as explicit, tested migrations.
- Users can move or recover their entire learning history.
- A failed migration or restore leaves the previous database intact instead of silently deleting data.
- Documentation and runtime PRAGMAs become truthful.

### Negative / Trade-offs

- Every schema change now requires DDL, a migration test, and release sequencing.
- Backups can be large because they include package images and chat history.
- Restore requires closing the database and reloading application state; it is intentionally an explicit, disruptive action.

---

## 4. Alternatives Considered

- **Keep the hard reset and freeze the schema forever.** Rejected: any future column, index, or constraint fix would either be impossible or destroy user data.
- **Logical JSON export instead of a database snapshot.** Rejected for the first production iteration: it duplicates every table's serialization logic, increases the risk of silent field loss, and cannot guarantee referential integrity as cheaply as a SQLite snapshot.
- **Cross-version backup import with automatic migration.** Rejected: it couples backup compatibility to an arbitrary old application build and makes failure recovery much harder. Matching-version restore followed by normal migrations is simpler and safer.

---

## 5. Related

- [Database Design](../explanation/database-design.md)
- [Backup Format Reference](../reference/backup-format.md)
- [ADR-0005: EZP Format v2 and Canonical-Schema Hard Reset](0005-ezp-format-v2-and-hard-reset.md)
