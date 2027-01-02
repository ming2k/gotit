# Changelog

All notable changes to GotIt are documented in this file. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
semantic versioning.

## [Unreleased]

## [1.4.3] - 2027-01-03

### Changed

- **AI Tutor** puts **Explain it** first by default. Add, edit, hide or reorder quick prompts in an empty chat or in settings.
- Jump to a chapter’s first question from the toolbar in whole-bank practice and preview. The chapter list shows question ranges and keeps your current round intact.
- **Reset this question** now undoes the answer in the current round. Reset answers stay in backups and no longer count toward progress, mistakes, answer history or comparisons.

## [1.4.2] - 2027-01-02

### Changed

- Use practice search to find text or jump to a question by number within the active queue.
- Clear a Library search without closing the search field.
- Show shorter AI tutor action labels in English and Chinese.

## [1.4.1] - 2027-01-01

### Changed

- Keep active Mistakes and Starred rounds in sync with new and resolved items while preserving already-answered questions, bookmarks and round recency.
- Remove top-level Mistakes and Starred filter chips from Library and use a compact preview icon button on round tiles.
- Streamline fill-in-the-blank inputs with inline submission for single-blank questions and shorten long trailing blank underscores in prompts.

## [1.4.0] - 2027-01-01

### Added

- Start, resume and compare practice rounds for a question bank, chapter, mistakes or starred questions. Each round preserves its question order, position, drafts and answers.
- Export one question bank with its progress, tests, images and AI chats. Restore it without replacing other banks. Confirm before replacing an existing copy.
- Review data use under **Settings → Privacy & Data**. Review the AI service address before sending a message and withdraw permission from the tutor.
- Search the current practice round and jump directly to a matching question.

### Changed

- Find mistakes and starred questions in Library. Use a bank’s quick actions to choose practice or preview. Delete a question bank from its details menu after confirmation.
- Existing practice bookmarks continue as round 1. The upgrade retains the answers the previous version still had.
- Production builds keep diagnostic logs on the device. Share a log manually from **Settings → Data & Storage** when you need help.
- GitHub releases distribute a signed Android APK and its checksum. The signing key, Google Play bundle and debugging files stay on the build machine.

### Fixed

- Protect upgraded libraries after interrupted writes, low storage and attempts to open a newer database.
- Reject incomplete backup records and missing local images. Restoring a text-only question bank clears its old import marker so the next startup keeps its records.
- Preserve the previous library and images when an interrupted restore leaves an empty or incomplete database. Startup asks for recovery if it cannot verify which files are safe to keep.

## [1.2.6] - 2026-12-31

### Added

- Jump to a question by number in Question Overview. The grid opens around the current question and shows progress, graded accuracy and color-coded status counts.
- Check chapter progress and accuracy on the book page. Search questions and explanations to start practice from a result.
- Zoom in on images, star questions from test results and ask AI Tutor about a test answer.

### Changed

- Use W and E to move between questions, Q to toggle a star and Ctrl+R (Cmd+R on iOS) to reset. Use ASDF or number keys to choose answers. HJKL no longer selects answers.
- Hold navigation keys to move through questions and use the arrow or page keys to scroll long explanations.

## [1.2.5] - 2026-12-28

### Added

- Choose answers with ASDF, HJKL or number keys in Practice. Press T to open AI Tutor and / to focus the input.
- Restore unsent tutor drafts per conversation while the practice screen stays open.

### Changed

- Development builds stream an offline example in Practice when no API key is configured. Set `AI_MODE=mock` or `AI_MODE=real` to force a backend.

## [1.2.4] - 2026-12-28

### Changed

- Give answer text more room by removing the status icons and their reserved space from choice cards.
- Remove the Regenerate button from tutor replies. Failed requests still offer Retry.

## [1.2.3] - 2026-12-28

### Added

- Resume, save and exit, or discard an unfinished test per book or chapter. The timer tracks foreground time.
- Practice round summaries with targeted retries, independent star badges and a viewed state for flashcards.
- File preparation help and backup restore on the empty Library screen. Import errors identify relevant fields in the selected language.
- Contextual tutor prompts and regeneration for the latest turn. A failed replacement preserves the prior reply.

### Fixed

- Preserve typed answers across navigation. Tests use the latest edit on submission, including clearing an answer.
- Exclude ungraded cards from accuracy while retaining their contribution to progress.
- Separate restore commit from cleanup, stop startup on failed recovery and support backup export on older SQLite engines.
- Distinguish dismissed or unconfirmed shares from a completed handoff. Allow cancellation before backup publication or restore installation.
- Reject damaged or duplicate ZIP entries and symbolic links in question banks before installation.
- Allow the Android dev debug build to run Flutter’s generated integration test entrypoint.

### Changed

