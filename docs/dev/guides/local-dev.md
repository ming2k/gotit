# How to Develop GotIt Locally

This guide covers running, debugging, and testing GotIt on a local device or emulator, plus the day-to-day workflows for database migrations, localization, and demo data. For release builds, signing, and CI, see the [Build & Release Engineering Guide](build-and-release.md).

---

## 1. Prerequisites

- Flutter SDK 3.50+ (Dart 3.14+).
- **Android**: Android SDK Platform matching `flutter.compileSdkVersion` (36 on Flutter 3.50.1) and JDK 17+.
- **iOS**: macOS with Xcode and CocoaPods.

Supported targets are Android and iOS only; see [Supported Platforms](../../reference/supported-platforms.md).

```bash
flutter --version
flutter doctor
```

---

## 2. Run the App

```bash
flutter pub get

# Development flavor (auto-seeds 7 demo question banks)
flutter run --flavor dev -t lib/main_dev.dart

# Production flavor (clean library, no dev/QA tooling)
flutter run --flavor prod -t lib/main_prod.dart
```

Add `-d <device-id>` to pick a target; `flutter devices` lists the available ones.

### 2.1 Why Plain `flutter run` Fails

GotIt has no `lib/main.dart`. Running `flutter run` without options fails with:

```text
Target file "lib/main.dart" not found.
```

Every run needs both options, and they must match:

| Option | Selects | Values |
| :--- | :--- | :--- |
| `--flavor` | Native build variant (application ID, iOS scheme) | `dev`, `prod` |
| `-t` | Dart entrypoint | `lib/main_dev.dart`, `lib/main_prod.dart` |

Mismatches are rejected at two points:

- **Android builds** enforce flavor and entrypoint matching in `android/app/build.gradle.kts`. Dev debug and profile also permit `integration_test/*.dart`. Dev debug accepts the Flutter test runner’s generated `build/test/listener_<number>.dart`.
- **Startup (all platforms)**: `main()` in each entrypoint checks `appFlavor` and throws a `StateError` if the app was launched with the wrong flavor.

### 2.2 Flavor Matrix

| Flavor | Entrypoint | Application ID | Demo data | Dev/QA tooling |
| :--- | :--- | :--- | :--- | :--- |
| `dev` | `lib/main_dev.dart` | `com.hihusky.gotit.dev` | Seeded on first launch by `DevDemoSeeder` | Included |
| `prod` | `lib/main_prod.dart` | `com.hihusky.gotit` | None | Excluded |

Each flavor installs under its own application ID, so both can sit on one device without sharing a database, package cache, or diagnostics log.

### Practice tutor in development

The dev entrypoint uses `AI_MODE=auto` by default. Without a saved API key,
Practice shows **模拟流 · Offline** and streams a fixed example. With a key,
sending a message contacts the configured provider. Adding or removing a key
switches the open drawer between separate histories and drafts. Simulated
chats live in memory until you leave Practice.

Use a launch flag to choose a backend for the entire run.

```bash
# Stay offline in Practice even with a saved key.
flutter run --flavor dev -t lib/main_dev.dart --dart-define=AI_MODE=mock

# Exercise provider setup, missing credentials and real replies.
flutter run --flavor dev -t lib/main_dev.dart --dart-define=AI_MODE=real
```

An explicit `AI_MODE` takes precedence over the legacy
`--dart-define=MOCK_AI_STREAM=true` flag. Production always uses the real
provider. The dev flags only affect the Practice tutor. The connection test
in Settings still contacts the provider.

---

## 3. Hot Reload

While `flutter run` is attached, these keys act on the running app:

| Key | Action | Description |
| :--- | :--- | :--- |
| `r` | **Hot Reload** | Applies code changes without resetting the current screen state. |
| `R` | **Hot Restart** | Re-runs `main()`, rebuilding application state and services. |
| `p` | **Toggle Layout Paint** | Overlays widget bounds, padding, and alignment guides. |
| `o` | **Toggle Platform** | Switches simulated platform behavior between Android and iOS. |
| `b` | **Toggle Brightness** | Toggles platform brightness (light / dark). |
| `w` | **Widget Hierarchy Dump** | Dumps the active widget tree to stdout. |
| `q` | **Quit** | Disconnects and stops the running process. |

---

## 4. Debugging

### 4.1 Visual Studio Code

`.vscode/launch.json` defines **GotIt Dev (Debug)**, **GotIt Dev (Offline AI Stream)** (`AI_MODE=mock`), **GotIt Dev (Real AI)** (`AI_MODE=real`), **GotIt Dev (Release)**, **GotIt Prod (Debug)**, and **GotIt Prod (Release)**. Each one already passes the matching `--flavor` and entrypoint.

1. Install the **Flutter** and **Dart** extensions.
2. Select a configuration in the Run and Debug view and press `F5`.
3. Click the margin next to a line number to set a breakpoint. Execution pauses there for variable inspection, expression evaluation, and stepping.

