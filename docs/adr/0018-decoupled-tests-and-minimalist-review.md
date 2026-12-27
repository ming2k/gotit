# ADR-0018: Decoupled Tests and Minimalist Review

- **Status**: Accepted. [ADR-0021](0021-retire-scheduling.md) supersedes the decision to retain the scheduling table.
- **Proposed amendment** [ADR-0023: Resume unfinished tests from their original papers](0023-resumable-tests.md)
- **Date**: 2026-04-17
- **Deciders**: Engineering & Product Design Team
- **Supersedes**: [ADR-0017](0017-practice-centered-review-loop.md) §2.1, §2.3, §2.5, and the due-badge rules in §2.6
- **Amends**: [ADR-0002](0002-settings-information-architecture-and-navigation.md) (removes exam volume from Practice Settings)

---

## 1. Context

ADR-0017 consolidated the application around Practice, removing Records and Collections. In actual use, two structural problems emerged:

1. **Review was unclear and overloaded with SRS scheduling.**
   - `ReviewScreen` rendered three equal-weight numeric tiles (`Due`, `Mistakes`, `Starred`) per book, duplicating the exact same widget inside `BookDetailScreen`.
   - Because GotIt does not mandate a spaced-repetition workflow, `Due` created cognitive overhead and overlapped with `Mistakes` without explaining which set to study first.
   - The `Library` header and every book card also surfaced `due` badges that carried no meaning for learners who practice chapter-by-chapter.
2. **Simulated tests were tightly coupled to practice across both UI and persistence.**
   - Launching a test had no dedicated composer: learners had to open a book's overflow menu or drill into `BookDetailScreen`, and could neither pick a chapter scope nor adjust question count at launch time (question count was buried in `Settings → Practice & Feedback`).
   - Completed test history was embedded inside `BookDetailScreen` alongside book metadata, metrics, review sets, and the chapter tree, with no cross-book test list or single-record deletion.
   - Submitting a test overwrote `user_answers` and `srs_reviews` (`StudyResultRepository.persistTestResults`), polluting daily practice progress and accuracy metrics.
   - Tapping **Practice mistakes** on a test result opened `ReviewScope(ReviewSet.mistakes)` for the entire book instead of the questions missed on that specific test.

---

## 2. Decision

Apply Occam's Razor and strict separation of concerns across the top-level surfaces and data boundaries.

### 2.1 Top-Level Navigation

`MainNavigationScreen` exposes four orthogonal tabs:

| Tab | Question it answers | Root screen |
| :--- | :--- | :--- |
| **Library** | Which question bank do I practice? | `HomeScreen` |
| **Review** | What mistakes or starred items do I want to revisit? | `ReviewScreen` |
| **Test** | How do I take a simulated exam or inspect past exams? | `TestHubScreen` |
| **Settings** | How do I configure the app? | `SettingsScreen` |

### 2.2 Removal of `due` from Review and Library

- `ReviewSet` (`lib/data/models/practice_scope.dart`) drops `due` and retains only `mistakes` and `starred`.
- `ReviewRepository` (`lib/data/repositories/review_repository.dart`) queries only `user_answers (isCorrect = 0)` and `starred_questions`.
- `HomeScreen` drops `SrsRepository` and all `due` badges from the bookshelf header and book cards.
- The `srs_reviews` SQLite table remains untouched to preserve v1/v2 backup compatibility without forcing a schema migration.

### 2.3 Minimalist Review Surface

- `ReviewScreen` replaces the per-book three-tile matrix with a single `SegmentedButton<ReviewSet>` switching between **Mistakes (N)** and **Starred (M)**.
- Below the segmented control, books with non-zero items in the active segment are rendered as clean, single-tap rows (`AppKeys.reviewBookTile`) that open `PracticeScreen` with `ReviewScope(selected)`.
- Empty segments display a direct, unambiguous empty state (`No mistakes` / `No starred questions`).
- `ReviewSetTiles` (`lib/ui/common/review_set_tiles.dart`) is deleted, and `BookDetailScreen` no longer duplicates review sets.

### 2.4 Dedicated Test Hub and Isolated Test Lifecycle

- `TestHubScreen` (`lib/ui/screens/test/test_hub_screen.dart`) owns the entire test workflow:
  - **Composer**: select question bank, select scope (`Whole Book` or any chapter node), pick question count (`10 / 20 / 50 / 100`, persisted via `SettingsRepository.setTestQuestionCount` as the remembered default), and start the exam.
  - **History**: lists all completed tests across every book (`StudySessionRepository.getAllCompletedTests`), newest first, with score percentage, book title, accuracy/duration summary, timestamp, tap-to-review (`TestResultScreen`), and single-record deletion (`StudySessionRepository.deleteSession`).
- `TestScreen` accepts explicit `bookId`, optional `nodeId`, and optional `questionCount`, sampling answerable non-flashcard questions from the chosen scope.
- **Data isolation**. `StudySessionRepository.saveTestSnapshot` finalizes only the active test’s `study_sessions` snapshot (`isCompleted = 1`, `isActive = 0`, `answersJson`, `elapsedSeconds`). It leaves practice answers and stars unchanged.
- **Exact mistake remediation**: `PracticeScope` adds `QuestionIdsScope(List<int> questionIds)` (`isResumable == false`). **Practice Test Mistakes** on both `TestScreen` (post-submit) and `TestResultScreen` (history) launches `PracticeScreen` with the exact question IDs missed on that test.
- **Boundary cleanup**:
  - `HomeScreen` quick-actions sheet removes **Simulated Test**.
  - `BookDetailScreen` removes the **Test** button and **Recent Tests** section, focusing strictly on book info, practice/preview, learning overview, and the chapter tree.
  - `PracticeSettingsScreen` removes the **Exam & Test Mode** question-count section, and `SettingsScreen` removes the question-count summary from the **Practice & Feedback** row.

---

## 3. Consequences

### Positive

- Every top-level tab has one clear purpose with zero duplicated sections across screens.
- `Review` requires no explanation: two familiar buckets (Mistakes and Starred), one toggle, one tap to practice.
- Tests are a self-contained evaluation loop: learners configure book, chapter, and volume at launch time, inspect cross-book history in one place, delete individual records, and re-practice the exact questions they missed without corrupting daily practice stats.
- Database schema remains at `v2`; existing backups restore cleanly without migration churn.

### Negative / Trade-Offs

- Learners who previously relied on SRS `due` counters no longer see scheduled review queues in the UI.
- Navigating from a book card directly to a test takes a tab switch to **Test** rather than an overflow-menu tap in **Library**.

---

## 4. Alternatives Considered

1. **Keep `due` as an optional toggle in Settings.** Rejected: hidden mode switches multiply UI states and test matrices while leaving the default mental model ambiguous.
2. **Write test answers into `user_answers` behind a composer toggle.** Rejected: keeping tests strictly isolated makes progress metrics predictable and avoids accidental stat pollution; learners who want to drill missed items can do so directly from the result screen via `QuestionIdsScope`.
3. **Drop `srs_reviews` in a v3 database migration.** Rejected: unnecessary schema churn for zero user-facing benefit; keeping the table dormant preserves v1/v2 backup compatibility.

---

## 5. References

- [ADR-0017: Practice-Centered Review Loop](0017-practice-centered-review-loop.md)
- [ADR-0002: Settings Information Architecture and Navigation Ergonomics](0002-settings-information-architecture-and-navigation.md)
- [Database Design](../explanation/database-design.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
