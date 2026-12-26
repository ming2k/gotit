# ADR-0012: Environment Flavors and Pure Production Builds

- **Status**: Accepted
- **Date**: 2026-11-16
- **Deciders**: Engineering Team

---

## 1. Context

GotIt previously shipped a single application identifier (`com.hihusky.gotit`) across all builds and bundled demo question banks (`assets/demo_packages/`) along with **Sample Data & QA** controls into every binary. That created three problems:

1. Local development installs shared the same sandbox, SQLite database, and hardware keystore namespace as a production installation on the same device.
2. Production builds carried built-in demo `.ezp` assets and QA seeding UI intended for development verification.
3. Coupling `dev` vs `prod` solely to `kDebugMode` / `kReleaseMode` would prevent hot-reload debugging of the clean production experience (`prod` debug) and prevent building release-mode `dev` builds.

---

## 2. Decision

### 2.1 Explicit `dev` and `prod` Product Flavors

- Partition Android (`productFlavors`), iOS (Xcode schemes and build configurations), and Linux (`FLUTTER_APP_FLAVOR` in CMake) into two flavors:
  - **`dev`**: `com.hihusky.gotit.dev`, launcher label `GotIt Dev`, `-dev` version suffix on Android, distinct amber Android adaptive icon background. Uses debug signing on Android so `devDebug` and `devRelease` can overwrite each other cleanly on development devices.
  - **`prod`**: `com.hihusky.gotit`, launcher label `GotIt`. Retains the fail-closed release signing check requiring `android/key.properties` for `prodRelease`.
- Do not set `default-flavor` in `pubspec.yaml`; every build command must state its target flavor explicitly.

### 2.2 Separate Dart Entrypoints and Asset Isolation

- Remove the ambiguous `lib/main.dart` entrypoint and split execution into:
  - `lib/main_dev.dart`: Requires `appFlavor == 'dev'`, constructs `AppEnvironment.dev(demoSeeder: DevDemoSeeder())`, and invokes `bootstrapApp`.
  - `lib/main_prod.dart`: Requires `appFlavor == 'prod'`, constructs `const AppEnvironment.prod()`, and invokes `bootstrapApp`. Never imports `lib/dev/`.
- Enforce flavor-to-entrypoint parity in Gradle (`compileFlutterBuildDev*` requires `lib/main_dev.dart`; `compileFlutterBuildProd*` requires `lib/main_prod.dart`), CMake, and Dart startup assertions.
- Restrict `assets/demo_packages/` in `pubspec.yaml` with `flavors: [dev]` so Flutter excludes all demo `.ezp` archives from `prod` bundles.

### 2.3 Demo Seeding and Error Exposure Boundaries

- `PackageService` exposes pure archive import (`importArchiveBytes`, `importFile`, `pickAndImport`) with no demo asset list or asset-bundle coupling.
- `DevDemoSeeder` implements the `DemoSeedPort` interface from `lib/core/config/app_environment.dart` and automatically seeds the 7 demo banks once on first launch of a fresh `dev` installation (`dev_initial_demo_seeded_v1` in `SharedPreferences`), while preserving manual re-seeding buttons in `dev` UI.
- In `prod`, `demoSeeder` is `null`: no auto-seeding runs, `HomeScreen` empty state presents only file import, `DataSettingsScreen` omits the **Sample Data & QA** section, and `StartupFailureScreen` / `AppErrorWidget` hide internal exception text (`exposeErrorDetails == false`).
- `SentryCrashReporter` sets `environment` to `'production'` only when `isProd && kReleaseMode`; `devRelease` and debug builds always report as `'development'`.

---

## 3. Consequences

### Positive

- `dev` and `prod` apps coexist side-by-side on the same device with fully isolated SQLite databases, preferences, package files, and KeyStore/Keychain entries.
- Production artifacts contain zero demo `.ezp` assets, zero `lib/dev/` code, and zero QA UI controls.
- Both flavors can be run in debug mode (`flutter run --flavor dev -t lib/main_dev.dart` and `flutter run --flavor prod -t lib/main_prod.dart`) with full hot reload.

### Negative / Trade-offs

- Invoking `flutter run` or `flutter build` without `--flavor` and `-t` is rejected by design; developers use `.vscode/launch.json` or explicit CLI flags.
- CI and release workflows must specify `--flavor` and `-t` and resolve flavor-qualified Gradle output paths (`build/app/outputs/bundle/prodRelease/app-prod-release.aab`).

---

## 4. Alternatives Considered

- **Bind `dev` to `debug` and `prod` to `release` build types.** Rejected: prevents hot-reload testing of the pure `prod` onboarding experience and prevents building AOT `devRelease` test APKs.
- **Keep a single `lib/main.dart` with runtime flags only.** Rejected: does not provide import-graph isolation for `prod` and risks accidental flag drift between App ID and UI behavior.

---

## 5. Related

- [ADR-0009: Release Engineering, Crash Reporting, and Distribution](0009-release-engineering-and-crash-reporting.md)
- [Local Development Guide](../dev/guides/local-dev.md)
- [Build & Release Engineering Guide](../dev/guides/build-and-release.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