### 4.2 Android Studio / IntelliJ

1. Open the project folder with the Flutter plugin enabled.
2. Add `--flavor dev` (or `prod`) and the matching entrypoint to the run configuration.
3. Select the target device from the toolbar.
4. Click **Debug** (`Shift + F9`).

### 4.3 Flutter DevTools

Open the DevTools URL that `flutter run` prints, or launch it directly:

```bash
flutter pub global run devtools
```

- **Flutter Inspector**: Live widget tree navigation, widget select mode, and flex layout inspection.
- **Network Profiler**: HTTP and SSE streaming traffic, including OpenAI and Google Gemini token streams.
- **Memory Profiler**: Leaks and unreleased image decoders.
- **Logging View**: Console output and SQLite query logs.

### 4.4 Diagnostics Log

Crash reporting is local unless a `SENTRY_DSN` is injected at build time (see the [Build & Release Engineering Guide](build-and-release.md)). The local diagnostics log is capped at 5 MB in the application support directory and never contains API keys, prompts, question content, or backup data.

---

## 5. Testing

```bash
# Static analysis (zero issues required)
flutter analyze --fatal-infos

# Pure-Dart .ezp package tests
(cd packages/ezp && dart analyze --fatal-infos && dart test)

# Entire Flutter test suite
flutter test

# A single file
flutter test test/unit/review_repository_test.dart

# Tests matching a name pattern
flutter test --name "streaks"

# With coverage output
flutter test --coverage
```

`test/` uses `sqflite_common_ffi` on the workstation. Most tests use in-memory databases. Backup tests use disposable files so they can exercise WAL handling, swaps and startup recovery. Mobile builds use the sqflite plugin.

### 5.1 Device Integration Tests

`integration_test/` runs on a real device, simulator, or emulator:

| Test | Covers |
| :--- | :--- |
| `platform_boot_test.dart` | The real composition root opens an on-disk WAL database. A backup round-trip restores a recent write and an image. |
| `app_e2e_smoke_test.dart` | The real `GotItApp` with platform services in a throwaway data directory: import a demo bank, practice, Review, a full test, every Settings page. |

```bash
# All integration tests (the dev flavor bundles the demo archives)
flutter test integration_test --flavor dev -d <device-id>
```

The **Integration** workflow (`.github/workflows/integration.yml`) runs them nightly and on demand on Android API 26, 29 and 34 emulators. Run them locally before merging changes to the composition root, path policy, database factory, navigation, or import pipeline.

### 5.2 Large question banks

Run the test alone to reduce interference from other suites.

```bash
flutter test --no-pub -r expanded test/flows/large_bank_flow_test.dart
```

The fixture creates 1,000 and 10,000 questions, each with a separate passage.
It checks order, passage context, bulk lookups and a random 20-question paper.
It reports time to open practice, the change in resident memory, average time
to change position and save it across 100 jumps, and time to draw the paper.
Compare repeated runs on the same host and SDK. The measurements include
the test process and in-memory SQLite. They exclude widget rendering, mobile
storage and platform channels. CI checks correctness without timing thresholds.

---

## 6. Database Migrations

- Add every schema change to `AppDatabase.migrations` and bump `AppDatabase.schemaVersion`.
- Add a migration test that opens the previous schema, inserts representative rows, runs the migration, and asserts both structure and data.
- Run `flutter test test/unit/backup_service_test.dart` after changing any table, because the backup manifest embeds the schema version.
- Never add migration logic to `onDowngrade`: downgrades must fail without deleting data.

```bash
flutter test test/unit/database_migration_test.dart
flutter test test/unit/backup_service_test.dart
flutter test test/unit/package_atomicity_test.dart
```

---

## 7. Localization

All user-facing strings live in `lib/l10n/app_en.arb` and `lib/l10n/app_zh.arb`. Run `flutter gen-l10n` after editing either file, or rely on `flutter run` / `flutter build`, which regenerate automatically because `generate: true` is set.

```bash
flutter gen-l10n
```

Do not hardcode user-visible text in widgets. Use `context.l10n.<key>` from `lib/l10n/l10n.dart`, and add the same key to both ARB files.

---

## 8. Demo Data Seeding (`dev` Flavor Only)

Demo packages (`assets/demo_packages/`) are bundled only in the `dev` flavor and omitted from `prod`.

1. Launch the `dev` flavor (`flutter run --flavor dev -t lib/main_dev.dart`).
2. On a fresh installation, `DevDemoSeeder` imports all 7 built-in demo banks on startup.
3. To re-import after clearing the database, tap **Load 7 Built-in Demo Banks** on the empty Library screen, or go to **Settings** -> **Data & Storage** -> **Sample Data & QA** -> **Import 7 Built-in Demo Banks**.
