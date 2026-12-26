# ADR-0016: Question Type Scope and Multi-select Grading

- **Status**: Accepted
- **Date**: 2026-12-01
- **Deciders**: Engineering Team

---

## 1. Context

GotIt supports six question types (`QuestionType` in
`lib/data/models/question_type.dart`). Several mobile-oriented additions were
proposed: ordering, matching, cloze with a word bank, image hotspot, and numeric
answers with tolerance. No package author or user has asked for any of them.

The same review found a defect in an existing type. EZP v2 allows a
`multiple_choice` question to list several answer keys, but `PracticeScreen` and
`TestScreen` submitted the first tapped choice and graded it with
`Question.isCorrectChoiceKey`. Selecting one of two correct keys was therefore
graded correct and rated `good` by SRS.

---

## 2. Decision

### 2.1 Fix Multi-select; Add No New Types

- A choice question is multi-select when its answer lists more than one key
  (`Question.isMultiSelect`). There is no new type string and no format change.
- `ChoiceQuestionView` (`lib/ui/screens/practice/components/`) is the only
  choice renderer, used by both practice and test. In single-answer mode it
  submits on tap. Each multi-select toggle reports the draft in choice order.
  Practice keeps drafts by question ID for the lifetime of the route. **Check**
  (`AppKeys.choiceSubmitButton`) in the action bar commits the practice answer.
  Simulated tests update the session snapshot on every toggle, remove empty
  responses and reveal results only after submission.
- `Question.isCorrectResponse` is the only grading entry point. It compares
  choice keys as a set and every other type's responses in order. The response
  must match exactly; there is no partial credit, because `UserAnswer.isCorrect`
  and the SRS rating mapping are binary.
- `PackageValidator` rejects duplicate answer keys and a `true_false` question
  with more than one answer.

### 2.2 Criteria for Adding a Question Type

A new type is added only when real packages or users ask for it, and only if it:

1. can be answered on a phone without the soft keyboard;
2. has one unambiguous correct state, so binary SRS grading stays meaningful;
3. fits the existing `choices`, `answer`, and `responses` storage, or justifies
   a schema migration under [ADR-0006](0006-production-data-lifecycle-and-backup.md);
4. can be written as plain JSON by a person or an LLM, with no coordinates and
   no visual editor.

Of the candidates reviewed, ordering meets all four with no storage change:
items in `choices`, the correct order in `answer`, graded by the existing
ordered comparison. Image hotspot fails criterion 4.

---

## 3. Consequences

- Multi-answer questions are graded correctly, and their SRS intervals reflect
  actual recall.
- Answered choices in practice are locked until **Reset this question**, so a
  revealed answer can no longer be tapped for credit.
- No package format, schema, or backup change. Existing `user_answers` rows that
  were graded under the defect are not regraded; the next attempt overwrites
  them.
- Each new type waits for evidence of demand, which keeps the validator and both
  quiz screens small.

---

## 4. Alternatives Considered

1. **An explicit `multiple_select` type.** Rejected: it duplicates what the
   answer count already says, and it would break v2 packages that already use
   array answers.
2. **Partial credit for multi-select.** Rejected: it would require non-binary
   grading through `user_answers`, SRS, and statistics.
3. **Building the proposed mobile types now.** Rejected as speculative. Each one
   adds validator rules, UI, and tests with no demonstrated need.

---

## 5. References

- [EZP Package Format](../reference/package-format.md#multiple_choice--true_false)
- [Manual Testing — Scenario 3.6](../dev/guides/manual-testing.md#scenario-36-multi-select-choice)
