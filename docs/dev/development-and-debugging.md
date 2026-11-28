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

GotIt separates `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) at both the native flavor and Dart entrypoint boundaries using standard Flutter CLI options:

```bash
cd gotit

# 1. Fetch dependencies
flutter pub get

# 2. Run static code analysis (zero warnings target)
flutter analyze

# 3. Run all unit and widget tests
flutter test

# 4. Launch the dev flavor (auto-seeds 7 built-in demo banks on first launch)
flutter run --flavor dev -t lib/main_dev.dart

# 5. Or launch the pure prod flavor on an isolated clean sandbox
flutter run --flavor prod -t lib/main_prod.dart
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
1. Open the project folder in VS Code.
2. Install the **Flutter** and **Dart** extensions from the Extensions marketplace.
3. Open `lib/main_dev.dart`, `lib/main_prod.dart`, or any screen file.
4. Press `F5` (or select **GotIt Dev (Debug)** / **GotIt Prod (Debug)** in the Run & Debug view).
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

Because `test/` leverages `sqflite_common_ffi`, database operations run completely in-memory on desktop without requiring an Android emulator or device attached. Production desktop builds use the same FFI factory, injected through `lib/platform/app_services.dart`; mobile keeps the sqflite plugin.

### Desktop Runtime Check

```bash
# Real device/desktop run of the platform composition root
flutter test integration_test/platform_boot_test.dart -d linux --flavor dev

# Headless equivalent used by CI
xvfb-run -a flutter test integration_test/platform_boot_test.dart -d linux --flavor dev
```

---

## 7. Release Signing and CI

Release packaging is fail-closed. A debug certificate is never used for release.

```bash
# One-time local signing identity generation
./tool/generate_keystore.sh

# Build the signed production AAB (requires android/key.properties)
flutter build appbundle --release --flavor prod -t lib/main_prod.dart

# Build a debug-signed dev release APK (for local AOT testing with demo data)
flutter build apk --release --flavor dev -t lib/main_dev.dart
```

CI runs `flutter analyze --fatal-infos`, `flutter test --coverage`, a line-coverage
floor, debug APK builds for both `dev` and `prod`, Linux desktop compiles for
both flavors, and a Linux runtime integration test under Xvfb. The release
workflow injects the Android keystore from protected secrets and publishes a
signed `prod` AAB (`app-prod-release.aab`) plus a SHA-256 checksum, and packages
the Linux release bundle as `gotit-linux-x64.tar.gz` with its checksum. The iOS
job performs a `--no-codesign` compile check for the `prod` flavor; distribution
signing is configured on the macOS release runner.

Crash reporting is local by default. Inject a Sentry DSN to enable the remote sink:

```bash
flutter build appbundle --release --flavor prod -t lib/main_prod.dart --dart-define=SENTRY_DSN=https://...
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

## 10. Immediate In-App QA Seeding (`dev` Flavor Only)

Demo packages (`assets/demo_packages/`) are bundled exclusively in the `dev` flavor (`com.hihusky.gotit.dev`) and omitted completely from `prod` (`com.hihusky.gotit`).

1. Launch the `dev` flavor (`flutter run --flavor dev -t lib/main_dev.dart`).
2. On a fresh installation, `DevDemoSeeder` automatically imports all 7 built-in demo banks on startup so the library is ready for debugging immediately.
3. If you clear the database during testing and want to re-import the samples, tap **Load 7 Built-in Demo Banks** on the empty Library screen or go to **Settings** -> **Data & Storage** -> **Sample Data & QA** -> **Import 7 Built-in Demo Banks**.
