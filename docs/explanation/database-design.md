# Database Design

## Overview

**GotIt** stores all question banks, study state, user answers, and AI chat sessions in a local SQLite database named `quiz.db`, managed by `AppDatabase` (`lib/data/database/app_database.dart`).

Foreign key enforcement is enabled on every connection, along with WAL journaling and a busy timeout:

```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
```

The current schema is **version 2** (`AppDatabase.schemaVersion`). Version 1 was the first production baseline; the pre-production v22 schema was discarded with no compatibility path. Schema changes are append-only migrations registered in `AppDatabase.migrations` and run by `SchemaMigrator`, both on app upgrade and when restoring an older backup. A downgrade is rejected with an error and never deletes data. See [ADR-0006](../adr/0006-production-data-lifecycle-and-backup.md) for the policy and [Backup Format](../reference/backup-format.md) for the `.gotitbackup` archive.

| Version | Introduced by | Change |
| :--- | :--- | :--- |
| 1 | [ADR-0006](../adr/0006-production-data-lifecycle-and-backup.md) | Production baseline |
| 2 | [ADR-0017](../adr/0017-practice-centered-review-loop.md) | `starred_questions` replaces `user_answers.isMarked` and the collection tables; `user_answers.everWrong` and `study_sessions.collectionId` removed; one active session per book, mode, and chapter |

Every migration is verified by `test/unit/database_migration_test.dart`, which builds the previous schema from a frozen copy in `test/fixtures/` and checks that the upgraded database matches a clean install column for column, index for index, and foreign key for foreign key.

---

## Entity Relationship Diagram

```mermaid
erDiagram
    books ||--o{ nodes : contains
    books ||--o{ questions : contains
    books ||--o{ user_answers : tracks
    books ||--o{ srs_reviews : schedules
    books ||--o{ study_sessions : logs
    books ||--o{ starred_questions : stars
    nodes ||--o{ nodes : "parent of"
    nodes ||--o{ questions : groups
    questions ||--o{ questions : "parent of"
    questions ||--o{ user_answers : "answered_as"
    questions ||--o{ srs_reviews : "scheduled_as"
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

The latest answer of each answered question. A row exists only for a question that was answered, so `COUNT(*)` per book is the answered count. The **Mistakes** review set is every row with `isCorrect = 0`.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Answered question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `response` | TEXT | NULLABLE | JSON array of submitted values |
| `isCorrect` | INTEGER | NULLABLE | `1` correct, `0` wrong, `NULL` ungraded |
| `answeredAt` | INTEGER | NOT NULL | Timestamp of last submission (ms) |

### 5. `srs_reviews`

Spaced repetition scheduling records (SM-2). The **Due** review set is every row with `dueDate <= now`. See [SM-2 algorithm reference](../reference/srs-algorithm.md).

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Scheduled question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `intervalDays` | INTEGER | NOT NULL | Scheduled interval (days) |
| `easeFactor` | REAL | NOT NULL | Difficulty multiplier (1.3–2.5) |
| `repetitions` | INTEGER | NOT NULL | Consecutive correct reviews |
| `lapses` | INTEGER | NOT NULL | Times forgotten |
| `dueDate` | INTEGER | NULLABLE | When the card becomes due (ms) |
| `lastReviewed` | INTEGER | NULLABLE | Last review timestamp (ms) |
| `reviewState` | INTEGER | NOT NULL | `0` New, `1` Learning, `2` Review, `3` Relearning |

### 6. `study_sessions`

Resumable practice positions and simulated test attempts. Preview runs and review-set runs are never stored (see [ADR-0017](../adr/0017-practice-centered-review-loop.md) §2.2).

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Session ID |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Associated book |
| `mode` | TEXT | NOT NULL | `Practice`, `Test`, `Preview` |
| `startTime` | INTEGER | NOT NULL | Session start (ms) |
| `lastActiveTime` | INTEGER | NOT NULL | Last activity (ms) |
| `currentIndex` | INTEGER | NOT NULL | Last viewed index |
| `totalQuestions` | INTEGER | NOT NULL | Questions in the session |
| `isCompleted` | INTEGER | NOT NULL | `1` if completed |
| `isActive` | INTEGER | NOT NULL | `1` if resumable |
| `answersJson` | TEXT | NULLABLE | Test snapshot written and read only by `TestSnapshot`: a JSON array of `{questionId, responses, isCorrect}` for every exam question in exam order (`isCorrect` is `null` when unanswered) |
| `elapsedSeconds` | INTEGER | NOT NULL, DEFAULT 0 | Wall-clock exam duration in seconds |
| `nodeId` | TEXT | NULLABLE | Chapter the practice session covers; `NULL` is the whole book |

A partial unique index allows one resumable session per book, mode, and scope, so a chapter session and the whole-book session stay active side by side:

```sql
CREATE UNIQUE INDEX index_study_sessions_active
  ON study_sessions (bookId, mode, IFNULL(nodeId, '')) WHERE isActive = 1;
```

### 7. `starred_questions`

Questions the learner starred: the **Starred** review set. Starring is independent of answering, so resetting answers or clearing study records keeps stars.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Starred question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `starredAt` | INTEGER | NOT NULL | When the star was added (ms) |

### 8. `ai_chat_sessions` & `ai_chat_history`

Conversational history with the AI tutor. Sessions record settled scroll anchors (`lastScrollIndex`, `lastScrollOffset`, `lastScrollAtBottom`); history rows carry the sender role (`isUser`) and interruption status.

---

## Referential Integrity

Every relationship is enforced at the database level (verified by `test/unit/database_test.dart`):

- Deleting a **book** cascades to its nodes, questions, answers, SRS records, sessions, and stars.
- Deleting a **node** cascades to its questions.
- Deleting a **passage question** cascades to its sub-questions.

---

## Related

- [Architecture Overview](architecture-overview.md)
- [ADR-0017: Practice-Centered Review Loop](../adr/0017-practice-centered-review-loop.md)
- [EZP Package Format](../reference/package-format.md)
