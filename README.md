# GotIt

A cross-platform native Flutter application for structured learning, question bank management, and spaced repetition (SRS).

## Key Features

- **Local-First & Offline Capable**: SQLite persistence (WAL) with versioned, non-destructive schema migrations for packages, chapters, questions, answers, and study sessions.
- **Complete Backup & Restore**: Export a `.gotitbackup` archive containing the library, progress, SRS schedule, starred questions, AI history, and package images; restore validates integrity and swaps data atomically.
- **Hardware-Backed Credentials**: AI API keys live only in Android KeyStore / iOS Keychain, never in preferences or backups.
- **Rich Question Types**:
  - Single / Multiple choice questions with tactile cards and instant verification feedback.
  - 3D physical flip flashcards.
  - Fill-in-the-blank & cloze questions with automatic answer comparison.
  - Reading comprehension & passage questions with parent context preservation.
- **Spaced Repetition System (SRS)**: Built-in SM-2 scheduling algorithm with intervals, ease factor adaptation, and review states (New, Learning, Review, Relearning).
- **Gamified Audio & Haptic Feedback**: Ascending streak sound effects, custom vibrations, and confetti celebration on correct answers.
- **AI Tutor Companion**: 72% viewport companion drawer supporting modern OpenAI Responses API, Google Gemini, and OpenAI chat completions streaming protocols with question-aware context injection, explicit timeouts, and cancellation.
- **Localized Interface**: English and Simplified Chinese through Flutter's `gen-l10n` pipeline, with English fallback.
- **Study Modes**:
  - **Practice Mode**: Flexible interactive learning with chapter practice, starring, and instant explanations. Each book and chapter keeps its own resume position.
  - **Review**: Due cards, mistakes, and starred questions gathered per book, each one tap away from practice.
  - **Test Mode**: Simulated exam mode with customizable question counts and timer.
  - **Preview Mode**: Read-only browsing with answers and explanations revealed.
- **Package Management**: Import question banks from `.ezp` (Easy Quiz Package) files with image asset extraction.
- **Environment Isolation**: Separate `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) flavors. The `dev` flavor auto-seeds 7 demo question banks on first launch and includes QA seeding controls; `prod` builds exclude all demo assets and dev/QA tooling.

## Getting Started

### Prerequisites

- Flutter SDK 3.50+ (Dart 3.14+)
- Android SDK 34+ and/or iOS 15+

### Run

```bash
flutter pub get

# Development flavor (com.hihusky.gotit.dev, auto-seeds demo banks)
flutter run --flavor dev -t lib/main_dev.dart

# Production flavor in debug mode (com.hihusky.gotit, pure clean UI)
flutter run --flavor prod -t lib/main_prod.dart
```

Each flavor installs under its own application ID, so `dev` and `prod` never
share a database, package cache, or diagnostics log. See
[Supported Platforms](docs/reference/supported-platforms.md) for requirements
and known limitations.

### Test

```bash
flutter test                              # unit, widget, and flow tests
flutter analyze --fatal-infos
(cd packages/ezp && dart test)            # .ezp format package
flutter test integration_test --flavor dev -d <device-id>   # on a device
```

Tests live in `test/unit`, `test/widget`, and `test/flows`, with shared helpers
in `test/support`.

### Question Packages

Banks are `.ezp` archives ([format reference](docs/reference/package-format.md)).
The in-repo `ezp` CLI validates and packs them with the same rules the app uses:

```bash
dart run ezp validate my-bank/
dart run ezp pack my-bank/ -o my-bank.ezp
```

### Release Builds

Release signing is intentionally fail-closed. Create `android/key.properties` from
`android/key.properties.example` (or run `tool/generate_keystore.sh` once) before
building a production Android release:

```bash
flutter build appbundle --release --flavor prod -t lib/main_prod.dart
```

CI runs analysis, tests (app and `ezp`), a coverage gate, generated-source checks,
and debug builds. Tagged releases pass `tool/check_release_readiness.sh`, then
build an obfuscated, signed AAB, upload debug symbols to Sentry, and run an
unsigned iOS compile check. See the
[Build & Release Guide](docs/dev/build-and-release.md) and
`docs/dev/manual-testing.md` for the release checklist.

### Documentation

- [Architecture Overview](docs/explanation/architecture-overview.md)
- [Database Design](docs/explanation/database-design.md)
- [Backup Format](docs/reference/backup-format.md)
- [Build & Release Guide](docs/dev/build-and-release.md)
- [Local Development Guide](docs/dev/local-dev.md)
- [Manual Testing Guide](docs/dev/manual-testing.md)
- [Widget Inspector Guide](docs/dev/widget-inspector.md)
- [Architecture Decision Records](docs/index.md#7-architecture-decision-records-adrs)
