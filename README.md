# GotIt

A cross-platform native Flutter application for structured learning, question bank management, and targeted practice.

## Key Features

- **Local-First & Offline Capable**: SQLite persistence (WAL) with [versioned migrations](docs/explanation/database-design.md). Schema v4 removes obsolete schedules and archives submitted test papers so completed attempts survive book deletion.
- **Complete Backup & Restore**: Export a `.gotitbackup` archive containing the library, progress, starred questions, AI history, and package images; restore validates integrity and swaps data atomically.
- **Hardware-Backed Credentials**: AI API keys live only in Android KeyStore / iOS Keychain, never in preferences or backups.
- **Rich Question Types**:
  - Single / Multiple choice questions with tactile cards and instant verification feedback.
  - 3D physical flip flashcards.
  - Fill-in-the-blank & cloze questions with automatic answer comparison.
  - Reading comprehension & passage questions with parent context preservation.
- **Gamified Audio & Haptic Feedback**: Ascending streak sound effects, custom vibrations, and confetti celebration on correct answers.
- **AI Tutor Companion**: 72% viewport companion drawer supporting modern OpenAI Responses API, Google Gemini, and OpenAI chat completions streaming protocols with question-aware context injection, explicit timeouts, and cancellation.
- **Localized Interface**: English and Simplified Chinese through Flutter's `gen-l10n` pipeline, with English fallback.
- **Study Modes**:
  - **Practice Mode**: Flexible interactive learning with chapter practice, starring, and instant explanations. Each book and chapter keeps its own resume position. A round summary offers targeted retries. Flashcards count toward progress and stay out of graded accuracy.
  - **Review**: Mistakes and starred questions gathered per book, each one tap away from practice.
  - **Test Mode**: Simulated exams with a configurable question count, foreground timer and resumable papers per book or chapter.
  - **Preview Mode**: Read-only browsing with answers and explanations revealed.
- **Package Management**: Import question banks from `.ezp` (Easy Quiz Package) files with image asset extraction.
- **Environment Isolation**: Separate `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) flavors. The `dev` flavor auto-seeds 7 demo question banks on first launch and includes QA seeding controls; `prod` builds exclude all demo assets and dev/QA tooling.

## Getting Started

### Prerequisites

- Flutter SDK 3.50+ (Dart 3.14+)
- Android SDK Platform 36 for Flutter 3.50.1, or macOS with Xcode for iOS. See [Supported Platforms](docs/reference/supported-platforms.md) for runtime requirements.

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

In dev, Practice streams an offline example until you configure an API key.
See [local development](docs/dev/guides/local-dev.md#practice-tutor-in-development)
to force offline replies or test provider setup.

### Practice keyboard shortcuts

Use a hardware keyboard or forward keys to Android with `scrcpy -K`.

| Keys | Action |
| :--- | :--- |
| `A S D F` | Choose positions 1–4. Single choice submits immediately. Multi-select toggles each choice. |
| `1`–`9` | Choose by position. |
| `Space` or `Enter` | Check a multi-select answer, reveal a flashcard, or advance after answering. The last question opens the overview. |
| `W` / `E` or `←` / `→` | Go to the previous or next question. Supports rapid presses and hold-to-repeat. |
| `↑` / `↓` or `PageUp` / `PageDown` | Scroll long question stems and explanations vertically. |
| `Q` / `Z` | Toggle star, or show the explanation when available. |
| `Ctrl+R` (`Cmd+R` on iOS) | Reset the current question. |
| `T` | Open AI Tutor. An empty conversation or unsent draft gets input focus unless a reply is streaming. |
| `/` | Focus the tutor input while reading. |
| `Enter` / `Shift+Enter` in the tutor input | Send or insert a line break. |
| `Esc` | Leave a fill-in-the-blank or tutor input, close the drawer, or exit Practice, one step at a time. |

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
unsigned iOS compile check. Publication waits for both builds and verifies the bundle checksum. See the
[Build & Release Guide](docs/dev/guides/build-and-release.md) and
`docs/dev/guides/manual-testing.md` for the release checklist.

### Documentation

- [Architecture Overview](docs/explanation/architecture-overview.md)
- [Database Design](docs/explanation/database-design.md)
- [Backup Format](docs/reference/backup-format.md)
- [Build & Release Guide](docs/dev/guides/build-and-release.md)
- [Local Development Guide](docs/dev/guides/local-dev.md)
- [Manual Testing Guide](docs/dev/guides/manual-testing.md)
- [Widget Inspector Guide](docs/dev/guides/widget-inspector.md)
- [Architecture Decision Records](docs/index.md#7-architecture-decision-records-adrs)

[Project governance](docs/governance.md)
