# Architecture Overview

## Overview

**GotIt** is a local-first, offline-capable mobile and desktop learning application built with **Flutter** (Dart 3). It implements clean architecture with unidirectional reactive data flow, domain-scoped repositories, native SQLite database persistence, hardware-backed keystore security, and an intelligent AI tutor companion.

---

## Architectural Layers

```
┌────────────────────────────────────────────────────────┐
│                        UI Layer                        │
│  Screens (Home, Detail, Practice, Test, Records, ...)  │
│  Widgets (QuizChoiceCard, Flashcard, Cloze, Markdown)  │
│  State Management (Provider / ChangeNotifier)          │
└──────────────────────────┬─────────────────────────────┘
                           │ calls
┌──────────────────────────▼─────────────────────────────┐
│                      Domain Layer                      │
│  Services (SrsService, FeedbackService, PackageService)│
│  AI Engine (AiService, AiProviderCatalog, SSE Stream)  │
└──────────────────────────┬─────────────────────────────┘
                           │ coordinates
┌──────────────────────────▼─────────────────────────────┐
│                       Data Layer                       │
│  Repositories (BookRepo, QuestionRepo, SrsRepo, ...)   │
│  Database (AppDatabase - SQLite, canonical schema)     │
│  Security (SecretStore - Android KeyStore/Keychain)    │
│  Preferences (SettingsRepository - SharedPreferences)  │
└────────────────────────────────────────────────────────┘
```

### 1. UI Layer

- **Screens**: Each screen represents a cohesive user journey:
  - `HomeScreen`: Uncluttered bookshelf browsing with progress indicators, SRS review badges, "Continue Learning" Hero resume card, search filtering, import orchestration, and secondary action bottom sheets.
  - `BookDetailScreen`: Metric analytics, SRS queues, chapter/node tree, custom collections, and session history.
  - `PracticeScreen`: Interactive PageView quiz interface, dopamine progress bar, confetti particles, and the 72% AI Tutor companion sheet.
  - `TestScreen`: Exam simulation with timer countdown, question grid, and diagnostic results report.
  - `RecordsScreen`: Study session telemetry, recency grouping, and learning duration stats.
  - `CollectionsScreen` & `CollectionDetailScreen`: Custom bookmarks and smart mistake notebook.
  - `SettingsScreen`: Root settings hub exposing four second-level pages — `AppearanceSettingsScreen` (theme mode), `PracticeSettingsScreen` (interaction toggles and exam defaults), `AiTutorSettingsScreen` (gateway, model, credentials, persona, prompt context), and `DataSettingsScreen` (backup/restore, diagnostics export, storage counters, full reset; `dev` flavor also renders QA demo seeding).
- **Environment Isolation (`AppEnvironment` & Flavors)**: `main_dev.dart` (`dev` flavor, `com.hihusky.gotit.dev`) injects `DevDemoSeeder` (`DemoSeedPort`) and enables automatic first-install sample seeding and QA controls; `main_prod.dart` (`prod` flavor, `com.hihusky.gotit`) supplies `AppEnvironment.prod()` with `demoSeeder == null` and zero `lib/dev/` imports or `assets/demo_packages/` assets.
- **Components**: Reusable, tactile widgets in `lib/ui/common/` and `lib/ui/screens/practice/components/`:
  - `QuizChoiceCard`: Spring-scaled card with green verification and red error shake physics.
  - `FlashcardView`: 3D perspective flip card rotating around the Y-axis.
  - `ClozeInputView`: Multi-blank text input with automatic answer diffing.
  - `MarkdownView`: Hybrid markdown parser with native LaTeX math formula rendering (`flutter_math_fork`).
  - `DopamineProgressBar` & `ConfettiWidget`: Positive reinforcement reward system.

### 2. Domain Layer

