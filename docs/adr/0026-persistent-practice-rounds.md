# ADR-0026: Keep practice rounds and answer history in the Library

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Proposed amendment** [ADR-0028: Sync pending items in active review rounds](0028-dynamic-review-rounds.md)
- **Proposed amendment** [ADR-0029: Undo a practice answer within its round](0029-practice-answer-reset.md)
- **Date** 2027-01-01
- **Would amend** [ADR-0017](0017-practice-centered-review-loop.md) and [ADR-0018](0018-decoupled-tests-and-minimalist-review.md)
- **Related proposal** [ADR-0024](0024-practice-progress-and-rounds.md) defines the progress and grading rules used here

## Context

A learner starts a round with twelve starred questions, answers four and removes two stars. Rebuilding the paper from current stars on the next launch can lose questions or move the bookmark. Overwriting the only stored response also makes it impossible to tell whether a second attempt improved on the first.

## Proposed decision

### Entry points and progress

Library, Test and Settings are the primary destinations. Tapping a bank resumes its most recent active round or starts whole-bank practice. Quick actions offer practice and preview for the whole bank, Mistakes and Starred. Details separates active rounds, chapters and history. Deleting the bank requires confirmation from the details menu.

In whole-bank practice and live preview, the **Chapters** toolbar button navigates within the current paper. Each chapter spans its own answerable questions and those of its descendants. Choosing a chapter moves to its first question and keeps the same paper. Starting a separate chapter round remains available through bank details.

The [round repository](../../lib/data/repositories/practice_round_repository.dart) saves the ordered question IDs, position, drafts and references to previous attempts when it creates or updates a round. The question bank owns the content. Removing a star or correcting a mistake affects future selections. Resuming uses the existing round ID even when the current selection is empty. Cold start opens the most recently active round.

One active round can exist per bank for the whole bank, each chapter, mistakes and stars. Search results, mistakes from a test and retries are independent selections that can coexist. A replacement archives the active round in that scope after confirmation. A completed or explicitly ended round remains available for review. Starting from history can reuse exactly the original questions or create a child round from its mistakes.

### Attempts and comparisons

Every practice submission adds an attempt, including ungraded flashcard reveals. The last graded attempt determines whether a question needs correction. Explicit stars are independent. The cumulative bank and chapter statistics use the latest ordinary practice result per question. Each round counts its own saved items and grades. Resetting an item in an active round detaches its result while preserving the attempt in history. A test submission never writes practice answers.

Practice hides previous responses until submission. Preview opens current stars or all historical mistakes and shows the answer timeline without creating a round or changing progress. Reviewing a particular round uses its own results. The previous response for each item is fixed at round creation so that work elsewhere cannot change the comparison.

[Round comparison](../../lib/data/models/round_comparison.dart) requires completed rounds with the same scope, selection source and question IDs. It excludes ungraded items. A completed migrated round can serve as the baseline. Prefer the original round for an explicit repeat. Otherwise choose the latest comparable earlier round. When the sets differ, the summary may still count changes against individual previous answers without comparing overall scores.

### Upgrade and recovery

[Schema v5](../explanation/database-design.md) adds three tables. The upgrade copies each surviving answer with its original response, grade and time. Earlier overwritten attempts cannot be reconstructed. Active bookmarks with available questions inherit known results as the first round in each scope. The repository maps the stored zero to round 1 and numbers all later rounds consecutively. Previous answers without an identifiable source remain visible in preview as saved answers.

The app checkpoints the database and creates a private recovery copy before upgrading. Migration runs in the SQLite upgrade transaction and checks copied answers and round integrity before commit. A failed migration leaves the recovery copy in place. Successful opening removes it. [Restore](../reference/backup-format.md) upgrades and validates a staged copy of older archives.

## Consequences and alternatives

- Recomputing each set on resume would use less storage and would change the denominator mid-round.
- Appending attempts increases database and backup size with each round. Storing IDs once per round item avoids duplicating question text. Deleting a question bank also removes its practice history. Submitted tests retain separate archived papers.
- A mistaken submission remains available after resetting one item. Clearing all study records is a separate confirmed operation that also removes tests and tutor conversations for that bank. Stars survive this operation.

## Verification and review

[Repository tests](../../test/unit/practice_round_repository_test.dart) exercise frozen membership and isolated progress. [Practice flows](../../test/flows/practice_round_flow_test.dart) and [history flows](../../test/flows/round_history_flow_test.dart) exercise resume, preview, comparison and repeat. [Migration tests](../../test/unit/database_migration_test.dart) and [backup tests](../../test/unit/backup_service_test.dart) exercise upgrade, rejection and recovery. The [device smoke test](../../integration_test/app_e2e_smoke_test.dart) uses a temporary library.

Maintainers should review the retention of detached attempts and the distinction between pending mistakes and all past mistakes. The [manual checks](../dev/guides/manual-testing.md) cover process restart, accessibility and destructive confirmations.
