# Database Design

## Overview

**GotIt** stores all question banks, study state, user answers, and AI chat sessions in a local SQLite database named `quiz.db`, managed by `AppDatabase` (`lib/data/database/app_database.dart`).

Foreign key enforcement is enabled on every connection, along with WAL journaling and a busy timeout:

```sql
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA busy_timeout = 5000;
```

The production schema starts at **version 1** (`AppDatabase.schemaVersion`). The pre-production v22 schema was intentionally discarded as a clean break; there is no compatibility path from it. Future schema changes are append-only migrations registered in `AppDatabase.migrations` and executed by `SchemaMigrator`. A downgrade is rejected with an error and never deletes data. See [ADR-0006](../adr/0006-production-data-lifecycle-and-backup.md) for the full policy and [Backup Format](../reference/backup-format.md) for the `.gotitbackup` archive.

---

## Entity Relationship Diagram

```mermaid
erDiagram
    books ||--o{ nodes : contains
    books ||--o{ questions : contains
    books ||--o{ user_answers : tracks
    books ||--o{ srs_reviews : schedules
    books ||--o{ study_sessions : logs
    books ||--o{ collections : owns
    nodes ||--o{ nodes : "parent of"
    nodes ||--o{ questions : groups
    questions ||--o{ questions : "parent of"
    questions ||--o{ user_answers : "answered_as"
    questions ||--o{ srs_reviews : "scheduled_as"
    questions ||--o{ ai_chat_sessions : "discussed_in"
    questions ||--o{ collection_items : "collected_as"
    ai_chat_sessions ||--o{ ai_chat_history : contains
    collections ||--o{ collection_items : contains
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

The latest answer state for each question.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Answered question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `response` | TEXT | NULLABLE | JSON array of submitted values |
| `isCorrect` | INTEGER | NULLABLE | `1` correct, `0` wrong, `NULL` ungraded |
| `everWrong` | INTEGER | NOT NULL | `1` if ever answered incorrectly |
| `isMarked` | INTEGER | NOT NULL | `1` if bookmarked |
| `answeredAt` | INTEGER | NOT NULL | Timestamp of last submission (ms) |

### 5. `srs_reviews`

Spaced repetition scheduling records (SM-2). See [SM-2 algorithm reference](../reference/srs-algorithm.md).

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

Active and historical runs across Practice, Test, and Preview modes.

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
| `answersJson` | TEXT | NULLABLE | Opaque per-session answer snapshot (JSON array of submitted answers) |
| `elapsedSeconds` | INTEGER | NOT NULL, DEFAULT 0 | Wall-clock exam duration in seconds |
| `collectionId` | INTEGER | NULLABLE | Source collection, if any |
| `nodeId` | TEXT | NULLABLE | Source node, if any |

A partial unique index guarantees at most one resumable session per book and mode:

```sql
CREATE UNIQUE INDEX index_study_sessions_active
  ON study_sessions (bookId, mode) WHERE isActive = 1;
```

### 7. `collections` & `collection_items`

Custom and smart collections. `collection_items` enforces a unique `(collectionId, questionId)` pairing and tracks insertion order via `position`.

### 8. `ai_chat_sessions` & `ai_chat_history`

Conversational history with the AI tutor. Sessions record settled scroll anchors (`lastScrollIndex`, `lastScrollOffset`, `lastScrollAtBottom`); history rows carry the sender role (`isUser`) and interruption status.

---

## Referential Integrity

Every relationship is enforced at the database level (verified by `test/database_test.dart`):

- Deleting a **book** cascades to its nodes, questions, answers, SRS records, sessions, and collections.
- Deleting a **node** cascades to its questions.
- Deleting a **passage question** cascades to its sub-questions.

---

## Related

- [Architecture Overview](architecture-overview.md)
- [EZP Package Format](../reference/package-format.md)
