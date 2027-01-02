# Database Design

## Overview

**GotIt** stores all question banks, study state, user answers, and AI chat sessions in a local SQLite database named `quiz.db`, managed by `AppDatabase` (`lib/data/database/app_database.dart`).

Foreign key enforcement is enabled on every connection, along with WAL journaling and a busy timeout:

```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
```

The current schema is **version 6** (`AppDatabase.schemaVersion`). Version 1 was the first production baseline. The pre-production v22 schema had no compatibility path. Schema changes are append-only migrations registered in `AppDatabase.migrations` and run by `SchemaMigrator`, both on app upgrade and when restoring an older backup. A downgrade is rejected with an error and never deletes data. See [ADR-0006](../adr/0006-production-data-lifecycle-and-backup.md) for the policy and [Backup Format](../reference/backup-format.md) for the `.gotitbackup` archive.

| Version | Introduced by | Change |
| :--- | :--- | :--- |
| 1 | [ADR-0006](../adr/0006-production-data-lifecycle-and-backup.md) | Production baseline |
| 2 | [ADR-0017](../adr/0017-practice-centered-review-loop.md) | `starred_questions` replaces `user_answers.isMarked` and the collection tables; `user_answers.everWrong` and `study_sessions.collectionId` removed; one active session per book, mode, and chapter |
| 3 | [ADR-0021](../adr/0021-retire-scheduling.md) | Remove obsolete scheduling data and indexes |
| 4 | `AppDatabase._migrateToV4` | Archive test papers and retain submitted attempts when a book is deleted |
| 5 | [RoundStorage](../../lib/data/database/round_storage.dart) | Persist independent practice rounds, ordered question sets, drafts and answer history |
| 6 | [ADR-0029](../adr/0029-practice-answer-reset.md) | Repair comparisons and ordinary practice progress after resets while retaining all submissions |

### Upgrading practice data

Before upgrading a local v1–v5 library, [AppDatabase](../../lib/data/database/app_database.dart) checkpoints the write-ahead log, holds the writer lock, checks integrity and copies the database to `quiz.db.pre-v5`. The recovery filename stays the same across upgrades so the app can detect an interrupted migration. It flushes the copy and compares it with the source in bounded chunks. This requires space for one extra database image plus the migration. If the migration fails, SQLite rolls back the transaction and the image remains available for recovery. A retry can reuse an identical image.