- Start questions at the top in practice and tests. Choices follow the prompt and scroll with it above the fixed controls.
- Show a compact setup sheet before the AI Tutor has a key or saved messages. Existing conversations stay readable after the key is removed.
- Sample test questions in SQLite and batch large ID lookups. Add nightly Android API 26 and 29 checks alongside API 34.
- Wait for both mobile builds and verify the Android bundle checksum before publishing a release.

## [1.2.2] - 2026-12-27

### Added

- Centralized icon definitions (`AppIcons`, `AppIconSize`) and SVG rendering in `MarkdownView`.
- Live multi-select headings with selection counts and missed/wrong choice summaries in `ChoiceQuestionView`, plus live draft syncing across questions in simulated tests.
- Project governance charter ([docs/governance.md](docs/governance.md)) and structured engineering documentation under `docs/dev/guides/` and `docs/dev/standards/`.

### Changed

- Extracted `PracticeSessionController`, `PracticeFeedbackController`, `PracticeQuestionLayout`, `PracticeActionBar`, and `QuestionStem` from `PracticeScreen`, keeping primary controls fixed at thumb height and pausing auto-advance on user scroll.
- Replaced raster PNG provider logos with SVG assets via `flutter_svg`, renamed `MnemoraCard` to `AppCard`, simplified `DopamineProgressBar`, and defaulted confetti celebration to off.
- Refactored `AiService.streamChatEvents` onto a `StreamController` so cancelling a turn immediately closes the HTTP client even during silent reasoning phases.
- Allowed `integration_test/*.dart` entrypoints for non-release `dev` Android builds in `android/app/build.gradle.kts`.

### Fixed

- Fall back to recursive copy-and-delete in `BackupService` when moving restored packages across filesystem mount points (`EXDEV`).
- Delete `.pending/<packageId>` marker files rather than treating them as directories during orphan package cleanup, and route `LocalCrashReporter` through `AppPaths`.
- Keep the Library screen bank count stable across search queries.

### Removed

- Retired the `estuary` AI provider preset with automatic settings and secure-storage cleanup on startup, and removed the unused `cupertino_icons` dependency.

## [1.2.1] - 2026-12-21

### Fixed

- Prevent late saves from overwriting submitted tests or changing retired sessions.

### Changed

- Practice feedback uses short tones and three haptic modes. The new setting defaults to Standard and ignores the former on/off preference.

### Removed

- Removed background spaced repetition scheduling. Database v3 deletes obsolete schedules during upgrade and backup restore. Answers, stars and test history remain available.

## [1.1.2] - 2026-12-19

### Added

- Offline simulated AI tutor (`--dart-define=MOCK_AI_STREAM=true` in the
  `dev` flavor) with an in-memory chat repository and a matching VS Code
  launch configuration.

### Changed

- Extracted `AiChatController` per question on the practice screen so in-flight
  AI tutor streams continue across drawer close/reopen and question switches,
  and stop with any partial reply saved once when leaving practice.
- Unified user, assistant, and status message bubbles in the AI Tutor drawer
  and gated the send button until session history has loaded.

### Fixed

- AI Tutor markdown rendering now supports soft line breaks, inline and display
  LaTeX math inside Markdown blocks, and Chinese bold emphasis around CJK
  punctuation while leaving code spans literal.

## [1.1.1] - 2026-12-19

### Added

- `packages/ezp`, a pure-Dart package for the `.ezp` format (ADR-0019) with the
  `ezp` CLI (`validate`, `inspect`, `pack`, `schema`) and a generated JSON
  Schema (draft 2020-12) for editor completion. Demo banks are now packed and
  checked with it, and the archives are reproducible.
- Unified reasoning setting and AI turn lifecycle (ADR-0020): one reasoning
  control works for every provider, and the tutor shows Connecting,
  Reasoning, and Writing states.
- Test tab: a question map for jumping between questions, swipe-to-delete in
  test history, and a delete action on the result screen.
- Book-level reset answers action with confirmation on the Book Detail screen.
- Widget diagnostics for the Flutter Inspector on every configurable widget,
  without learner content ([Widget Inspector guide](docs/dev/guides/widget-inspector.md)).
- Release gate `tool/check_release_readiness.sh` and Sentry symbol upload
  `tool/upload_symbols.sh`. Release bundles are obfuscated with split debug
  info.
- End-to-end integration smoke test and a nightly Android emulator workflow.

### Changed

- Unified light and dark theme builders with shared `AppShapes` surfaces.
- AI Tutor drawer redesign: a compact header that grows with text size,
  bubbles for both sides, tighter text, drafts, delete confirmation, updated
  empty/suggestion states, and a new waiting state. The copy button was removed
  because replies are selectable.
