# Changelog

All notable changes to GotIt are documented in this file. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
semantic versioning.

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
