# ADR-0017: Practice-Centered Review Loop

- **Status**: Partially Superseded by [ADR-0018](0018-decoupled-tests-and-minimalist-review.md) (§2.1, §2.3, §2.5, and due badges in §2.6)
- **Proposed amendment** [ADR-0024: Practice progress and round summaries](0024-practice-progress-and-rounds.md)
- **Date**: 2026-12-01
- **Deciders**: Engineering & Product Design Team
- **Supersedes**: [ADR-0003](0003-library-interface-and-bookshelf-ergonomics.md) §2.1 and the card-tap rule in §2.3; the card layout in [ADR-0004](0004-typography-first-bookshelf-and-avatar-retirement.md) §2.1
- **Amends**: [ADR-0006](0006-production-data-lifecycle-and-backup.md) §2.2 (cross-version restore)

---

## 1. Context

Practice is the product: the app reopens the last practice session on launch,
and tapping a book in the Library starts practice. The two secondary tabs did
not feed that loop.

1. **Records was a log of resume pointers.** `RecordsScreen` listed
   `study_sessions` rows, which are resume pointers (one active row per book and
   mode), not study history. Its "Total / Completed / Active" counts told the
   learner nothing. Rows showed no score, duration, or scope, finished tests
   could not be reopened, and its Resume button opened `PracticeScreen` even for
   `Test` sessions.
2. **Collections had the wrong scope and duplicated the bookmark.** Each
   collection belonged to one book (`collections.bookId`), but the tab listed
   all of them without the book name. `CollectionKind.smart` and
   `CollectionBehavior.smartFilter` were never used. Practice already had a
   bookmark (`user_answers.isMarked`), so "save this question" had two
   overlapping mechanisms with the same icon.
3. **Scoped practice destroyed progress.** The partial unique index
   `index_study_sessions_active (bookId, mode) WHERE isActive = 1` allowed one
   active session per book and mode. Practicing a chapter or a collection used
   mode `Practice`, so `StudySessionRepository.saveSession` retired the
   whole-book session and its position was lost.
4. **The bookmark polluted progress.** Bookmarking an unanswered question
   inserted a `user_answers` row with no response, which `getProgressSummaries`
   and the Book Detail metrics then counted as answered. **Reset this
   question** deleted the row and the bookmark with it.
5. **Test answers leaked before submission.** `TestScreen` wrote each answer to
   `user_answers` while the exam was running, so an abandoned test changed
   progress, even though `StudyResultRepository` exists to defer grading until
   submission.
6. **The library card was undersized.** Each card used a 14 sp title, 11 sp
   metadata, a 3 dp bar, and 10 dp of vertical padding. That is about 64 dp, the
   height of a settings row, for the most important object in the app. It showed
   neither accuracy nor when the book was last studied.

---

## 2. Decision

Practice is the hub. Every other surface either chooses what to practice or
reads what practice recorded.

### 2.1 Navigation

The shell has three tabs: **Library**, **Review**, and **Settings**
(`MainNavigationScreen`). Records and Collections are removed.

| Surface | Question it answers | Source |
| :--- | :--- | :--- |
| Library | Which book do I continue? | `books`, `user_answers`, `srs_reviews`, `study_sessions` |
| Review | What should I go over now? | `ReviewRepository` |
| Book Detail | How am I doing in this book? | Metrics, review sets, chapters, recent tests |

### 2.2 Practice Scope

`PracticeScope` (`lib/data/models/practice_scope.dart`) is a sealed type that
decides which questions a practice run covers:

| Scope | Questions | Resumable |
| :--- | :--- | :--- |
| `BookScope` | Every answerable question in the book | Yes |
| `ChapterScope(nodeId)` | Questions in one chapter subtree | Yes |
| `ReviewScope(ReviewSet)` | One review set, captured when practice opens | No |

- Only resumable scopes create a `study_sessions` row. A session's scope is
  its `nodeId` (`NULL` for the whole book). `study_sessions.collectionId` is
  removed.
- The unique index becomes
  `(bookId, mode, IFNULL(nodeId, '')) WHERE isActive = 1`. A book session and
  any number of chapter sessions stay active side by side, and `saveSession`
  retires only the session with the same scope.
- Picking a chapter inside practice switches to that chapter's session (or
  starts one) instead of rewriting the current session. The whole-book position
  is kept.
- A review set changes as the learner answers. A correct answer takes a question
  out of Mistakes, for example. Resuming by index into a set that has changed is
  meaningless, so a review run captures the set when it opens and is never
  persisted as a session.

### 2.3 Review Sets

`ReviewSet` has three values. All are derived from existing learning data, and
none can be edited by hand except Starred:

| Set | Membership rule |
| :--- | :--- |
| `due` | `srs_reviews.dueDate <= now` |
| `mistakes` | The latest graded answer is wrong: `user_answers.isCorrect = 0` |
| `starred` | A row exists in `starred_questions` |

- `ReviewRepository` is the only owner of membership and counts. A single
  query, `getCounts`, returns `ReviewCounts` for every book at once.
- A set leaves itself naturally: answering a mistake correctly removes it,
  rating a due card reschedules it, and un-starring removes the star.
- Entry points into practice are the **Review** tab (grouped by book), the
  **Review** section of Book Detail, and **Practice mistakes** on the test
  results screen.

### 2.4 Starred Questions

