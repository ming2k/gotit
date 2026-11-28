# Changelog

All notable changes to GotIt are documented in this file. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
semantic versioning.

## [Unreleased]

### Added

- OpenCode Go provider gateway for the `https://opencode.ai/zen/go/v1` subscription relay, with DeepSeek V4.1 Flash as the default model and automatic OpenCode session-affinity headers (`x-opencode-session`, `x-opencode-client`, `x-opencode-request`).
- Provider-level channel affinity metadata so relay-specific routing headers stay separate from wire-protocol authentication.
- Linux desktop runtime support: an injected FFI SQLite factory, XDG data paths,
  native GTK file dialogs with Save As export, capability-gated haptics and
  sharing, desktop keyboard navigation, and a checksummed release bundle.
- `integration_test/platform_boot_test.dart` plus the `linux-runtime-smoke` CI
  job, which open a real on-disk WAL database on Linux instead of only compiling.
- ADR-0014 and the Supported Platforms reference.

### Changed

- Platform selection now happens once in `lib/platform/app_services.dart`; the
  `AppDatabase` singleton and settable `databaseFactory` were replaced by an
  injected factory and explicit path policy (`AppPaths`).
- Desktop credentials are probed before the first frame, so a missing or locked
  keyring surfaces a retry screen instead of failing on the first AI request.
- Material widgets and theming now come from `package:material_ui` and
  `package:cupertino_ui`, the SDK packages that replace the now-deprecated
  `package:flutter/material.dart`. Locale delegates are assembled in
  `lib/l10n/l10n.dart` so the app's `MaterialLocalizations` come from the same
  implementation as its `MaterialApp`.
- CI and release workflows are pinned to Flutter `3.50.0`, matching the SDK the
  project actually targets, and `pubspec.yaml` declares `flutter: ">=3.50.0"` so
  an older toolchain fails at `pub get` instead of mid-build.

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
