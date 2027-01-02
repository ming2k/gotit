# Architecture Overview

## Overview

**GotIt** is a local-first, offline-capable mobile learning application built with **Flutter** (Dart 3). It implements clean architecture with unidirectional reactive data flow, domain-scoped repositories, native SQLite database persistence, hardware-backed keystore security, and an intelligent AI tutor companion.

---

## Architectural Layers

Screens call repositories directly for study state and use services for import, backup, feedback and AI.

```text
┌────────────────────────────────────────────────────────┐
│                        UI Layer                        │
│  Screens (Library, Detail, Practice, Test, Settings)    │
│  Widgets (QuizChoiceCard, Flashcard, Cloze, Markdown)  │
│  State Management (Provider / ChangeNotifier)          │
└──────────────────────────┬─────────────────────────────┘
                           │ calls
┌──────────────────────────▼─────────────────────────────┐
│                      Domain Layer                      │
│  Services (AiService, FeedbackService, PackageService) │
│  AI Engine (AiService, AiProviderCatalog, SSE Stream)  │
└──────────────────────────┬─────────────────────────────┘
                           │ coordinates
┌──────────────────────────▼─────────────────────────────┐
│                       Data Layer                       │
│  Repositories (BookRepo, QuestionRepo, ReviewRepo)     │
│  Database (AppDatabase - SQLite, canonical schema)     │
│  Security (SecretStore - Android KeyStore/Keychain)    │
│  Preferences (SettingsRepository - SharedPreferences)  │
└────────────────────────────────────────────────────────┘
```

### 1. UI Layer

- **Screens**: Each screen represents a cohesive user journey:
  - The shell (`MainNavigationScreen`) provides Library, Test and Settings tabs. [ADR-0026](../adr/0026-persistent-practice-rounds.md) and [ADR-0028](../adr/0028-dynamic-review-rounds.md) describe the practice workflow and live review round syncing.
  - `HomeScreen` lists searchable question banks. Tapping a card resumes that bank’s most recent active round or starts whole-bank practice. The quick actions offer practice and preview for each scope and a link to details.
  - `BookDetailScreen` lists active rounds, chapters and history. Learners can continue, end, repeat or compare rounds. Only the details menu offers individual bank deletion. A dialog names the bank and requires explicit confirmation.
  - `PracticeScreen` uses `PracticeSessionController` to restore an ordered paper, saved results and drafts by round ID. Live preview shows the answers still in effect across rounds. A historical preview reads the chosen round. Neither advances progress. `PracticeFeedbackController` handles grading feedback and `AiChatController` manages each question's tutor conversation.
  - `TestHubScreen` lists active papers for resume or discard, lets learners choose a book, scope and question count, and opens submitted attempts in `TestResultScreen`.
  - `TestAttempt` owns ordered answers, position, foreground time and serialized snapshots. `TestScreen` handles focus, navigation and confirmation, and reveals results on submission. **Practice mistakes** opens only the questions answered incorrectly in that attempt.
  - `SettingsScreen`: Root settings hub exposing four second-level pages — `AppearanceSettingsScreen` (theme mode), `PracticeSettingsScreen` (interaction and feedback settings), `AiTutorSettingsScreen` (gateway, model, credentials, persona, prompt context), and `DataSettingsScreen` (backup/restore, diagnostics export, storage counters, full reset; `dev` flavor also renders QA demo seeding).
- **Environment Isolation (`AppEnvironment` & Flavors)**: `main_dev.dart` (`dev` flavor, `com.hihusky.gotit.dev`) injects `DevDemoSeeder` (`DemoSeedPort`) and enables automatic first-install sample seeding and QA controls; `main_prod.dart` (`prod` flavor, `com.hihusky.gotit`) supplies `AppEnvironment.prod()` with `demoSeeder == null` and zero `lib/dev/` imports or `assets/demo_packages/` assets.
- **Components**: Reusable, tactile widgets in `lib/ui/common/` and `lib/ui/screens/practice/components/`:
  - `AppCard`: Shared theme-backed card surface used across Library, question bank details and Test screens.
  - `PracticeQuestionLayout` & `PracticeActionBar`: Consistent question reading/choice ergonomics with thumb-reachable primary controls.
  - `QuizChoiceCard`: Spring-scaled card with green verification and red error shake physics.
  - `FlashcardView`: 3D perspective flip card rotating around the Y-axis.
  - `ClozeInputView`: Multi-blank text input with automatic answer diffing.
  - `MarkdownView`: Unified Markdown renderer with inline/display LaTeX math (`flutter_math_fork`), SVG/raster local package images, and CJK bold emphasis handling.
  - `DopamineProgressBar` & `ConfettiWidget`: Positive reinforcement reward system.

