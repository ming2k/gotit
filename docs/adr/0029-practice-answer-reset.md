# ADR-0029: Undo a practice answer within its round

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date** 2027-01-03
- **Would amend** [ADR-0026](0026-persistent-practice-rounds.md) on answer history and [ADR-0028](0028-dynamic-review-rounds.md) on live review membership

## Context

A learner taps A by mistake, resets the question and submits B in the first round. Schema 5 kept A as the previous response. The app could show A in mistake history and reward B as a correction. In a later round, resetting the question also displaced the earlier round’s response.

An answer can affect several independent papers, cumulative progress, review membership and both kinds of backup. Undoing it should have the same effect on each of these surfaces after a restart. The original submission must survive the operation.

## Proposed decision

### One effective answer per question in a round

[RoundStorage](../../lib/data/database/round_storage.dart) defines the effective attempts in one SQL expression. A submission belonging to a round counts exactly while that round’s item points to it through `attemptId`. An unscoped answer remains independently valid. Older bookmarks can share such an answer, so clearing one bookmark’s reference leaves the others intact.

[PracticeRoundRepository](../../lib/data/repositories/practice_round_repository.dart) clears the draft and current answer and updates dependent results in one transaction. Resetting an item just after completion also reopens the round at that item. Ended rounds and completed rounds with a newer round in the same scope remain closed. Submitting again appends a new immutable attempt. The round keeps only the replacement as its result. Starting a new round preserves the old round’s result for comparison.

| Consumer | Selection rule |
| :--- | :--- |
| Round progress, summary and retries | Count each item’s current result once. A flashcard reveal contributes only to coverage. |
| Bank and chapter progress | Use the latest effective whole-bank, chapter or unscoped answer. A review or selection cannot replace it. |
| Pending mistakes | Use the latest effective graded practice answer across scopes. |
| Mistakes preview | Include questions with at least one effective wrong answer, even if another round corrected it. |
| Preview timeline and answer count | Include every effective attempt. |
| Backup and transfer | Preserve every submission and its relationship to the round, including withdrawn submissions. |

### Comparisons and feedback

Keep the item’s comparison with an earlier answer when resetting it. If another round withdraws the source of a comparison, choose the nearest earlier effective attempt for that question outside the comparing round. Use submission IDs to preserve order through clock changes. Leave the comparison empty when no such answer exists. Whole-round accuracy comparisons still require equivalent completed papers.

[PracticeSessionController](../../lib/ui/screens/practice/practice_session_controller.dart) exposes the prior response after submission. Only correcting a previous effective mistake qualifies for recovery feedback. A reset removes the withdrawn grade from the current visit’s streak. Reloading a round starts a fresh streak. Stars and simulated tests keep their independent state.

### Live review rounds

Retain an item with a saved draft or a submission in the round, even if that submission was withdrawn. Otherwise resetting the only wrong answer elsewhere could cause reconciliation to delete work in an open Mistakes round. Live membership continues to govern untouched items. The review queue can therefore contain more items than the current quick-action count.

### Upgrade and recovery

Use [schema 6](../explanation/database-design.md#upgrading-practice-data) to repair old comparison links and stale ordinary progress once, including during [restore](../reference/backup-format.md). Retain the original responses, grades and timestamps. A v5 reset could overwrite the only reference to the prior answer. In that case use the last eligible submission before the first submission for this question in the round. When rounds overlapped, this can differ from the original comparison. Carried-over bookmarks started without a comparison, so restore their empty baseline.

## Alternatives and consequences

- Hiding the previous response in the screen leaves counts, recovery rewards, preview and subsequent rounds inconsistent.
- Deleting or overwriting submissions loses original responses and can invalidate links in other papers and backups.
- Storing a second validity flag duplicates the item’s existing ownership decision. Every submission, reset, migration and bank transfer would need to maintain both values.
- Retaining the raw submissions increases backup size. A reset offers no secure erasure. [Backup guidance](../reference/backup-format.md#privacy) explains what a shared file contains.

## Verification

[Repository tests](../../test/unit/practice_round_repository_test.dart) cover result selection, comparisons and review membership. [Controller tests](../../test/unit/practice_session_controller_test.dart) and [feedback tests](../../test/widget/practice_haptics_test.dart) cover the behavior seen while answering. [Migration tests](../../test/unit/database_migration_test.dart), [backup tests](../../test/unit/backup_service_test.dart) and [bank transfer tests](../../test/unit/bank_transfer_test.dart) exercise persisted data. [Manual checks](../dev/guides/manual-testing.md) cover reset, restart and transfer on devices.
