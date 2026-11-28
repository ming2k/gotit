# Build & Release Engineering Guide

This guide documents how to run, build, sign, verify, and troubleshoot **GotIt** across its isolated **`dev`** and **`prod`** flavors on Android, iOS, and Linux.

---

## 1. Flavor & Environment Matrix

GotIt enforces strict separation between development and production at the native identifier, Dart entrypoint, asset bundle, UI, and crash-reporting boundaries (see [ADR-0012](../adr/0012-environment-flavors-and-pure-production.md)):

| Dimension | `dev` Flavor | `prod` Flavor |
| :--- | :--- | :--- |
| **Android `applicationId`** | `com.hihusky.gotit.dev` | `com.hihusky.gotit` |
| **iOS Bundle Identifier** | `com.hihusky.gotit.dev` | `com.hihusky.gotit` |
| **Linux `APPLICATION_ID`** | `com.hihusky.gotit.dev` | `com.hihusky.gotit` |
| **Launcher / App Title** | `GotIt Dev` | `GotIt` |
| **Android `versionName`** | `<version>-dev` | `<version>` |
| **Android Adaptive Icon** | Amber (`#D97706`) | Teal (`#0F766E`) |
| **Dart Entrypoint (`-t`)** | `lib/main_dev.dart` | `lib/main_prod.dart` |
| **Demo Assets (`assets/demo_packages/`)** | Bundled & auto-seeded on fresh install | **Excluded** from bundle & code |
| **Sample Data & QA UI** | Visible (Library empty state & Data Settings) | **Removed** |
| **Startup Error Details** | Shown (`exposeErrorDetails = true`) | Hidden (`exposeErrorDetails = false`) |
| **Sentry `environment`** | `development` (always) | `production` (release builds only) |
| **Android Release Signing** | Debug certificate (`debug`) | Private keystore via `android/key.properties` (fail-closed) |

---

## 2. Running Locally

Always specify both `--flavor` and `-t`. There is no default `lib/main.dart` or `default-flavor`:

```bash
# Development build with hot reload (auto-seeds 7 demo banks on clean install)
flutter run --flavor dev -t lib/main_dev.dart

# Production UI in debug mode with hot reload (isolated clean sandbox)
flutter run --flavor prod -t lib/main_prod.dart
```

In VS Code, select **GotIt Dev (Debug)**, **GotIt Dev (Release)**, **GotIt Prod (Debug)**, or **GotIt Prod (Release)** from `.vscode/launch.json`.

---

## 3. Android Builds & Release Signing

### Prerequisites

- **Flutter SDK**: 3.50+ (project targets Gradle `9.5.0`, AGP `9.3.1`, Kotlin Gradle Plugin `2.4.20`).
- **Java**: JDK 17+ (`JAVA_HOME` / `.mise.toml` uses Java 21).

### Development APKs (`dev`)

`devDebug` and `devRelease` both sign with the Android debug certificate so they can replace each other on test devices without signature conflicts and do not require `android/key.properties`:

```bash
# Debug APK
flutter build apk --debug --flavor dev -t lib/main_dev.dart

# AOT Release APK (for standalone device testing with demo data)
flutter build apk --release --flavor dev -t lib/main_dev.dart
```

Outputs:
- `build/app/outputs/flutter-apk/app-dev-debug.apk`
- `build/app/outputs/flutter-apk/app-dev-release.apk`

### Production APK & App Bundle (`prod`)

Production release packaging (`prodRelease`) is fail-closed: Gradle aborts if `android/key.properties` is missing.

1. Generate a private release keystore once (git-ignored):

   ```bash
   ./tool/generate_keystore.sh
   ```

   Or copy `android/key.properties.example` to `android/key.properties` and populate `storePassword`, `keyPassword`, `keyAlias`, and `storeFile`.

2. Build the signed production artifact (optionally injecting `SENTRY_DSN`):

   ```bash
   # Play Store App Bundle (recommended for distribution)
   flutter build appbundle --release --flavor prod -t lib/main_prod.dart

   # Signed Production APK (for direct device sideloading)
   flutter build apk --release --flavor prod -t lib/main_prod.dart

   # With Sentry crash reporting enabled
   flutter build appbundle --release --flavor prod -t lib/main_prod.dart \
     --dart-define=SENTRY_DSN=https://...
   ```

Outputs:
- `build/app/outputs/bundle/prodRelease/app-prod-release.aab`
- `build/app/outputs/flutter-apk/app-prod-release.apk`

---

## 4. iOS & Linux Builds

### iOS (macOS + Xcode)

`ios/Runner.xcodeproj` defines custom schemes (`dev` and `prod`) mapped to build configurations (`Debug-dev`, `Profile-dev`, `Release-dev`, `Debug-prod`, `Profile-prod`, `Release-prod`) and `ios/Flutter/{Debug,Profile,Release}-{dev,prod}.xcconfig`:

