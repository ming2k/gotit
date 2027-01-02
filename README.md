# GotIt

A cross-platform native Flutter application for structured learning, question bank management, and targeted practice.

The first release is free to download and use, with no ads, in-app purchases
or subscriptions. AI Tutor is optional. If you use your own API key, your
chosen provider may charge you for requests.

## Key Features

- **Local storage** uses SQLite (WAL) with [versioned migrations](docs/explanation/database-design.md). Schema v6 preserves practice submissions while excluding withdrawn answers from progress and comparisons. Archived tests remain readable after you delete their source question bank.
- **Backup and restore** lets you move [one bank and its progress](docs/tutorials/getting-started.md#6-move-one-question-bank-to-another-device) or the entire library. Backups include rounds, drafts, stars, tests, AI history and images.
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
  - **Practice** saves each round’s question order, answers, drafts and position. Resume a bank, chapter or selection independently. Flashcards count toward progress and stay out of graded accuracy.
  - In **Library**, long-press a bank to practice or preview the whole bank, **Mistakes** or **Starred**. Open a bank’s details to review earlier rounds, repeat the same questions and compare results.
  - **Tests** let you choose a question count and resume a timed paper for a question bank or chapter. The timer pauses in the background.
  - **Preview** shows solutions and answer history without changing practice progress.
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
| `Ctrl+R` (`Cmd+R` on iOS) | Clear the current draft or undo this round’s answer to the question. Earlier rounds keep their answers. |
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

CI runs on pushes to `main` and pull requests. The manual Release workflow
checks the source and compiles iOS without signing or publishing.

Maintainers run `tool/prepare_release.sh` on a clean commit to sign Android
builds locally. Only the APK and its SHA-256 checksum go into the GitHub draft.
Pushing the version tag triggers verification and publication. The signing key,
Play bundle and debugging files stay off GitHub. Follow the
[release guide](docs/dev/guides/build-and-release.md) and
[device checklist](docs/dev/guides/manual-testing.md#6-release-sign-off-checklist).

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
