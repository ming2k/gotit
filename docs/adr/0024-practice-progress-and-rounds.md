# ADR-0024: Practice progress and round summaries

- **Status**: Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date**: 2026-12-28
- **Would amend**: [ADR-0017](0017-practice-centered-review-loop.md) §§2.4 and 2.6
- **Preserves**: Scoped resume positions and the [separation of practice, review and tests](0018-decoupled-tests-and-minimalist-review.md)

## Context

A learner answered one question correctly and revealed one flashcard. Library and Book Detail reported 50% accuracy. The overview counted the card as unanswered. Starring a mistake also removed it from the overview's wrong count. Each surface interpreted a saved answer differently.

A returning learner may finish a chapter today after answering most of it yesterday. Repeating all mistakes in the book would include unrelated work. A useful summary needs a clear boundary for the questions the learner just studied.

## Proposed decision

### Progress, accuracy and stars

Use [PracticeProgress](../../lib/data/models/practice_progress.dart) for both saved and in-memory aggregates. Count each question once using its latest result.

| Practice record | Studied | Graded | Correct | Overview |
| :--- | :--- | :--- | :--- | :--- |
| No saved answer | 0 | 0 | 0 | Unanswered |
| Revealed flashcard (null grade) | 1 | 0 | 0 | Viewed |
| Incorrect answer | 1 | 1 | 0 | Wrong |
| Correct answer | 1 | 1 | 1 | Correct |

Progress divides studied items by answerable items. Accuracy divides correct answers by graded answers and rounds to a whole percent. With zero graded answers, omit accuracy. The example above gives two studied items and 100% accuracy on one graded question.

[UserAnswerRepository](../../lib/data/repositories/user_answer_repository.dart) aggregates saved rows for both Library and Book Detail. SQLite counts all rows for progress and non-null grades for accuracy. [ReviewRepository](../../lib/data/repositories/review_repository.dart) continues to own stars and mistake membership. The overview shows stars alongside each result and announces both to screen readers.

### Round lifetime

[PracticeSessionController](../../lib/ui/screens/practice/practice_session_controller.dart) starts a round when it loads a scope or starts a retry. It tracks the IDs of successful submissions, including reveals, in memory. Reset removes the affected ID. Drafts, failed writes and preview never contribute.

Completion requires a saved result for every question in the current scope and at least one submission this round. The learner can open the summary from the overview or the last question. Nothing interrupts reading the final explanation. The overview covers the whole scope. The summary counts only this round's submissions. A learner who returns to answer the last two of twenty questions sees a complete scope and a two-item summary.

### Retrying mistakes

Retry selects the round's remaining wrong answers in their original order and starts a transient `QuestionIdsScope`. It leaves the book or chapter bookmark intact and hides previous answers in the new round. Each successful submission replaces its own saved result. Leaving before answering or encountering a write failure keeps the previous mistake available for review. Stars and submitted tests stay unchanged.

## Alternatives and trade-offs

- Counting every studied item in accuracy gives a simple denominator but makes an ungraded reveal lower the score. Excluding cards from both measures would hide progress in card-only banks.
- Persistent round history would enable longitudinal reports. It would also require rules for restoring, resetting and retaining attempts. The proposed design loses the round summary on exit or scope change and requires no schema or backup migration.
- Clearing all wrong answers at retry start would simplify rendering but remove mistakes before the learner could correct them. A transient retry keeps the saved result and the editable state separate.

## Verification and review

[Controller tests](../../test/unit/practice_session_controller_test.dart) cover mixed banks, resume, resets and retry order. [Flow tests](../../test/flows/practice_summary_flow_test.dart) exercise the summary, editable retries and draft isolation. [Compact layout tests](../../test/widget/practice_reachability_test.dart) exercise the last action and semantics in English and Simplified Chinese.

Maintainers should confirm the scope-change boundary and the choice to retain only the latest result per question. Device checks of spoken labels and focus order remain part of [manual verification](../dev/guides/manual-testing.md).