- Replaced the in-practice reset-all menu with a per-question reset that
  preserves progress elsewhere in the book.
- Updated AI provider presets and Gemini `thinkingLevel` request payloads for
  newer Gemini reasoning models.
- Import errors now name the exact question for missing `type`, cloze
  `answer`, flashcard `front`/`back`, and passage `questions` fields.
- Tests are organised into `test/unit`, `test/widget`, `test/flows`, and
  shared `test/support`.

### Fixed

- Layout overflow at large text sizes (200%) or on 320 px phones in the
  question overview (also at normal size), flashcards, empty states,
  settings rows, chapter picker, confirmation dialogs, the library header, and
  the test screen.
- AI Tutor header buttons and the message field now meet the 48×48 touch
  target minimum.
- Confetti respects the system "reduce motion" setting and no longer blocks
  taps.
- Importing a non-ZIP file reports an invalid archive instead of a missing
  `data.json`.

## [1.1.0] - 2026-12-01

### Added

- OpenCode Go provider gateway for the `https://opencode.ai/zen/go/v1` subscription relay, with DeepSeek V4.1 Flash as the default model and automatic OpenCode session-affinity headers (`x-opencode-session`, `x-opencode-client`, `x-opencode-request`).
- Provider-level channel affinity metadata so relay-specific routing headers stay separate from wire-protocol authentication.
- ADR-0015 and a mobile-only Supported Platforms reference.
- ADR-0016 recording the question type scope and multi-select grading.
- **Review** tab (ADR-0017): Due, Mistakes, and Starred review sets for every
  book, each one tap away from practice. The same sets appear in Book Detail.
- Starring a question from the practice bottom bar. Stars are kept when answers
  are reset or study records are cleared.
- Test history in Book Detail, showing score, date, correct count, and duration.
  Each test reopens its full results, and results with wrong answers offer
  **Practice Mistakes**.
- Restoring a backup from an older schema version. The staged copy is upgraded
  with the same migrations as an app upgrade before it replaces the live
  database.

### Changed

- The product logo is now the blue-and-orange GotIt mark. `assets/branding/app_icon.svg` is the single source, `tool/generate_brand_assets.sh` renders the Android legacy, Android adaptive, and iOS launcher icons from it, and the `prod` adaptive-icon background is Brand Blue (`#1B6BF3`) while the `dev` flavor keeps Amber (`#D97706`).
- The Settings hub's AI Tutor row now reads "AI Tutor" with the active provider
  on the right; key status moved to the AI Tutor page header.
- The AI Tutor page is regrouped into Connection, Model & Reasoning, System
  Persona, and Prompt Context sections. Provider, protocol, and model are
  single-line rows that open a bottom-sheet picker, text inputs use a filled
  style that contrasts with the card in both themes, and reasoning effort is a
  segmented control. Picking "Custom Model" now reliably shows the model ID field.
- Platform selection now happens once in `lib/platform/app_services.dart`; the
  `AppDatabase` singleton and settable `databaseFactory` were replaced by an
  injected factory and explicit path policy (`AppPaths`).
- The composition root probes credentials before the first frame when
  `AppCapabilities.probeSecureStorage` is set, so a missing or locked keyring
  surfaces a retry screen instead of failing on the first AI request.
- Material widgets and theming now come from `package:material_ui` and
  `package:cupertino_ui`, the SDK packages that replace the now-deprecated
  `package:flutter/material.dart`. Locale delegates are assembled in
  `lib/l10n/l10n.dart` so the app's `MaterialLocalizations` come from the same
  implementation as its `MaterialApp`.
- CI and release workflows are pinned to Flutter `3.50.0`, matching the SDK the
  project actually targets, and `pubspec.yaml` declares `flutter: ">=3.50.0"` so
  an older toolchain fails at `pub get` instead of mid-build.
- Package validation rejects an answer key listed twice and a `true_false`
  question with more than one answer.
- Navigation is now **Library**, **Review**, and **Settings**. Revealing a tab
  refreshes it silently.
- Library cards are larger: a 16 sp title, a meta line with chapters, questions,
  and when the book was last studied, a 6 dp progress bar, and an
  `answered/total · accuracy% correct` line with a due badge. Tapping a card
  continues the book's most recent practice position in its own scope.
- Book Detail shows Answered, Correct, and Accuracy, the book's review sets, the
  most recent practice position with its chapter, and recent tests.
- Database schema v2: stars move to `starred_questions`, absorbing every
  bookmarked question and every question that was in a collection.
  `user_answers.isMarked`, `user_answers.everWrong`, and
  `study_sessions.collectionId` are removed. Active sessions are unique per
  book, mode, and chapter.

### Removed

- The **Records** and **Collections** tabs, `CollectionDetailScreen`, the
  in-practice collection picker, and the `collections` and `collection_items`
  tables. Collected questions are migrated to stars.