Opening the upgraded database checks its version, required tables and SQLite consistency before discarding the temporary copy. A missing or empty database alongside a recovery image or a nonempty write journal blocks creation of a blank library. A successful migration is a one-way change. Use a [compatible repair build](../dev/guides/build-and-release.md#rolling-out-schema-6) for upgraded devices. Restoring a backup uses a separate [staged copy](../reference/backup-format.md#atomic-restore).

The v5 step adds three tables and leaves the v4 records intact. Each saved answer becomes one unscoped attempt with its original response, grade and timestamp. Earlier overwritten answers cannot be recovered. An active practice bookmark with an available question set becomes the first round in that scope, in the original document order. It keeps the saved position and references existing attempts for questions in that scope. Overlapping bookmarks can share those historical answers without duplicating them. A bank with answers and no active bookmark gains history without a fabricated practice round.

The v6 step retains all `answer_attempts` rows. It repairs references to withdrawn answers, including v5 resets that put the current round’s answer in `previousAttemptId`. [ADR-0029](../adr/0029-practice-answer-reset.md#upgrade-and-recovery) describes the fallback when the original reference is lost. It repairs `user_answers` only when the cached row matches a withdrawn ordinary submission exactly. Unmatched rows survive the upgrade.

[Migration tests](../../test/unit/database_migration_test.dart) check the upgrade chain, row preservation, rollback, retry and schema parity with a clean install. [Backup tests](../../test/unit/backup_service_test.dart) restore each earlier production version and round-trip a current library.

---

## Entity Relationship Diagram

```mermaid
erDiagram
    books ||--o{ nodes : contains
    books ||--o{ questions : contains
    books ||--o{ user_answers : tracks
    books ||--o{ practice_rounds : contains
    nodes |o--o{ practice_rounds : scopes
    practice_rounds |o--o{ practice_rounds : "source of"
    practice_rounds ||--|{ practice_round_items : orders
    practice_rounds |o--o{ answer_attempts : records
    books ||--o{ answer_attempts : contains
    questions ||--o{ practice_round_items : included
    questions ||--o{ answer_attempts : receives
    answer_attempts |o--o{ practice_round_items : "previous result"
    answer_attempts |o--o{ practice_round_items : "current result"
    books |o--o{ study_sessions : logs
    study_sessions ||--o{ test_questions : archives
    books ||--o{ starred_questions : stars
    nodes ||--o{ nodes : "parent of"
    nodes ||--o{ questions : groups
    questions ||--o{ questions : "parent of"
    questions ||--o{ user_answers : "answered_as"
    questions ||--o{ ai_chat_sessions : "discussed_in"
    questions ||--o| starred_questions : "starred_as"
    ai_chat_sessions ||--o{ ai_chat_history : contains
```

---

## Schema Specifications

### 1. `books`

The top-level container for an imported question bank. A book's identity is the SHA-256 hash of its source archive.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Unique book ID |
| `contentHash` | TEXT | NOT NULL, UNIQUE | SHA-256 of the `.ezp` archive; dedup key and asset directory name |
| `sourceName` | TEXT | NOT NULL | Original file name (e.g. `biology.ezp`) |
| `name` | TEXT | NULLABLE | Human-readable title |
| `description` | TEXT | NULLABLE | Optional subtitle |
| `totalQuestions` | INTEGER | NOT NULL | Cached count of answerable questions |
| `totalNodes` | INTEGER | NOT NULL | Cached count of chapter nodes |
| `sortOrder` | INTEGER | NOT NULL | Manual reorder index |
| `createdAt` | INTEGER | NOT NULL | Creation timestamp (ms) |
| `updatedAt` | INTEGER | NOT NULL | Last update timestamp (ms) |

### 2. `nodes`

Hierarchical chapter headings.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | TEXT | PRIMARY KEY | Deterministic id: `<contentHash>/<indexPath>` |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Parent book |
| `parentId` | TEXT | NULLABLE, FK `nodes(id)` ON DELETE CASCADE | Recursive parent node |
| `title` | TEXT | NULLABLE | Chapter title |
| `questionCount` | INTEGER | NOT NULL | Answerable questions in this node's **subtree** |
| `sortOrder` | INTEGER | NOT NULL | Sibling ordering index |
| `depth` | INTEGER | NOT NULL | Nesting depth (0 = root) |

### 3. `questions`

Individual question items.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Unique question ID |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `nodeId` | TEXT | NULLABLE, FK `nodes(id)` ON DELETE CASCADE | Owning node |
| `parentId` | INTEGER | NULLABLE, FK `questions(id)` ON DELETE CASCADE | Passage parent (for sub-questions) |
| `sortOrder` | INTEGER | NOT NULL | Document order within its node / parent |
| `content` | TEXT | NOT NULL | Stem, passage text, or Markdown (with LaTeX) |
| `choices` | TEXT | NOT NULL | JSON array of `{key, content, format}` |
| `answer` | TEXT | NOT NULL | JSON array of answer strings |
| `explanation` | TEXT | NOT NULL | Explanation text |
| `questionType` | TEXT | NOT NULL | `multiple_choice`, `true_false`, `fill_blank`, `cloze`, `flashcard`, `passage` |
| `front` | TEXT | NULLABLE | Flashcard front |
| `back` | TEXT | NULLABLE | Flashcard back |
| `format` | TEXT | NOT NULL | Markdown dialect (default `markdown`) |

Answers are stored as a JSON array so a question with several values (multi-select, cloze) needs no delimiter convention. `parentId` carries a self-referential foreign key with `ON DELETE CASCADE`, so deleting a passage removes its sub-questions.

### 4. `user_answers`

This table caches the latest effective ordinary practice result for each question, including flashcard reveals. Whole-bank and chapter submissions update it. Withdrawing a result restores the latest remaining ordinary or unscoped answer, or clears the cache entry if none remains. Review and selected-question rounds keep their own results. `COUNT(*)` measures ordinary study coverage and `COUNT(isCorrect)` counts graded answers. Each round calculates its own progress from `practice_round_items`.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Answered question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `response` | TEXT | NULLABLE | JSON array of submitted values |
| `isCorrect` | INTEGER | NULLABLE | `1` correct, `0` wrong, `NULL` ungraded |
| `answeredAt` | INTEGER | NOT NULL | Timestamp of last submission (ms) |

### 5. `study_sessions`

This table stores simulated test attempts and retains older practice bookmarks. As of v5, practice resumes from `practice_rounds`. Preview creates no session or round.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Session ID |
| `bookId` | INTEGER | FK `books(id)` ON DELETE SET NULL | Source book, null after deletion for submitted attempts |
| `testBookName` | TEXT | NULLABLE | Display name at test start |
| `testPackageHash` | TEXT | NULLABLE | Content hash of the shared package asset directory |
| `mode` | TEXT | NOT NULL | `Test` for simulated exams, `Practice` for earlier practice bookmarks |
| `startTime` | INTEGER | NOT NULL | Session start (ms) |
| `lastActiveTime` | INTEGER | NOT NULL | Last activity (ms) |
| `currentIndex` | INTEGER | NOT NULL | Last viewed index |
| `totalQuestions` | INTEGER | NOT NULL | Questions in the session |
| `isCompleted` | INTEGER | NOT NULL | `1` if completed |
| `isActive` | INTEGER | NOT NULL | `1` for active practice or an open test attempt |
| `answersJson` | TEXT | NULLABLE | Test snapshot written and read only by `TestSnapshot`: a JSON array of `{questionId, responses, isCorrect}` for every exam question in exam order (`isCorrect` is `null` when unanswered) |
| `elapsedSeconds` | INTEGER | NOT NULL, DEFAULT 0 | Wall-clock exam duration in seconds |
| `nodeId` | TEXT | NULLABLE | Chapter covered by the session, or `NULL` for the entire question bank |

At test start, `StudySessionRepository` writes the session and its `test_questions` rows in one transaction. The composite primary key is `(sessionId, questionId)`. Each `payload` stores the full question as JSON, including the parent passage, ordered choices, correct answers and explanation. Drafts and submission update the answers in the original order. Scores use the recorded grading decisions. The active scope index allows one unfinished test per book or chapter. Saving and resuming a test reuses its ID, frozen paper, ordered responses, position and foreground seconds. Confirming discard deletes the unfinished attempt and its archived questions. See [ADR-0023](../adr/0023-resumable-tests.md).

Version 4 reconstructs older papers from the questions still present at migration time. Earlier edits cannot be recovered. Missing questions keep their answer and position with an unavailable notice.

A partial unique index allows one active session per book, mode, and scope, so a chapter session and the whole-book session stay active side by side:

```sql
CREATE UNIQUE INDEX index_study_sessions_active
  ON study_sessions (bookId, mode, IFNULL(nodeId, '')) WHERE isActive = 1;
```

### 6. `test_questions`

Archived question payloads for each simulated test attempt. Keeping one row per question prevents loading an entire paper into a single SQLite cursor cell and lets submitted test results survive deletion of the source book.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `sessionId` | INTEGER | PK (composite), FK `study_sessions(id)` ON DELETE CASCADE | Owning test session |
| `questionId` | INTEGER | PK (composite), NOT NULL | Original question ID referenced by `study_sessions.answersJson` |
| `payload` | TEXT | NOT NULL | JSON snapshot of the question row including `parentContent`, choices, answer, and explanation |

### 7. `starred_questions`

Questions the learner starred: the **Starred** review set. Starring is independent of answering, so resetting answers or clearing study records keeps stars.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Starred question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `starredAt` | INTEGER | NOT NULL | When the star was added (ms) |

### 8. `ai_chat_sessions` & `ai_chat_history`

Conversational history with the AI tutor. Sessions record settled scroll anchors (`lastScrollIndex`, `lastScrollOffset`, `lastScrollAtBottom`); history rows carry the sender role (`isUser`) and interruption status.

### 9. `practice_rounds`

[PracticeRoundRepository](../../lib/data/repositories/practice_round_repository.dart) creates a round and its ordered items in one transaction. A partial unique index allows one active round per bank for each of whole-bank practice, each chapter, mistakes and starred questions. Selected sets resume by round ID and may coexist. Active live review rounds (`mistakes` and `starred` with `parentRoundId IS NULL`) reconcile untouched items against live review membership on open, list and startup lookup ([ADR-0028](../adr/0028-dynamic-review-rounds.md)); whole-bank, chapter, selected and explicitly repeated rounds (`parentRoundId IS NOT NULL`) stay fixed. Starting a replacement with an empty set leaves fixed active rounds intact.

| Column | Type | Meaning |
| :--- | :--- | :--- |
| `id`, `bookId` | INTEGER | Round ID and owning question bank |
| `scopeType`, `nodeId` | TEXT | `book`, `chapter`, `mistakes`, `starred` or `selected`. Only chapters have a node ID. |
| `selectedOrigin` | TEXT | Only selected sets record `search`, `testMistakes`, `retry` or `selected`. |
| `number` | INTEGER | Starts at one per scope and selected origin. A carried-over bookmark uses stored number zero. In that scope the repository adds one to every displayed number, including the next round. Existing IDs and references stay intact. |
| `parentRoundId` | INTEGER | Optional reference to the original round for a retry or repeat |
| `status` | TEXT | `active`, `completed` after all items have results, or `ended` when archived early |
| `startedAt`, `lastActiveAt`, `endedAt` | INTEGER | Millisecond timestamps. Active rounds have no end time. |
| `currentIndex`, `totalQuestions` | INTEGER | Zero-based position and fixed paper size |

### 10. `practice_round_items`

The primary key is `(roundId, questionId)`. Each zero-based `position` is unique within the round. A pending item can hold a JSON array in `draft`. Live review reconciliation keeps items with a draft or any submission in the round, including a withdrawn submission. It removes untouched items that leave the set, refreshes comparisons for surviving untouched items and appends new items in book order. A round completes when all remaining items have results. Reconciliation deletes an empty untouched round.

Submission appends an attempt, assigns its ID, clears the draft and updates the round in one transaction. Reset clears `attemptId` and `draft`, leaving an existing comparison with another effective answer intact. Other items comparing against the withdrawn submission fall back to an earlier eligible response or no comparison. Flashcard reveals count toward completion. Accuracy divides correct results by graded results and remains absent when none have grades.

### 11. `answer_attempts`

Each submission stores an increasing integer `id`, its `bookId`, `questionId`, `roundId`, JSON `response`, nullable `isCorrect` and millisecond `answeredAt`. Attempt IDs preserve submission order across clock changes. Simulated test submissions stay in `study_sessions`.

`RoundStorage.effectiveAttempts` selects unscoped attempts (`roundId IS NULL`) and submissions still referenced by their own item’s `attemptId`. Preview and answer counts use this selection. Across practice scopes, the last effective graded attempt determines whether a question needs correction. Any effective wrong attempt qualifies the question for historical mistake preview.

---

## Referential Integrity

SQLite enforces foreign keys. Migration and restore also check that frozen papers are complete, ordered and linked to the correct bank and attempts.

- Deleting a **question bank** cascades to its nodes, questions, rounds, drafts, answers, chats and stars. The `delete_book_sessions` trigger removes older practice sessions and unfinished tests. Submitted tests retain their papers and shared package assets.
- Confirming **Clear Study Records** deletes the bank's rounds, drafts, answer history, sessions, tests and chats in one transaction. The bank and stars remain.
- Deleting a **test session** cascades to its archived questions. `PackageService` removes the package directory when no book or attempt references its hash.
- Deleting a **node** cascades to its questions.
- Deleting a **passage question** cascades to its sub-questions.

---

## Related

- [Architecture Overview](architecture-overview.md)
- [ADR-0017: Practice-Centered Review Loop](../adr/0017-practice-centered-review-loop.md)
- [EZP Package Format](../reference/package-format.md)