```bash
# Unsigned CI / compile verification for prod
flutter build ios --release --flavor prod -t lib/main_prod.dart --no-codesign

# Signed archive (configure signing team & provisioning profile in Xcode)
flutter build ipa --release --flavor prod -t lib/main_prod.dart
```

### Linux Desktop

`linux/CMakeLists.txt` selects `APPLICATION_ID` and window title from `FLUTTER_APP_FLAVOR` (`dev` or `prod`) and fails configuration if unset:

```bash
# Run with hot reload
flutter run -d linux --flavor dev -t lib/main_dev.dart
flutter run -d linux --flavor prod -t lib/main_prod.dart

# Build
flutter build linux --debug --flavor dev -t lib/main_dev.dart
flutter build linux --release --flavor prod -t lib/main_prod.dart
```

Runtime dependencies: GTK 3, a Secret Service provider (for AI credentials),
GStreamer 1.0 base/good plugins (feedback audio), and a desktop portal or native
GTK dialog backend. Build requires `flutter config --enable-linux-desktop` and
`libgtk-3-dev liblzma-dev libsecret-1-dev clang cmake ninja-build pkg-config`.

The composition root selects `databaseFactoryFfi` and XDG data paths on desktop
(`lib/platform/app_services.dart`); mobile keeps the sqflite plugin and the
historical `Documents/packages` layout. See
[Supported Platforms](../reference/supported-platforms.md).

The release workflow packages `build/linux/x64/release/bundle` as
`gotit-linux-x64.tar.gz` with a SHA-256 checksum. Unpack it anywhere and run
`bundle/gotit`; data is created under `~/.local/share/<application-id>/`.

---

## 5. Fail-Closed Build Guards

The build system actively blocks flavor/entrypoint mix-ups and insecure release artifacts:

| Trigger | Enforcing Layer | Failure Reason |
| :--- | :--- | :--- |
| Running `flutter run` / `flutter build` without `-t` | Flutter CLI | `Target file "lib/main.dart" not found.` |
| Omitting `--flavor` on Android / iOS / Linux | Gradle / Xcode / CMake | Refuses ambiguous flavorless build |
| Passing `-t lib/main_dev.dart` with `--flavor prod` (or vice versa) | `android/app/build.gradle.kts` & Dart startup assertion | Rejects mismatched entrypoint |
| Building `prodRelease` without `android/key.properties` | `android/app/build.gradle.kts` | Refuses debug-signed or unsigned prod release |

---

## 6. Continuous Integration & Tagged Releases

- **CI Pipeline (`.github/workflows/ci.yml`)**: Runs on pushes to `main` and pull requests:
  1. `flutter analyze --fatal-infos`
  2. `flutter test --coverage` with a 50% line-coverage floor
  3. Android debug APK builds for both `dev` and `prod`
  4. Linux desktop debug compiles for both `dev` and `prod`
- **Release Pipeline (`.github/workflows/release.yml`)**: Triggered by tags matching `v*`:
  1. Decodes `ANDROID_KEYSTORE_BASE64` and writes `android/key.properties` from GitHub Secrets
  2. Runs `flutter analyze --fatal-infos` and `flutter test`
  3. Builds `app-prod-release.aab` with `SENTRY_DSN`, generates `app-prod-release.aab.sha256`, and attaches both to the GitHub Release
  4. Runs an unsigned `prod` iOS release compile check on `macOS`

---

## 7. Troubleshooting

- **AGP / Gradle version mismatch after upgrading Flutter**: Ensure `android/gradle/wrapper/gradle-wrapper.properties` (`9.5.0`) and `android/settings.gradle.kts` (`com.android.application` `9.3.1`, `org.jetbrains.kotlin.android` `2.4.20`) align with the active Flutter SDK.
- **Transient TLS `Tag mismatch` / `Illegal packet size` during Gradle artifact downloads on OpenJDK 21**: Stop the existing daemon and retry with TLS 1.2 and AES-CTR intrinsics disabled:

  ```bash
  ./android/gradlew --stop
  GRADLE_OPTS="--enable-native-access=ALL-UNNAMED -Djdk.tls.client.protocols=TLSv1.2 -XX:+UnlockDiagnosticVMOptions -XX:-UseAESCTRIntrinsics" \
    flutter build apk --debug --flavor dev -t lib/main_dev.dart
  ```

---

## 8. Related Documentation

- [Development and Debugging Guide](development-and-debugging.md)
- [Manual Testing & Release Verification](manual-testing.md)
- [ADR-0009: Release Engineering, Crash Reporting, and Distribution](../adr/0009-release-engineering-and-crash-reporting.md)
- [ADR-0012: Environment Flavors and Pure Production Builds](../adr/0012-environment-flavors-and-pure-production.md)