- Starring is stored in its own table,
  `starred_questions (questionId PK, bookId, starredAt)`, with cascading
  foreign keys to `questions` and `books`.
- `user_answers` drops `isMarked`. It also drops `everWrong`, which was
  written but never read. A `user_answers` row now means exactly one thing: the
  question was answered.
- **Reset this question**, **Reset all questions**, and **Clear study records**
  keep stars. Deleting a book or resetting all data removes them.
- In practice, the star button sits at the leading edge of the bottom bar, in
  thumb reach. It replaces the collection picker. The overview grid's "marked"
  status shows starred questions.

### 2.5 Test History

- `TestScreen` no longer writes `user_answers` during the exam. It updates the
  session snapshot only. `StudyResultRepository.persistTestResults` remains the
  single transaction that grades the test.
- `TestSnapshot` (`lib/data/models/test_snapshot.dart`) is the only encoder and
  decoder of `study_sessions.answersJson`. It records every question in exam
  order, so unanswered questions survive in history.
- `TestResultView` renders results for both a just-submitted test
  (`TestScreen`) and a past one (`TestResultScreen`). Book Detail lists completed
  tests with score, date, and duration.
- When a test has wrong answers, the results offer **Practice mistakes**, which
  opens `ReviewScope(ReviewSet.mistakes)` for that book.

### 2.6 Library Card

`HomeScreen` cards keep the typography-first rule from ADR-0004 and gain weight
and information:

- `titleMedium` title (16 sp, w600, up to 2 lines), 16 dp horizontal and 14 dp
  vertical padding, and 6 dp between cards.
- Meta line: chapters, questions, and the relative time of the last answer
  (`BookProgressSummary.lastAnsweredAt`).
- A 6 dp rounded progress bar.
- Status line: `answered/total · accuracy% correct`, plus a due badge when
  cards are due.
- Tapping the card continues the most recent active `Practice` session for that
  book, in its own scope, or starts a whole-book session. The overflow button
  and a long press open the quick-actions sheet (Practice, Test, Preview,
  Details, Delete).

### 2.7 Schema v2 and Cross-Version Restore

`AppDatabase.schemaVersion` becomes `2`. Migration `_migrateToV2` runs in the
upgrade transaction:

1. Create `starred_questions`. Copy every `user_answers.isMarked = 1` row and
   every question that was in any collection into it, keeping the earliest
   timestamp.
2. Delete `user_answers` rows that existed only to hold a bookmark
   (`isMarked = 1`, `isCorrect IS NULL`, empty response). These cannot be told
   apart from a revealed but ungraded flashcard, so that flashcard shows as
   unrevealed again. This is the only loss, and it is cosmetic.
3. Rebuild `user_answers` without `isMarked` and `everWrong`.
4. Drop `collection_items` and `collections`.
5. Rebuild `study_sessions` without `collectionId`. Sessions that were scoped to
   a collection are deactivated, then the new unique index is created.

Restoring a backup that uses an **older** schema is now supported. ADR-0006
rejected this because it tied compatibility to old builds. That reason no longer
holds once a migration exists: mobile stores do not let users install an older
build, so a v1 backup would become unrestorable. `BackupService` validates the
staged copy at the version its manifest declares, upgrades it with the same
`SchemaMigrator` that `AppDatabase` uses, validates it again at the current
version, and only then installs it. A backup from a **newer** schema is still
rejected.

---

## 3. Consequences

### Positive

- Every non-settings surface leads back into practice, and practice output
  (answers, SRS ratings, stars) becomes the next review set without curation.
- Chapter and review practice no longer erase whole-book progress.
- Progress counts measure answers only, and stars survive resets.
- Abandoned tests no longer change progress. Finished tests can be reopened
  from Book Detail.
- Less code. The removed parts are `Collection`, `CollectionRepository`,
  `CollectionsScreen`, `CollectionDetailScreen`, `CollectionPickerSheet`,
  `RecordsScreen`, two tables, three columns, and their keys and strings.
- Existing v1 backups stay restorable.

### Negative / Trade-Offs

- Named, user-curated collections are gone. Their questions become starred, so
  no saved question is lost, but the grouping is.
- Review runs are not resumable. They are expected to be short, and leaving one
  loses only the position, never the answers.
- Old v1 test snapshots list only the questions that were answered, so their
  history shows no unanswered entries.

---

## 4. Alternatives Considered

1. **Keep Collections and implement the smart kinds.** Rejected: smart
   collections would duplicate state that `user_answers` and `srs_reviews`
   already hold, and keeping them in sync adds write paths with no new
   information.
2. **A cross-book Progress tab in place of Records.** Rejected for now: Book
   Detail already shows per-book metrics, and the only cross-book signal (due
   counts) is on the Library header and the Review tab. Daily activity or
   streaks would need an answer-event log, because `user_answers` keeps only the
   latest answer. That can be revisited when there is demand.
3. **Resumable review sessions.** Rejected: index-based resume into a changing
   set is incorrect, and persisting the captured question list adds a new
   storage shape for a short-lived flow.
4. **Keep the star in `user_answers`.** Rejected: an unanswered starred
   question cannot be told apart from an answered one without extra flags, and
   resetting an answer would keep deleting the star.

---

## 5. References

- [Database Design](../explanation/database-design.md)
- [Backup Format Reference](../reference/backup-format.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