- The Linux desktop target: the `linux/` GTK runner, the `linux-smoke` and
  `linux-runtime-smoke` CI jobs, the `linux` release job, and the
  `gotit-linux-x64.tar.gz` artifact. Android and iOS are now the only supported
  platforms; the platform-agnostic desktop branches in `lib/platform/` remain.

### Fixed

- Practicing a chapter or a collection no longer erases the whole-book practice
  position. Each scope now keeps its own session.
- Bookmarking an unanswered question no longer counts it as answered in Library
  and Book Detail progress.
- An abandoned simulated test no longer changes progress. Answers are recorded
  only when the test is submitted.
- Resuming a `Test` session from the former Records tab no longer opens it as
  practice.
- Relative times such as "2d ago" are localized.
- Multi-select choice questions (`multiple_choice` with several answer keys)
  are graded correctly. Previously the first tap was submitted and graded
  against any one correct key, so a partial selection counted as correct and
  was scheduled by SRS as recalled. Choices now toggle, a **Check** button
  confirms, and the selection must equal the answer set exactly, in both
  practice and test mode.
- Answered choice questions in practice are locked until reset. Tapping
  another choice after the answer was revealed no longer regrades the
  question or re-rates it in SRS.

## [1.0.1] - 2026-11-20

### Added

- Isolated `dev` and `prod` flavors across Android, iOS, and Linux with distinct
  application IDs, display names, launcher icons, and Dart entrypoints.
- `DemoSeedPort` abstraction with a development-only `DevDemoSeeder` that seeds
  the 7 demo banks once on first launch.
- ADR-0012 and the Build & Release Engineering Guide covering the flavor matrix,
  signing, fail-closed guards, and CI workflows.

### Changed

- Split `lib/main.dart` into `lib/main_dev.dart` and `lib/main_prod.dart` over a
  shared `lib/bootstrap.dart`, and reject flavor/entrypoint mismatches at startup
  and build time.
- Demo `.ezp` assets are bundled only for `dev`; `prod` builds remove demo assets,
  QA seeding controls, and internal error details.
- Sentry reports now carry the active flavor and environment.
- Upgraded Android Gradle Plugin, Gradle, Kotlin, and Flutter dependencies.

### Fixed

- Tapping choice and flashcard text now selects answers across the whole card, and
  cloze stems render correctly in test result review.

## [1.0.0] - 2026-11-09

### Added

- Complete `.gotitbackup` export and atomic restore with manifest, schema, size,
  path-traversal, SHA-256, and SQLite integrity validation.
- Append-only database migration framework with a non-destructive production
  schema baseline and explicit downgrade rejection.
- Hardware-backed secret storage as the only persistent source of AI API keys,
  with per-provider namespaces and fail-closed error handling.
- Background-isolate `.ezp` import with staged assets, pending-import markers,
  startup reconciliation, and rollback compensation.
- Local JSONL diagnostics, optional Sentry crash reporting via `SENTRY_DSN`, a
  global error boundary, and a retryable startup failure screen.
- English and Simplified Chinese localization through Flutter `gen-l10n`.
- Versioned simulated-test result persistence (answers, SRS state, session
  snapshot, and wall-clock elapsed time) in a single transaction.
- Explicit AI Tutor connect/idle timeouts, cancellation, credential redaction,
  and per-screen service ownership.
- Release signing through `android/key.properties` with fail-closed packaging,
  GitHub Actions CI/release workflows, branded launcher icons, splash screens,
  and an iOS privacy manifest.
- Retryable error states for the library, book details, practice, test, records,
  and collections screens.

### Changed

- Replaced the destructive schema hard-reset policy with tested migrations.
- Replaced plaintext preference credentials with secure-store-only storage.
- Replaced first-launch automatic demo seeding with explicit user action.
- Split the AI and backup services into injectable, testable boundaries.
- Disabled Android backup and device transfer for all application data.

### Removed

- Legacy `SecretsStorage`, plaintext `ai_api_key` preferences, and the
  `apiKey` field from connection profile JSON.
- Legacy `.mnq`/`.zip` import documentation and the auto-seed preference.
- Debug signing fallback for release builds.

### Security

- API keys are excluded from preferences, backups, logs, and crash reports.
- Android `allowBackup`, `fullBackupContent`, and data-extraction rules exclude
  all application data.
- iOS Keychain items use `first_unlock_this_device`.

### Fixed

- Test mode no longer loses answers, SRS updates, or elapsed time.
- Deleting a book from its detail page now removes package assets.
- AI HTTP clients no longer leak across tutor sessions.
- Interrupted imports no longer leave books pointing at missing assets.
- Documentation now matches runtime WAL, migration, and credential behavior.
