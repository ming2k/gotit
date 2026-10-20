# SuperMemo-2 (SM-2) Algorithm Specification

## Overview

**GotIt** implements an enhanced SuperMemo-2 (SM-2) spaced repetition scheduling algorithm in `lib/domain/services/srs_service.dart`. The scheduler optimizes review timing to maximize long-term memory retention while minimizing study load.

---

## State Variables

Each question maintains an `SrsState` record containing:

| Variable | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `intervalDays` | `int` | `0` | Days until the next review |
| `easeFactor` | `double` | `2.5` | Multiplier reflecting item difficulty (clamped `[1.3, 2.5]`) |
| `repetitions` | `int` | `0` | Number of consecutive successful reviews |
| `lapses` | `int` | `0` | Number of times the user rated the card `Again` |
| `dueDate` | `int?` | `null` | Target timestamp when the card is due for review |
| `reviewState` | `enum` | `newCard` | `newCard (0)`, `learning (1)`, `review (2)`, `relearning (3)` |

---

## Rating Scale

Users rate recall using four progressive grades:

1. **`Again` (Failed)**: Complete recall failure. Requires immediate relearning.
2. **`Hard` (Difficult)**: Correct recall achieved with significant hesitation.
3. **`Good` (Standard)**: Correct recall achieved with normal effort.
4. **`Easy` (Trivial)**: Immediate, effortless recall.

---

## Scheduling Rules & Formulas

### 1. Handling `Again` (Failed Recall)
When a user fails a review:
- **Ease Factor**: Decreases by `0.2`:
  $$\text{ease}' = \max(1.3, \text{ease} - 0.2)$$
- **Interval**: Resets to `1` day step.
- **Repetitions**: Resets to `0`.
- **Lapses**: Increments by `1`.
- **Review State**: Transitions to `relearning`.
- **Due Date**: Scheduled immediately in the current session ($+ 1\text{ minute}$).

### 2. Handling `Hard` (Difficult Recall)
When recall is slow:
- **Ease Factor**: Decreases by `0.15`:
  $$\text{ease}' = \max(1.3, \text{ease} - 0.15)$$
- **Interval**: Scaled by $1.2\times$:
  $$I' = \max(1, \lfloor I \times 1.2 \rfloor)$$
- **Repetitions**: Increments by `1`.
- **Review State**: Transitions to `review`.

### 3. Handling `Good` (Standard Recall)
Normal successful review step:
- **Interval**:
  $$I' = \begin{cases} 1 & \text{if } \text{repetitions} = 0 \\ 6 & \text{if } \text{repetitions} = 1 \\ \lfloor I \times \text{ease} \rfloor & \text{if } \text{repetitions} \ge 2 \end{cases}$$
- **Ease Factor**: Retained unchanged (clamped to $[1.3, 2.5]$).
- **Repetitions**: Increments by `1`.
- **Review State**: Transitions to `review`.

### 4. Handling `Easy` (Effortless Recall)
Bonus progression for easy items:
- **Ease Factor**: Increases by `0.15`:
  $$\text{ease}' = \min(2.5, \text{ease} + 0.15)$$
- **Interval**:
  $$I' = \begin{cases} 4 & \text{if } \text{repetitions} = 0 \\ \lfloor I \times \text{ease} \times 1.3 \rfloor & \text{if } \text{repetitions} \ge 1 \end{cases}$$
- **Repetitions**: Increments by `1`.
- **Review State**: Transitions to `review`.

---

## Human-Readable Interval Formatting

`SrsService.intervalLabel(state, rating)` projects human-readable duration strings:

| Due Delay ($\Delta t$) | Display Label |
| :--- | :--- |
| $\Delta t < 1\text{ day}$ | `< 1 day` |
| $\Delta t = 1\text{ day}$ | `1 day` |
| $1\text{ day} < \Delta t < 30\text{ days}$ | `N days` |
| $30\text{ days} \le \Delta t < 365\text{ days}$ | `M months` |
| $\Delta t \ge 365\text{ days}$ | `Y years` |
