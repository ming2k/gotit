# Database Design

## Overview

**GotIt** stores all question banks, study states, user answers, and AI chat sessions in a local SQLite database named `quiz.db` managed by `AppDatabase` (version 21).

Foreign key enforcement is strictly enabled on every connection:
```sql
PRAGMA foreign_keys = ON;
```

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
    nodes ||--o{ questions : groups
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
The top-level container for an imported question bank package.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Unique book ID |
| `filename` | TEXT | NOT NULL | Package identifier (e.g. `bio_pkg_1680000000`) |
| `name` | TEXT | NULLABLE | Human-readable title |
| `description` | TEXT | NULLABLE | Optional subtitle / summary |
| `totalQuestions`| INTEGER | NOT NULL | Cached count of total questions |
| `totalNodes` | INTEGER | NOT NULL | Cached count of chapter nodes |
| `sortOrder` | INTEGER | NOT NULL | Manual reorder index |
| `icon` | TEXT | NULLABLE | Semantic icon name (`science`, `school`, etc.) |
| `createdAt` | INTEGER | NOT NULL | Creation timestamp in ms |
| `updatedAt` | INTEGER | NOT NULL | Last update timestamp in ms |

### 2. `nodes`
Represents hierarchical chapter headings or topic partitions.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | TEXT | PRIMARY KEY | Unique node ID (e.g. `pkg_n0_0`) |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Parent book |
| `parentId` | TEXT | NULLABLE | Recursive parent node ID |
| `title` | TEXT | NULLABLE | Chapter title |
| `questionCount` | INTEGER | NOT NULL | Number of questions under this node |
| `sortOrder` | INTEGER | NOT NULL | Sibling ordering index |
| `depth` | INTEGER | NOT NULL | Hierarchy nesting depth (0 = root) |

### 3. `questions`
Individual question items supporting multiple formats.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Unique question ID |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `nodeId` | TEXT | NULLABLE, FK `nodes(id)` ON DELETE CASCADE | Owning chapter node |
| `parentId` | INTEGER | NULLABLE | Parent question ID (for passage sub-questions) |
| `content` | TEXT | NOT NULL | Question stem (Markdown + LaTeX) |
| `choices` | TEXT | NULLABLE | JSON array of `QuestionChoice` |
| `answer` | TEXT | NOT NULL | Correct answer key (`A`, `live;data`, etc.) |
| `explanation` | TEXT | NULLABLE | Official explanation text |
| `questionType` | TEXT | NOT NULL | `multiple_choice`, `true_false`, `fill_blank`, `cloze`, `flashcard`, `passage` |
| `frontTemplate`| TEXT | NULLABLE | Flashcard front override template |
| `backTemplate` | TEXT | NULLABLE | Flashcard back override template |
| `format` | TEXT | NOT NULL DEFAULT `'markdown'` | Format dialect |

### 4. `user_answers`
Stores the latest user answer state for every question.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Answered question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `selected` | TEXT | NULLABLE | Selected choice key or entered text |
| `isCorrect` | INTEGER | NULLABLE | `1` = Correct, `0` = Wrong, `NULL` = Flashcard |
| `markedWrong` | INTEGER | NOT NULL | `1` if answered wrong at least once |
| `isMarked` | INTEGER | NOT NULL | `1` = Starred / Bookmarked by user |
| `timestamp` | INTEGER | NOT NULL | Timestamp of last submission |

### 5. `srs_reviews`
Spaced repetition scheduling records (SM-2).

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `questionId` | INTEGER | PRIMARY KEY, FK `questions(id)` ON DELETE CASCADE | Scheduled question |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Owning book |
| `intervalDays` | INTEGER | NOT NULL | Scheduled interval in days |
| `easeFactor` | REAL | NOT NULL | Difficulty multiplier (clamped 1.3 - 2.5) |
| `repetitions` | INTEGER | NOT NULL | Consecutive correct reviews |
| `lapses` | INTEGER | NOT NULL | Times card was forgotten (`Again`) |
| `dueDate` | INTEGER | NULLABLE | Timestamp when card becomes due |
| `lastReviewed`| INTEGER | NULLABLE | Timestamp of last review |
| `reviewState` | INTEGER | NOT NULL | `0` = New, `1` = Learning, `2` = Review, `3` = Relearning |

### 6. `study_sessions`
Tracks active and historical study runs across Practice, Test, and Preview modes.

| Column | Type | Constraints | Description |
| :--- | :--- | :--- | :--- |
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | Session ID |
| `bookId` | INTEGER | NOT NULL, FK `books(id)` ON DELETE CASCADE | Associated book |
| `mode` | TEXT | NOT NULL | `'Practice'`, `'Test'`, `'Preview'` |
| `startTime` | INTEGER | NOT NULL | Session started timestamp |
| `lastActiveTime`| INTEGER| NOT NULL | Last user activity timestamp |
| `currentIndex` | INTEGER | NOT NULL | Last viewed question index |
| `totalQuestions`| INTEGER | NOT NULL | Total questions in session |
| `isCompleted` | INTEGER | NOT NULL | `1` if completed, `0` otherwise |
| `isActive` | INTEGER | NOT NULL | `1` if resumable, `0` if archived |

### 7. `collections` & `collection_items`
Manages custom user tags, favorites, and mistake notebooks.

- `collections`: Defines metadata (`name`, `kind = 'custom' | 'smart'`, `behavior = 'manual' | 'smart_filter'`).
- `collection_items`: Unique pairing of `(collectionId, questionId)` with sort order position.

### 8. `ai_chat_sessions` & `ai_chat_history`
Maintains conversational history with the AI Tutor companion for each question.

- `ai_chat_sessions`: Records question conversation threads along with settled scroll anchor offsets (`lastScrollIndex`, `lastScrollOffset`, `lastScrollAtBottom`).
- `ai_chat_history`: Individual message bubbles with sender role (`isUser = 1 | 0`) and interruption status.
