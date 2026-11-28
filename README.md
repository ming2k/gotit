# GotIt

A cross-platform native Flutter application for structured learning, question bank management, and spaced repetition (SRS).

## Key Features

- **Local-First & Offline Capable**: SQLite persistence (WAL) with versioned, non-destructive schema migrations for packages, chapters, questions, answers, and study sessions.
- **Complete Backup & Restore**: Export a `.gotitbackup` archive containing the library, progress, SRS schedule, collections, AI history, and package images; restore validates integrity and swaps data atomically.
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
  - **Practice Mode**: Flexible interactive learning with chapter filtering, bookmarking, and instant explanations.
  - **Test Mode**: Simulated exam mode with customizable question counts and timer.
  - **Preview Mode**: Read-only browsing with answers and explanations revealed.
- **Package Management**: Import question banks from `.ezp` (Easy Quiz Package) files with image asset extraction.
- **Environment Isolation**: Separate `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) flavors. The `dev` flavor auto-seeds 7 demo question banks on first launch and includes QA seeding controls; `prod` builds exclude all demo assets and dev/QA tooling.

## Getting Started

### Prerequisites

- Flutter SDK 3.50+ (Dart 3.14+)
- Android SDK 34+ and/or iOS 15+
- Linux desktop: `flutter config --enable-linux-desktop`, plus `libgtk-3-dev`, `liblzma-dev`, `libsecret-1-dev`, `clang`, `cmake`, `ninja-build`, `pkg-config`

### Run

```bash
flutter pub get

# Development flavor (com.hihusky.gotit.dev, auto-seeds demo banks)
flutter run --flavor dev -t lib/main_dev.dart

# Production flavor in debug mode (com.hihusky.gotit, pure clean UI)
flutter run --flavor prod -t lib/main_prod.dart

# Linux desktop (same flavors; requires the desktop toolchain above)
flutter run -d linux --flavor dev -t lib/main_dev.dart
```

Desktop data lives under `~/.local/share/<application-id>/` (database, package
assets, diagnostics), and `dev`/`prod` are isolated by their `GApplication` ids.
See [Supported Platforms](docs/reference/supported-platforms.md) for requirements
and known limitations.

### Test

```bash
flutter test
flutter analyze
```

### Release Builds

Release signing is intentionally fail-closed. Create `android/key.properties` from
`android/key.properties.example` (or run `tool/generate_keystore.sh` once) before
building a production Android release:

```bash
flutter build appbundle --release --flavor prod -t lib/main_prod.dart
```

CI runs analysis, tests, a coverage gate, and a debug build. Tagged releases build
a signed AAB and an unsigned iOS compile check. See
`docs/dev/manual-testing.md` for the release checklist.

### Documentation

- [Architecture Overview](docs/explanation/architecture-overview.md)
- [Database Design](docs/explanation/database-design.md)
- [Backup Format](docs/reference/backup-format.md)
- [Build & Release Guide](docs/dev/build-and-release.md)
- [Development & Debugging Guide](docs/dev/development-and-debugging.md)
- [Manual Testing Guide](docs/dev/manual-testing.md)
- [Architecture Decision Records](docs/index.md#7-architecture-decision-records-adrs)
