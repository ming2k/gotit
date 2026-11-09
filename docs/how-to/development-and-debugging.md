# How to Develop and Debug GotIt

This guide explains how to develop, run with live hot reload, debug interactively, inspect widget trees and network streams, and execute tests using the standard, native **Flutter CLI** and IDE tools.

---

## 1. Prerequisites & Environment

Verify your Flutter installation and platform toolchains:

```bash
# Verify Flutter SDK
flutter --version

# Verify platform toolchains (Android, Linux, macOS, iOS)
flutter doctor
```

---

## 2. Standard Flutter Workflow

There is no need for custom wrapper scripts; GotIt uses standard, native Flutter commands:

```bash
cd gotit

# 1. Fetch dependencies
flutter pub get

# 2. Run static code analysis (zero warnings target)
flutter analyze

# 3. Run all unit and widget tests
flutter test

# 4. Launch the application on the default connected device/desktop
flutter run
```

---

## 3. Interactive Hot Reload Workflow

When running via `flutter run`, the terminal session connects directly to the Dart VM:

| Key | Action | Description |
| :--- | :--- | :--- |
| `r` | **Hot Reload** | Sub-second stateful code update without resetting current screen state. |
| `R` | **Hot Restart** | Re-runs `main()`, rebuilding application state and services. |
| `p` | **Toggle Layout Paint** | Overlays visual widget bounding boxes, padding, and alignments. |
| `o` | **Toggle Platform** | Switches simulated platform behavior between Android and iOS. |
| `b` | **Toggle Brightness** | Toggles platform brightness (Light / Dark). |
| `w` | **Widget Hierarchy Dump** | Dumps the active widget tree to stdout. |
| `q` | **Quit** | Gracefully disconnects and stops the running process. |

---

## 4. IDE Debugging (VS Code & Android Studio)

### Visual Studio Code
1. Open the `/data/projects/gotit` folder in VS Code.
2. Install the **Flutter** and **Dart** extensions from the Extensions marketplace.
3. Open `lib/main.dart` or any screen file.
4. Press `F5` (or select **GotIt (Debug)** in the Run & Debug view).
5. Set breakpoints by clicking the margin next to line numbers. Execution will pause when breakpoints are reached, allowing live variable inspection, expression evaluation, and stepping.

### Android Studio / IntelliJ
1. Open the project folder in Android Studio.
2. Ensure the Flutter plugin is activated.
3. Select your target device from the top toolbar dropdown.
4. Click the green **Debug** bug icon (`Shift + F9`).

---

## 5. Flutter DevTools Integration

Flutter DevTools provides comprehensive performance, widget tree, network, and memory profiling:

While the app is running with `flutter run`, open the DevTools URL printed in your terminal, or launch DevTools directly:

```bash
flutter pub global run devtools
```

Key diagnostics:
- **Flutter Inspector**: Live visual tree navigation, select widget mode, and layout flex inspection.
- **Network Profiler**: Inspect HTTP and SSE streaming traffic (validating OpenAI and Google Gemini token streams).
- **Memory Profiler**: Detect memory leaks or unreleased image decoders.
- **Logging View**: Real-time console and SQLite query logs.

---

## 6. Test-Driven Development (TDD)

Run fast hermetic tests directly with `flutter test`:

```bash
# Run the entire test suite
flutter test

# Run a specific test file
flutter test test/srs_service_test.dart

# Run tests matching a specific name pattern
flutter test --name "SM-2"

# Run tests with code coverage output
flutter test --coverage
```

Because `test/` leverages `sqflite_common_ffi`, database operations run completely in-memory on desktop without requiring an Android emulator or device attached.

---

## 7. Release Signing and CI

Release packaging is fail-closed. A debug certificate is never used for release.

```bash
# One-time local signing identity generation
./tool/generate_keystore.sh

# Verify the generated key.properties points at the private keystore
flutter build appbundle --release
```

CI runs `flutter analyze --fatal-infos`, `flutter test --coverage`, a line-coverage
floor, a debug APK build, and a Linux desktop compile. The release workflow injects
the Android keystore from protected secrets and publishes a signed AAB plus a
SHA-256 checksum. The iOS job performs a `--no-codesign` compile check; distribution
signing is configured on the macOS release runner.

Crash reporting is local by default. Inject a Sentry DSN to enable the remote sink:

```bash
flutter build appbundle --release --dart-define=SENTRY_DSN=https://...
```

Diagnostics are capped at 5 MB in the application support directory and never
contain API keys, prompts, question content, or backup data.

---

## 8. Database Migrations and Backup Testing

- Add every schema change to `AppDatabase.migrations` and bump
  `AppDatabase.schemaVersion`.
- Add a migration test that opens the previous schema, inserts representative
  rows, runs the migration, and asserts both structure and data.
- Run `flutter test test/backup_service_test.dart` after changing any table,
  because the backup manifest embeds the schema version.
- Never add migration logic to `onDowngrade`: downgrades must fail without
  deleting data.

```bash
flutter test test/database_migration_test.dart
flutter test test/backup_service_test.dart
flutter test test/package_atomicity_test.dart
```

---

## 9. Localization Workflow

All user-facing strings live in `lib/l10n/app_en.arb` and `lib/l10n/app_zh.arb`.
Run `flutter gen-l10n` after editing either file (or rely on `flutter run`/`build`,
which regenerates automatically because `generate: true` is set).

```bash
flutter gen-l10n
```

Do not hardcode user-visible English text in widgets. Use `context.l10n.<key>` from
`lib/l10n/l10n.dart`, and add the same key to both ARB files.

---

## 10. Immediate In-App QA Seeding

During manual testing or UI development:
1. Open the running app (`flutter run`).
2. Go to **Settings** -> **Data & Storage** -> **Sample Data & QA**.
3. Tap **Import 7 Built-in Demo Banks**.
4. The database is instantly populated with 7 question banks covering all question formats (Single Choice, Multi-blank Cloze, 3D Flashcards, LaTeX formulas, Reading passages), enabling instant functional verification.
