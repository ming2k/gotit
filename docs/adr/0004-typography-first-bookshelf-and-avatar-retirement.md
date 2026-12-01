# ADR-0004: Typography-First Bookshelf Architecture and Generic Icon Retirement

- **Status**: Accepted; card layout in §2.1 superseded by [ADR-0017](0017-practice-centered-review-loop.md) §2.6
- **Date**: 2026-10-25
- **Deciders**: Engineering & Product Design Team

---

## 1. Context

In earlier iterations of **GotIt**, library cards and detail headers featured a leading visual avatar (`BookAvatar`), implemented as a 50 dp rounded square with a pastel container fill and a stock Material Icon (defaulting to `Icons.menu_book_rounded`, with an arbitrary 8-case string mapping for `school`, `calculate`, `explore`, etc.).

User feedback and product analysis revealed three critical deficiencies with this pattern:

1. **Absence of Semantic Indicator Value**:
   Unlike photo albums or media libraries where thumbnails convey authentic item identity, generic clip-art icons provide zero discriminative signal. Because the vast majority of imported or user-authored question banks lacked explicit icon metadata, the bookshelf presented a repetitive wall of identical open-book icons (`menu_book_rounded`). Users identify study banks by subject name (e.g., "Advanced Mathematics", "Computer Networks"), not by generic glyphs.

2. **Severe Horizontal Viewport Constriction**:
   On standard mobile viewports (360–400 dp width), the avatar and its margin consumed 64 dp (over 16% of the screen width). This squeezed the title column, forcing moderate-length book titles to truncate aggressively with ellipses (`...`), concealing essential version, year, or subject designations.

3. **Placeholder Aesthetic vs. Professional Tooling**:
   Colored boxes with generic vector icons resemble low-fidelity template scaffolding rather than a serious, refined learning instrument. Reference study tools (such as Anki, Apple Notes, and Obsidian) deliberately avoid generic clip-art, prioritizing pristine typography and actionable review metrics.

---

## 2. Decision

We make an uncompromising, clean break from legacy placeholder iconography by adopting a **Typography-First & Data-Dense Bookshelf Architecture**:

### 2.1 Complete Retirement of `BookAvatar` in the UI Layer
- **Bookshelf Cards (`HomeScreen`)**: Remove the leading `BookAvatar`. The question bank title, volume statistics, progress indicators, and Spaced Repetition (SRS) due badges expand across the full width of the card.
- **Title Wrapping Freedom**: Titles are granted full horizontal width with two-line wrap tolerance (`maxLines: 2`), ensuring complete legibility for comprehensive study titles without premature ellipsis truncation.
- **Active Session Hero Banner (`Continue Learning`)**: Remove the thumbnail avatar, allowing the active book title, current question step, progress indicator, and the prominent Resume CTA to form a cohesive, distraction-free header.
- **Quick-Actions Modal Sheet**: Align book title and progress summary directly against the sheet padding for immediate clarity.
- **Book Detail Inspection Header (`BookDetailScreen`)**: Remove the 60 dp avatar, presenting book title, description, and chapter metadata in a clean typographic layout.
- **Component Pruning**: Excise `lib/ui/common/book_avatar.dart` to prevent dead-code accumulation.

### 2.2 Total Purge of Legacy Icon Data & Helpers
- **Schema & Model Cleanup**: Purge the `icon` column from the SQLite `books` table definition (`app_database.dart`), the `Book` domain model (`book.dart`), and package import logic (`book_importer.dart`).
- **Dead Code Pruning**: Delete `AppColors.bookColors` and `AppColors.getBookColor`, which existed solely to generate pastel tints for the retired avatars.
- **Key Dictionary Hygiene**: Delete dead keys such as `AppKeys.practiceExplanationAskAiButton` from `app_keys.dart`.
- **Zero Legacy Baggage**: Do not preserve speculative backward-compatibility shims or ghost columns. The codebase remains lean, idiomatic, and strictly aligned with active functionality.

---

## 3. Consequences

### Positive
- **Superior Typography and Legibility**: Long book titles render fully without truncation across all mobile form factors.
- **Clean, Professional Learning Environment**: Eliminates visual noise, restoring the serene and focused atmosphere of professional knowledge tools.
- **Radical Code & Schema Hygiene**: Eliminates dead columns, obsolete color palettes, unneeded keys, and redundant avatar widget hierarchies with zero technical debt remaining.
- **No Legacy Burden**: Fully aligned with YAGNI principles; no ghost fields or dead code left behind.

### Negative / Trade-Offs
- Cards no longer feature a colorful square badge on the left edge. This is an intentional reduction of visual noise in favor of text clarity and mastery progression.