### 2. Domain Layer

- **`FeedbackService`**: Selects a tone and haptic pattern for each grade. A corrected retry takes priority over streak rewards. Sound and haptic mode are independent.
- **`PackageService`, `PackagePreparer` & `BookImporter`**: `PackagePreparer` runs `EzpReader` (from `package:ezp`) in a background isolate to hash, decode, and validate the `.ezp` archive, then extracts its assets into a staging directory. `BookImporter` performs a single transactional database insert. A pending-import marker plus startup reconciliation guarantees that a book never points at a missing asset directory, even if the process dies mid-import.
- `LibraryState` coordinates exclusive maintenance across tabs and invalidates cached routes on replacement. `BackupService` validates and stages snapshots. `RestoreJournal` owns the file swap, commit marker and [recovery procedure](../reference/backup-format.md#atomic-restore).
- **`package:ezp` (`packages/ezp`)**: Pure-Dart pub-workspace member that owns the `.ezp` format: data model, `PackageValidator` (collects every problem with a precise JSON path and rejects the whole package if any exist), `EzpReader`/`EzpWriter`, the generated JSON Schema, and the `ezp` CLI. See [ADR-0019](../adr/0019-standalone-ezp-package-and-cli.md).
- **`AiService` & `AiProviderCatalog`**: Multi-protocol streaming AI integration supporting modern OpenAI Responses API (`/v1/responses`), Google Gemini (`streamGenerateContent`), and OpenAI Chat Completions (`/v1/chat/completions`) protocols. Providers also declare a channel affinity, so relay channels such as OpenCode Go attach their mandatory session-routing headers without leaking that concern into the wire protocols.

### 3. Data Layer

- **Local Database (`AppDatabase`)** manages `quiz.db` with `sqflite`, foreign key constraints, WAL journaling and versioned migrations. Schema v3 removes obsolete schedules, and v4 archives submitted test papers in `test_questions` so completed tests survive book deletion. Schema v5 adds practice rounds, ordered items and answer attempts. Schema v6 repairs the effects of earlier resets on progress and comparisons. The app rejects downgrades without deleting data. See [Database Design](database-design.md).
- **Repositories**: Domain-specific data gateways providing typed CRUD operations:
  - `BookRepository`: Querying books ordered by recent study activity.
  - `NodeRepository`: Recursive chapter tree reconstruction.
  - `QuestionRepository`: Aggregating questions and parent passage contexts.
  - `PracticeRoundRepository` persists ordered papers, drafts, progress and immutable attempts transactionally. It keeps whole-bank, chapter, selected and repeated papers fixed while syncing untouched items in active live `mistakes` and `starred` rounds. The repository applies [resets](../adr/0029-practice-answer-reset.md) using `RoundStorage` to identify the answers still in effect.
  - `UserAnswerRepository` reads cumulative results for whole-bank and chapter practice.
  - `ReviewRepository` derives pending mistakes from the latest graded practice answer still in effect and owns stars and per-bank counts.
  - `StudySessionRepository` stores test drafts and submitted history. A single conditional update saves the final snapshot and closes the active test. Later drafts cannot overwrite it.
  - `ChatRepository`: Multi-session AI history and settle-based scroll offsets.
- **Security (`SecretStore`)**: Hardware-backed secret storage utilizing Android KeyStore (AES-GCM) and iOS Keychain via `flutter_secure_storage`. API keys exist only in the secure store and the in-memory active-provider cache; the keychain item is device-bound and Android backups are disabled.
- **Diagnostics**. `LocalCrashReporter` writes a size-capped JSONL log. Production uses only this reporter. Only the development entrypoint reads `SENTRY_DSN` to enable `SentryCrashReporter`. Startup failures offer a retry.
- **Preferences (`SettingsRepository`)**: Reactive settings persistence backed by `shared_preferences`.

---

## Design Principles

1. **Idiomatic Flutter & Clean Architecture**: Uses standard Flutter constructs (`Provider`, `ChangeNotifier`, `ValueNotifier`, `FutureBuilder`, `Stream`) without reliance on non-standard frameworks.
2. **Offline-First & Local Sovereignty**: All learning progress, question banks, study history, and AI conversation logs reside locally in SQLite. No cloud account or external backend is required to study.
3. **Practice and test isolation**. Only practice writes to `user_answers`. Submitting a test leaves practice progress, mistakes and stars unchanged.
4. **Localized by Default**: Every user-facing string is generated from `lib/l10n/app_en.arb` and `app_zh.arb` through Flutter's `gen-l10n` pipeline; English is the fallback and the selected locale is persisted in settings.
5. **Recoverable by Design**: User data can be exported and restored as a complete backup, and schema changes are tested migrations rather than destructive resets.
