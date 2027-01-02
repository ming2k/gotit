# ADR-0028: Sync pending items in active review rounds

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date** 2027-01-01
- **Would amend** [ADR-0026](0026-persistent-practice-rounds.md)
- **Proposed amendment** [ADR-0029: Undo a practice answer within its round](0029-practice-answer-reset.md)

## Context

Under [ADR-0026](0026-persistent-practice-rounds.md), every practice round froze its question set at creation. For whole-bank, chapter, selected and explicitly repeated papers, fixed membership matches the learner's intent.

For an active **Mistakes** or **Starred** round, however, the underlying review set evolves continuously as the learner practices the whole bank or chapters:

1. New mistakes and newly starred questions never appeared in an already-open review round, making Library quick-action counts diverge from the active round total and forcing the learner to archive the round manually to see new items.
2. Unanswered items that were already corrected in whole-bank practice or unstarred elsewhere still remained in the active review round.
3. Simply replacing the whole paper with the live set would be wrong in the opposite direction: answering a mistake correctly immediately removes it from live mistakes, and unstarring a mastered question during a starred round is a routine action. Discarding already-answered items would erase round progress, skew accuracy and prevent reviewing the explanation or undoing an accidental tap.

## Proposed decision

### Live review rounds versus fixed papers

Classify active rounds by intent using existing Schema v5 fields:

| Round kind | Identification | Membership while active |
| :--- | :--- | :--- |
| Whole bank, chapter, selected | `scopeType IN ('book', 'chapter', 'selected')` | Fixed paper |
| Explicit historical repeat | `scopeType IN ('mistakes', 'starred')` and `parentRoundId IS NOT NULL` | Fixed paper (preserves exact question set for repeat and comparison) |
| Live review round | `scopeType IN ('mistakes', 'starred')` and `parentRoundId IS NULL` | Anchored completed work + live-synced pending queue |

[PracticeRound](../../lib/data/models/practice_round.dart) exposes `isLiveReview` for this predicate. [PracticeRoundRepository.open](../../lib/data/repositories/practice_round_repository.dart) rejects explicit `questionIds` on a `ReviewScope` without a `parentRoundId` so fixed repeats and live review rounds cannot be conflated.

### Reconciliation rules

[PracticeRoundRepository](../../lib/data/repositories/practice_round_repository.dart) reconciles active live review rounds transactionally before serving `open`, `list`, `mostRecentActive` and `lastNumbers`. `read` stays a pure read, and an already-open `PracticeScreen` session never mutates its in-memory paper mid-visit (so toggling a star on screen can be undone immediately without removing the current page).

For each active live review round:

1. **Anchored items stay**: any item with a current `attemptId` or any `answer_attempts` row referencing `roundId` (including a question answered and then reset in this round) stays in the round with its recorded attempt and `previousAttemptId` intact.
2. **Untouched removals are pruned**: an untouched item (no attempt in this round) that no longer belongs to the live review set is deleted along with its draft.
3. **Untouched comparison pointers stay current**: a surviving untouched item refreshes `previousAttemptId` to the latest attempt for that question so work done elsewhere since round creation appears as the prior response after submission.
4. **New live items append at the end**: questions in the live review set that are not already in the round are appended in canonical book order (`sortOrder, id`) with their latest `previousAttemptId`. Surviving items keep their relative order.
5. **Bookmark and recency stay stable**: `currentIndex` stays on the same question when it survives, or advances to the next surviving or appended item (`keptBefore.clamp(0, nextTotal - 1)`). Background reconciliation never changes `lastActiveAt`, so studying in whole-bank practice never promotes an older review round ahead of the active bank round.
6. **Lifecycle closes cleanly**:
   - If zero items remain (all untouched items left the live set and none were added), the empty untouched round is deleted rather than leaving a zero-question or stale row in history.
   - If surviving items remain and all of them have an `attemptId`, `RoundStorage.completeIfFinished` transitions the round to `completed` with `endedAt` set to the current timestamp.
   - Once `completed` or `ended`, a review round is archived and never modified again. Starting a new review round creates the next numbered round from the latest live set.

### Compatibility and invariants

No schema migration is required; the database remains on [Schema v5](../explanation/database-design.md). Because anchored items retain every question referenced by `answer_attempts.roundId`, surviving positions compact toward zero without collisions, `totalQuestions` and `currentIndex` update in one statement, and empty untouched rounds are deleted, every invariant checked by `RoundStorage.isConsistent` and `BankTransfer` holds continuously. [RoundComparison](../../lib/data/models/round_comparison.dart) continues to compare overall accuracy only across completed rounds with identical question sets.

## Consequences and alternatives

- **Keep review rounds frozen (ADR-0026 baseline)**: rejected for live review rounds because live review counts diverge from the active round, newly missed questions stay hidden behind an unfinished round, and corrected untouched questions waste study time.
- **Pure stateless queue without rounds**: rejected because **Starred** is commonly studied as a repeatable collection needing pass progress, and **Mistakes** still benefits from round summaries, immediate back-navigation after correction and history review.
- **Re-sort untouched items into book order on sync**: rejected because inserting lower-order additions behind `currentIndex` causes learners paging forward to miss newly added questions and finish the end of the list with an incomplete round.
- **Eager write-time sync on every submit or star toggle**: rejected because mutating SQLite while `PracticeScreen` holds an active review paper causes mid-session state drift, breaks instant undo on accidental star toggles and couples `ReviewRepository` writes to round storage.
- **Trade-offs accepted**: an active review round's total can grow or shrink between visits until it finishes. A question answered correctly in an active mistakes round and later missed again elsewhere cannot be duplicated within the same round; it naturally enters the next mistakes round once the current one finishes or is replaced.

## Verification and review

[Repository tests](../../test/unit/practice_round_repository_test.dart) verify addition, removal, anchored retention (including reset items), untouched `previousAttemptId` refresh, bookmark adjustment, `lastActiveAt` stability, auto-completion, empty-round deletion, large-batch sync, `RoundStorage.isConsistent` and fixed historical repeats. [Controller tests](../../test/unit/practice_session_controller_test.dart), [Library tests](../../test/widget/home_screen_test.dart), [history flows](../../test/flows/round_history_flow_test.dart) and [device smoke tests](../../integration_test/app_e2e_smoke_test.dart) cover end-to-end resume, refresh, preview and repeat. [Manual verification](../dev/guides/manual-testing.md) Scenario 8.1 covers live review syncing across restarts.
