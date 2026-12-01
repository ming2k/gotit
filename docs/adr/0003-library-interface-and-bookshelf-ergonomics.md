# ADR-0003: Library Interface Information Architecture and Bookshelf Ergonomics

- **Status**: Superseded in part by [ADR-0017](0017-practice-centered-review-loop.md) (§2.1 and the card-tap rule in §2.3)
- **Date**: 2026-10-24
- **Deciders**: Engineering & Product Design Team

---

## 1. Context

The original **Library** (`HomeScreen`) in **GotIt** suffered from critical role confusion and cognitive overload:

1. **Button Clutter & "Engineering Dashboard" Syndrome**:
   Every card on the library screen was packed with three heavy interactive buttons (`FilledButton.tonal` for Practice/Resume, alongside two `OutlinedButton`s for Test and Preview). For a typical library containing 6 question banks, the user viewport was bombarded with 18 competing buttons with disparate visual weights. This cluttered layout felt like an engineering test harness rather than a focused, elegant reading and learning environment.

2. **Inverted Hierarchy & Redundant Navigational Paths**:
   Tapping the card pushed `BookDetailScreen`, which already housed full practice modes, test controls, chapter outlines, and analytical breakdowns. Exposing identical execution triggers on both the primary card surface and the detailed inspection page created navigational redundancy and conflicting gesture targets (card tap, inner button taps, swipe-to-delete, and long-press delete).

3. **Absence of Focus and Context Awareness**:
   Users who entered the application in the middle of a study session had no prominent visual anchor guiding them back to their active quiz. Instead, active session state was hidden within individual card button labels (`15/60`), forcing users to scan every card row to identify where they left off.

---

## 2. Decision

We make a clean break from the legacy monolithic card pattern by applying the Apple Human Interface Guidelines (HIG) and Material 3 principles of **Progressive Disclosure** and **Context Awareness**:

### 2.1 Dedicated "Continue Learning" Hero Section
- **Dynamic Context Anchor**: When an active study session exists (`StudySession.isActive == true`), a prominent, elevated Hero banner is dynamically mounted at the top of the Library view.
- **Single Focal Call-to-Action (CTA)**: The Hero card displays the active question bank avatar, title, session mode (`Practice` or `Preview`), current step (`Question X of Y`), a smooth progress bar, and a single high-emphasis `Resume` action button (`FilledButton.icon`).
- **One-Tap Re-entry**: Tapping the Resume button pushes `PracticeScreen` or `TestScreen` directly on the root navigator (`rootNavigator: true`), preserving full-screen quiz immersion without distracting navigation chrome.

### 2.2 Clean Bookshelf Visual Hierarchy
- **Complete Elimination of Multi-Button Card Bloat**: The three embedded action buttons are excised from the `MnemoraCard` surface.
- **High-Information, Low-Noise Typography**: Each book row presents a crisp `BookAvatar` (50 dp), bold title, total question volume, and chapter count.
- **Visual Progress & Mastery Indicators**: For question banks with recorded answers, a slender progress bar (4 dp), answered count ratio, percentage, and accuracy indicator (`% correct`) provide at-a-glance mastery without visual clutter.
- **Spaced Repetition (SRS) Status Badges**: Books with cards scheduled for review on or before the current timestamp (`dueDate <= now`) display an alert pill badge (`X due`), summarizing actionable review volume directly on the shelf.

### 2.3 Secondary Action Modal Sheet (Progressive Disclosure)
- **Compact Overflow Trigger**: Each book card provides a lightweight trailing overflow icon (`Icons.more_vert_rounded`), in addition to long-press detection on the card body.
- **Native Modal Bottom Sheet (`showModalBottomSheet`)**: Triggering secondary actions opens a rounded modal sheet displaying:
  1. Book summary header (avatar, title, question volume, answered progress).
  2. `Start Practice` / `Resume Practice` (with current question indicator).
  3. `Simulated Test` (timed examination mode).
  4. `Preview Flashcards` (direct answer and formula inspection).
  5. `View Details & Chapters` (drilldown to `BookDetailScreen`).
  6. `Delete Question Bank` (destructive confirmation flow).
- **Primary Card Navigation**: Tapping the body of any book card navigates directly to `BookDetailScreen`, keeping drilldown navigation fluid and intuitive.

### 2.4 Optimized Database Aggregations
- **Batch Progress Aggregation**: `UserAnswerRepository.getProgressSummaries(bookIds)` executes a single indexed SQL query with `GROUP BY bookId` to compute answered and correct question counts in a single round-trip.
- **Batch SRS Due Count Aggregation**: `SrsRepository.getDueCountsByBooks(bookIds)` queries due counts across all library question banks in one batch, eliminating N+1 database queries during library rendering.

---

## 3. Consequences

### Positive
- **Visual Serenity & Cognitive Clarity**: Removing 18+ buttons cleanses the screen, restoring a refined reading-room atmosphere where typography and progression take center stage.
- **Frictionless Re-engagement**: Learners can resume ongoing sessions with a single tap from the top Hero banner.
- **Zero Loss of Functionality**: Every secondary mode (Test, Preview, Chapter navigation, Deletion) remains reachable via the quick-actions sheet or the detail page.
- **Superior Performance**: Batch database queries eliminate N+1 queries during library startup and tab switches.

### Negative / Trade-Offs
- Launching an explicit mode other than the default from the library root requires tapping the `...` menu or navigating through `BookDetailScreen` (an extra tap for secondary modes, trading premature exposure for visual order and focus).