- **`SrsService`**: Mathematical implementation of the SuperMemo-2 (SM-2) spaced repetition algorithm. Owns review rating calculations (`Again`, `Hard`, `Good`, `Easy`), Ease Factor clamping (`1.3` to `2.5`), and lapse management.
- **`FeedbackService`**: Orchestrates auditory feedback using native `AudioPlayer` (`streak_1.mp3` through `streak_ace.mp3`, `wrong.mp3`) and subtle device haptics.
- **`PackageService`, `PackagePreparer` & `BookImporter`**: `PackagePreparer` hashes, decodes, validates, and extracts the `.ezp` archive in a background isolate. `BookImporter` performs a single transactional database insert. A pending-import marker plus startup reconciliation guarantees that a book never points at a missing asset directory, even if the process dies mid-import.
- **`BackupService`**: Exports a consistent `.gotitbackup` archive (SQLite snapshot plus package assets), validates manifest/digest/schema on restore, and swaps the database and package roots atomically with rollback copies.
- **`PackageValidator`**: Strict, versioned validation of the `.ezp` v2 contract. Collects every problem with a precise JSON path and rejects the whole package if any exist.
- **`AiService` & `AiProviderCatalog`**: Multi-protocol streaming AI integration supporting modern OpenAI Responses API (`/v1/responses`), Google Gemini (`streamGenerateContent`), and OpenAI Chat Completions (`/v1/chat/completions`) protocols. Providers also declare a channel affinity, so relay channels such as OpenCode Go attach their mandatory session-routing headers without leaking that concern into the wire protocols.

### 3. Data Layer

- **Local Database (`AppDatabase`)**: Encapsulates `sqflite` managing `quiz.db` with 10 relational tables, foreign key constraints (including self-referential cascade on nodes and questions), WAL journaling, and append-only versioned migrations. The production baseline is schema v1; downgrades are rejected without deleting data.
- **Repositories**: Domain-specific data gateways providing typed CRUD operations:
  - `BookRepository`: Querying books ordered by recent study activity.
  - `NodeRepository`: Recursive chapter tree reconstruction.
  - `QuestionRepository`: Aggregating questions and parent passage contexts.
  - `UserAnswerRepository`: Atomic answer persistence.
  - `SrsRepository`: Review schedule updates and due card queues.
  - `StudySessionRepository`: Multi-mode study session state and progress resume.
  - `CollectionRepository`: Collection aggregation and question tagging.
  - `ChatRepository`: Multi-session AI history and settle-based scroll offsets.
- **Security (`SecretStore`)**: Hardware-backed secret storage utilizing Android KeyStore (AES-GCM) and iOS Keychain via `flutter_secure_storage`. API keys exist only in the secure store and the in-memory active-provider cache; the keychain item is device-bound and Android backups are disabled.
- **Observability (`CrashReporter`)**: `LocalCrashReporter` writes a size-capped JSONL diagnostic log; `SentryCrashReporter` activates only when `SENTRY_DSN` is injected at build time. Startup failures render a retryable screen instead of a white screen.
- **Preferences (`SettingsRepository`)**: Reactive settings persistence backed by `shared_preferences`.

---

## Design Principles

1. **Idiomatic Flutter & Clean Architecture**: Uses standard Flutter constructs (`Provider`, `ChangeNotifier`, `ValueNotifier`, `FutureBuilder`, `Stream`) without reliance on non-standard frameworks.
2. **Offline-First & Local Sovereignty**: All learning progress, question banks, study history, and AI conversation logs reside locally in SQLite. No cloud account or external backend is required to study.
3. **Responsive Tactile Immersion**: Every interaction is designed with physics-based feedback (spring scales, card flips, audio scales) to maximize cognitive retention and focus.
4. **Localized by Default**: Every user-facing string is generated from `lib/l10n/app_en.arb` and `app_zh.arb` through Flutter's `gen-l10n` pipeline; English is the fallback and the selected locale is persisted in settings.
5. **Recoverable by Design**: User data can be exported and restored as a complete backup, and schema changes are tested migrations rather than destructive resets.
