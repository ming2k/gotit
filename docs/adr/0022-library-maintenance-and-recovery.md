# ADR-0022: Library maintenance and recovery

- **Status** Proposed, awaiting maintainer ratification
- **Date** 2026-12-28
- **Proposed amendment** [ADR-0006](0006-production-data-lifecycle-and-backup.md) §§2.2–2.3
- **Related decisions** [ADR-0011](0011-isolated-import-and-atomic-assets.md) and [ADR-0017](0017-practice-centered-review-loop.md) §2.7

## Context

The library spans SQLite and a directory of package assets. A failed cleanup
after a successful restore could trigger rollback after the previous database
had already been deleted. The rollback handler then deleted the new database.
A separate problem arose when the initiating screen closed before it could
refresh other tabs. Those tabs could keep IDs from the previous library.

Export also depended on `VACUUM INTO`, introduced in [SQLite 3.27](https://www.sqlite.org/releaselog/3_27_0.html).
Some [supported Android versions](https://developer.android.com/reference/android/database/sqlite/package-summary)
ship older SQLite builds. A temporary export could also appear successful to
a learner who dismissed the system share sheet.

## Proposed decision

### Give the app ownership of library maintenance

`LibraryState` lives above the navigator. Its `run` method admits one import,
demo load, export, restore or reset at a time. It rejects overlapping requests.
Queuing a confirmed reset could apply it to a library restored in the meantime.

`runLibraryTask` presents progress on the root navigator. A modal barrier and
`PopScope` block tab switching and back navigation during the operation.
Cancellation takes effect at a progress callback. The last cancellation points
precede publication of the export and installation of the restore. Once
installation begins, the operation must reach commit or rollback.

Settings and the empty Library screen call the same `restoreLibrary` action.
Both require file selection and explicit replacement confirmation. Even an
empty Library can have archived tests. After a successful restore or database
reset, `markDataReplaced` changes the app revision and rebuilds all tabs. The
refresh runs even if the initiating widget has gone away.

### Make the commit point explicit

`BackupService` owns validation, migrations and SQLite connection management.
`RestoreJournal` owns the live paths, rollback copies and marker. The
[backup reference](../reference/backup-format.md#atomic-restore) defines the
file sequence. Removing the marker after reopening and validating the
installed database commits the restore. Only then can cleanup delete old
copies. A cleanup error may leave temporary files. It cannot start rollback.

A failure before commit and a process interruption use the same rollback
routine. A completed rename consumes its source, so another attempt can
continue with the remaining root. If recovery cannot finish,
`AppDatabase.suspend` prevents lazy reopening and `LibraryState.requireRecovery`
routes the learner to startup recovery.

A missing marker normally means the swap committed. If a legacy rollback
database is the only remaining copy, journal its recovery with any matching
assets. When both databases exist, check the live database before discarding
the previous one. If the check fails, preserve both and stop startup.

At startup, run restore recovery before the pre-production database check
and normal database opening. A recovery error stops startup. Once the
database opens, await package reconciliation before demo seeding and access
to the library. Reconciliation errors are logged. Running that cleanup in
the background could remove files belonging to a new import.

### Select the snapshot method at runtime

Use `sqlite_version()` to select the snapshot method. Keep `VACUUM INTO` on
SQLite 3.27 and later. On older builds, checkpoint the write-ahead log,
suspend access, require an empty or absent log, then copy the closed database.
Resume access in a `finally` block and compact the offline copy with `VACUUM`.
Both methods produce the same self-contained version 1 archive.

Publish the completed archive by renaming a temporary file on the destination
volume. Release the maintenance lock before opening the system share sheet.
Treat the system’s success result as a handoff. Only the recipient can
confirm that it saved a durable copy.
Offer a fresh export when the user dismisses sharing or the platform cannot
confirm the result.

## Alternatives and costs

- **Use per-screen busy flags.** They cannot coordinate a restore from the
  Library with a reset from Settings or refresh a disposed route.
- **Treat every exception as a failed restore.** Once cleanup removes either
  rollback copy, a subsequent rollback can no longer reconstruct the original
  library. Retrying cleanup separately can consume extra disk space until
  the next launch.
- **Copy an open database file.** Recent committed changes may still be in
  the write-ahead log. The older SQLite path briefly closes the connection
  and requires temporary space for compaction. Raising the Android minimum
  would exclude devices that can produce the same archive with this path.
- **Keep restore in Settings only.** This saves one button but hides the
  recovery path during first launch. Sharing the action keeps confirmation
  and cancellation behavior consistent.

## Verification and open review

`test/unit/backup_service_test.dart` injects cleanup and reopening failures,
interrupts rollback, exercises cancellation and checks the older SQLite path
using an overridden version report with a real on-disk database.
`test/flows/library_maintenance_test.dart` checks exclusion, navigation,
sharing outcomes and revision changes. `integration_test/platform_boot_test.dart`
round-trips a recent write and image through the platform SQLite factory.
The Android workflow targets API 26, 29 and 34. The simulated version report
alone cannot establish platform compatibility.

Maintainers should review the new restore entry point, the commit boundary
and device results before ratification. Record the decision, approver and
date here under the [governance charter](../governance.md).
