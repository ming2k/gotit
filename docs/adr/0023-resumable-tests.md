# ADR-0023: Resume unfinished tests from their original papers

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date proposed** 2026-12-28
- **Scope** Proposed amendment to [ADR-0018 §2.4](0018-decoupled-tests-and-minimalist-review.md#24-dedicated-test-hub-and-isolated-test-lifecycle)

## Context

GotIt already saves a test's questions and answers. Leaving a test used to hide
that work. Starting another test in the same scope retired the unfinished
attempt. A separate failure occurred when a learner edited a blank and then
changed pages or handed in the paper without pressing the keyboard's Done
button. The saved answer could be empty or contain the previous text.

## Proposed decision

### Ownership and lifetime

- `TestHubScreen` lists unfinished attempts above the composer. Each book and
  each chapter can have one active test. To start a new test in an occupied
  scope, the learner must submit the current test or confirm its deletion.
  The existing partial unique index on active sessions enforces this rule even
  if the screen has stale data.
- `QuestionRepository.drawTestPaper` samples eligible IDs in SQLite within the
  selected book or chapter subtree. It loads only the chosen questions and
  their passage context. A small pool yields a shorter paper. An empty pool
  creates no session.
- `StudySessionRepository` stores a new paper and its initial snapshot in one
  transaction. `TestAttempt.resume` checks the active session ID and scope,
  reconstructs the original order from `answersJson` and loads question bodies
  from `test_questions`. A missing question, duplicate ID or invalid position
  stops the resume before any write. A learner can still discard that draft.
  Resumed drafts grade saved responses against the frozen questions. Completed
  history retains the grades recorded at submission.
- Submission writes the final snapshot and closes the attempt atomically.
  Both draft saves and discard require an active, unfinished test. This
  protects submitted results from late writes and stale confirmations.
  Discard cascades to the paper rows. Deleting a book removes its unfinished
  tests and retains submitted results and their resources. The existing
  [schema v4](../explanation/database-design.md) supports these transitions.
  Practice answers and stars remain independent.

### Answer capture and time

`TestAttempt` holds the current position and responses. Every edit updates
memory synchronously. Clearing all blanks removes the answer. A partially
filled response preserves blank order and counts as an attempt. The question
model compares answers, and the UI reveals grades after submission.

`TestScreen` waits for 200 ms of typing inactivity before writing text drafts.
Choice edits, navigation and loss of foreground focus request immediate saves.
Each save captures the answers, position and elapsed time together. The
attempt serializes writes so a delayed draft cannot supersede a newer one.
Back navigation offers to save and exit. Both exit and submission wait for
the final write. A failure leaves the paper editable for another attempt.

The timer counts foreground time with a monotonic stopwatch and resumes from
the saved whole seconds. The screen checkpoints every 15 seconds while active.
The timer display updates independently of the question and editor. An abrupt
process kill can lose recent typing and elapsed time since the last successful
write. A normal exit waits for that write.

## Alternatives and trade-offs

- **Always start fresh.** This keeps the composer simple but can silently
  replace a learner's work. One active paper per scope adds a discard step
  while preserving the ability to work on other chapters.
- **Persist only question IDs and reload live content.** This reduces duplicate
  storage but allows question text and grading inputs to change mid-attempt.
  The existing archive already pays the storage cost for reproducible history.
- **Save every keystroke or wait for explicit confirmation.** The first option
  rewrites a full snapshot for each input event. The second can leave visible
  edits out of a submission. Delaying only the disk write keeps navigation
  and grading consistent with the editor.
- **Count wall time while away.** A continuous clock suits a timed examination.
  Pausing on backgrounding suits self-study and makes a saved test useful
  across days. This choice offers no enforcement of an exam deadline.

## Verification and review

[Attempt tests](../../test/unit/test_attempt_test.dart) cover sampling, scope
conflicts, frozen content, restored time, missing paper rows and stale writes.
[Flow tests](../../test/flows/test_resume_flow_test.dart) cover edited and
cleared blanks, background saves, exit failures, resume, discard and compact
layouts in both locales. These automated checks use host SQLite. Device review
should follow the [manual testing guide](../dev/guides/manual-testing.md) for
system back gestures, keyboard composition and app suspension.

Maintainer review remains open on the foreground-only timer and the one-paper
limit per scope. Record the decision, approver, date and supporting evidence
here when ratified.
