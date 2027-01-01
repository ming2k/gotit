# ADR-0027: Back up one question bank with its learning records

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date** 2027-01-01
- **Would amend** [ADR-0006](0006-production-data-lifecycle-and-backup.md)
- **Related proposals** [Library recovery](0022-library-maintenance-and-recovery.md) and [practice rounds](0026-persistent-practice-rounds.md)

## Context

Moving a single bank requires the questions, resources, bookmarks, drafts and history. Importing an author’s package supplies the questions. Restoring a whole library would replace unrelated work on the destination device. An older app must never mistake a one-bank transfer for a complete library.

## Proposed decision

Use the existing backup picker and a distinct archive identity. A single-bank archive carries the manifest format `gotit-bank`. Older readers reject it. A complete library uses `gotit-backup` even when it contains only one bank. The [format reference](../reference/backup-format.md) defines the contents and validation rules.

Export to a fresh SQLite database from a consistent read transaction. [BankTransfer](../../lib/data/database/bank_transfer.dart) copies only the selected bank’s related records, including tests and tutor conversations. This prevents unrelated data in free pages or deleted rows from entering the archive. The export dialog warns that answers and conversations are private.

On restore, [BackupService](../../lib/domain/services/backup_service.dart) verifies the archive, checks the bank and package identity and asks for confirmation. Identify a matching bank by the original content hash. Show the local name when asking to replace it. Refuse to install a single bank without a positive response. Never replace a different bank with the same display name.

Build the merged library in staging. Allocate fresh local IDs and remap parent links, frozen question sets, answers, test snapshots and conversations. Keep unrelated packages and submitted tests detached from a deleted bank. Validate the result before publishing the database and assets with the existing restore journal.

## Consequences and alternatives

- A direct database merge would use less temporary storage. It would require a second recovery protocol for the asset tree. Staging requires space for the archive contents and a copy of the current library.
- Appending records from two copies of the same bank could produce conflicting bookmarks and duplicate rounds. Explicit replacement has a predictable result. Learners should export local progress before replacing it if they need both versions.
- The authoring format remains independent of personal data. Users can share a clean question package separately.

## Verification

[Bank transfer tests](../../test/unit/bank_transfer_test.dart) cover ID collisions, references and transaction rollback. [Archive tests](../../test/unit/backup_service_test.dart) cover isolation, cancellation, validation and interrupted installation. [Maintenance flows](../../test/flows/library_maintenance_test.dart) cover confirmation at large text scale. [Android integration tests](../../integration_test/app_e2e_smoke_test.dart) exercise the native database driver.
