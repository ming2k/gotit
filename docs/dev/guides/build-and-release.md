# Build & Release Engineering Guide

This guide documents how to run, build, sign, verify, and troubleshoot **GotIt** across its isolated **`dev`** and **`prod`** flavors on Android and iOS.

---

## 1. Flavor & Environment Matrix

GotIt enforces strict separation between development and production at the native identifier, Dart entrypoint, asset bundle, UI, and crash-reporting boundaries (see [ADR-0012](../../adr/0012-environment-flavors-and-pure-production.md)):

| Dimension | `dev` Flavor | `prod` Flavor |
| :--- | :--- | :--- |
| **Android `applicationId`** | `com.hihusky.gotit.dev` | `com.hihusky.gotit` |
| **iOS Bundle Identifier** | `com.hihusky.gotit.dev` | `com.hihusky.gotit` |
| **Launcher / App Title** | `GotIt Dev` | `GotIt` |
| **Android `versionName`** | `<version>-dev` | `<version>` |
| **Android Adaptive Icon** | Amber (`#D97706`) | Brand Blue (`#1B6BF3`) |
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

In VS Code, select **GotIt Dev (Debug)**, **GotIt Dev (Offline AI Stream)**, **GotIt Dev (Real AI)**, **GotIt Dev (Release)**, **GotIt Prod (Debug)**, or **GotIt Prod (Release)** from `.vscode/launch.json`.

---

## 3. Android Builds & Release Signing

### Prerequisites

- **Flutter SDK**: 3.50+ (project targets Gradle `9.5.0`, AGP `9.3.1`, Kotlin Gradle Plugin `2.4.20`).
- **Java**: JDK 17+ for Gradle. Check the active Java installation with `flutter doctor -v`.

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

   # Store-equivalent build: obfuscated, symbols split out, crash reporting on
   flutter build appbundle --release --flavor prod -t lib/main_prod.dart \
     --obfuscate \
     --split-debug-info=build/symbols/android \
     --extra-gen-snapshot-options=--save-obfuscation-map=build/symbols/android/obfuscation.map.json \
     --dart-define=SENTRY_DSN=https://...
   ```

3. When crash reporting is enabled, upload the debug symbols so Sentry can symbolicate obfuscated stack traces:

   ```bash
   SENTRY_AUTH_TOKEN=... SENTRY_ORG=... SENTRY_PROJECT=... \
     tool/upload_symbols.sh build/symbols/android --required
   ```

   `tool/upload_symbols.sh` uploads the `*.symbols` files with `sentry-cli debug-files upload`, using `sentry-cli` from `PATH` or the pinned `@sentry/cli` npm package. Without credentials it skips with a warning; `--required` turns that into a failure (exit `78`).

Outputs:
- `build/app/outputs/bundle/prodRelease/app-prod-release.aab`
- `build/app/outputs/flutter-apk/app-prod-release.apk`

---

## 4. iOS Builds

`ios/Runner.xcodeproj` defines custom schemes (`dev` and `prod`) mapped to build configurations (`Debug-dev`, `Profile-dev`, `Release-dev`, `Debug-prod`, `Profile-prod`, `Release-prod`) and `ios/Flutter/{Debug,Profile,Release}-{dev,prod}.xcconfig`:

```bash
# Unsigned CI / compile verification for prod
flutter build ios --release --flavor prod -t lib/main_prod.dart --no-codesign

# Signed archive (configure signing team & provisioning profile in Xcode)
flutter build ipa --release --flavor prod -t lib/main_prod.dart
```

### Desktop Targets

There is no desktop runner: `linux/`, `windows/`, and `macos/` are absent, and no
CI job builds them. Desktop support was withdrawn in
[ADR-0015](../../adr/0015-remove-linux-desktop-target.md). The platform-agnostic
composition root (`lib/platform/app_services.dart`) keeps its desktop branches, but
no supported build selects them.

---

## 5. Fail-Closed Build Guards

The build system actively blocks flavor/entrypoint mix-ups and insecure release artifacts:

| Trigger | Enforcing Layer | Failure Reason |
| :--- | :--- | :--- |
| Running `flutter run` / `flutter build` without `-t` | Flutter CLI | `Target file "lib/main.dart" not found.` |
| Omitting `--flavor` on Android / iOS | Gradle / Xcode | Refuses ambiguous flavorless build |
| Using a Dart entrypoint for the wrong flavor | `android/app/build.gradle.kts` and the Dart startup assertion | Rejects the build. Dev debug and profile accept `integration_test/*.dart`. Dev debug also accepts the Flutter runner’s generated `build/test/listener_<number>.dart`. |
| Building `prodRelease` without `android/key.properties` | `android/app/build.gradle.kts` | Refuses debug-signed or unsigned prod release |

---

## 6. Continuous Integration & Tagged Releases

- **CI Pipeline (`.github/workflows/ci.yml`)**: Runs on pushes to `main` and pull requests:
  1. `flutter analyze --fatal-infos`
  2. `packages/ezp`: `dart analyze --fatal-infos` and `dart test`
  3. `ezp schema --check` and `tool/build_demo_packages.sh --check` (generated schema and demo archives are current)
  4. `shellcheck tool/*.sh`
  5. `flutter test --coverage` with a 50% line-coverage floor
  6. Android debug APK builds for both `dev` and `prod`
- **Release Pipeline (`.github/workflows/release.yml`)**: Triggered by tags matching `v*`:
  1. Decodes `ANDROID_KEYSTORE_BASE64` and writes `android/key.properties` from GitHub Secrets
  2. Runs the release gate, `tool/check_release_readiness.sh --tag "$GITHUB_REF_NAME"`
  3. Builds an obfuscated `app-prod-release.aab` with `--split-debug-info` and `SENTRY_DSN`
  4. Uploads debug symbols with `tool/upload_symbols.sh` (mandatory when `SENTRY_DSN` is set; needs `SENTRY_AUTH_TOKEN`, `SENTRY_ORG`, `SENTRY_PROJECT`)
  5. Keeps symbols and the obfuscation map as a private 90-day workflow artifact (`android-symbols-<tag>`); they are never attached to the public release
  6. Generates `app-prod-release.aab.sha256` and stores it with the Android bundle in the workflow artifact
  7. Runs the unsigned `prod` iOS release compile on macOS in parallel with Android
  8. Starts `publish` only after both jobs succeed. This job alone has write permission. It downloads the Android artifact, verifies the checksum and attaches the bundle and checksum to the GitHub release.

### Release Gate

Run the gate locally before tagging; CI runs the same script:

```bash
tool/check_release_readiness.sh --tag v1.2.5          # full gate
tool/check_release_readiness.sh --metadata-only       # quick version/changelog check
```

| Check | Failure means |
| :--- | :--- |
| Clean working tree | Uncommitted changes would not be part of the tagged build (`--allow-dirty` overrides) |
| `pubspec.yaml` is `MAJOR.MINOR.PATCH+BUILD` | The store version code cannot be derived |
| Tag equals `vMAJOR.MINOR.PATCH` or `vMAJOR.MINOR.PATCH+BUILD` | The tag and the shipped version disagree |
| `CHANGELOG.md` has `## [MAJOR.MINOR.PATCH] - YYYY-MM-DD` | The release is undocumented |
| `BUILD` exceeds the previous tag's build | Google Play and App Store reject non-increasing version codes |
| `packages/ezp` version is consistent | The CLI reports a different version than its package |
| Generated localizations, schema, and demo archives are current | Generated sources were edited by hand or not regenerated |
| Format, analyze, `ezp` tests, `flutter test` | Quality bar from ADR-0009 |

### Reading Obfuscated Stack Traces

Sentry symbolicates Dart frames with the uploaded `*.symbols` files. Class and method names in exception titles stay obfuscated; deobfuscate a pasted stack trace with the matching artifact:

```bash
flutter symbolize -i stack_trace.txt -d build/symbols/android/app.android-arm64.symbols
```

The obfuscation map (`obfuscation.map.json`) in the same artifact maps obfuscated identifiers back to source names.

---

## 7. Troubleshooting

- If `compileProdReleaseJavaWithJavac` reports a missing `dev.flutter.plugins.integration_test` package, rerun the production build command in [Android Builds & Release Signing](#3-android-builds--release-signing) without `--no-pub`. Flutter regenerates the plugin registration for release mode. Keep `integration_test` in `dev_dependencies`.

- **AGP / Gradle version mismatch after upgrading Flutter**: Ensure `android/gradle/wrapper/gradle-wrapper.properties` (`9.5.0`) and `android/settings.gradle.kts` (`com.android.application` `9.3.1`, `org.jetbrains.kotlin.android` `2.4.20`) align with the active Flutter SDK.
- **Transient TLS `Tag mismatch` / `Illegal packet size` during Gradle artifact downloads on OpenJDK 21**: Stop the existing daemon and retry with TLS 1.2 and AES-CTR intrinsics disabled:

  ```bash
  ./android/gradlew --stop
  GRADLE_OPTS="--enable-native-access=ALL-UNNAMED -Djdk.tls.client.protocols=TLSv1.2 -XX:+UnlockDiagnosticVMOptions -XX:-UseAESCTRIntrinsics" \
    flutter build apk --debug --flavor dev -t lib/main_dev.dart
  ```

---

## 8. Branding Assets

The product logo has exactly one editable source, `assets/branding/app_icon.svg`. Every launcher artifact is rendered from it by `tool/generate_brand_assets.sh`:

| Artifact | Size | Notes |
| :--- | :--- | :--- |
| `assets/branding/app_icon.png` | `1024x1024` | Master raster copy for store listings and design hand-off |
| `android/app/src/main/res/mipmap-*/ic_launcher.png` | `48`–`192` px | Legacy launcher icons, full-bleed artwork |
| `android/app/src/main/res/drawable/ic_launcher_foreground.png` | `432x432` | Adaptive-icon foreground: the SVG background plate is dropped and the artwork is fitted to the 66 dp safe zone, so the declared background colour shows through the launcher mask |
| `ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png` | `20`–`1024` px | Opaque true-colour PNGs; the App Store rejects alpha |

```bash
# Regenerate after editing assets/branding/app_icon.svg
./tool/generate_brand_assets.sh

# Dependencies: rsvg-convert, ImageMagick (magick/convert), python3
```

Two rules keep the output consistent:

1. The adaptive-icon background colour lives in `android/app/src/main/res/values/ic_launcher_background.xml` (prod, `#1B6BF3`) and `android/app/src/dev/res/values/ic_launcher_background.xml` (dev, `#D97706`). The dev tint is the only intended brand deviation and keeps dev installs distinguishable on a launcher.
2. The background must stay a `<rect>` element in the SVG. The generator strips `<rect>` nodes to build the transparent adaptive foreground; artwork paths must not use one.

`assets/branding/` is not declared in `pubspec.yaml`, so the logo is never bundled into the app at runtime.

---

## 9. Related Documentation

- [Local Development Guide](local-dev.md)
- [Manual Testing & Release Verification](manual-testing.md)
- [ADR-0009: Release Engineering, Crash Reporting, and Distribution](../../adr/0009-release-engineering-and-crash-reporting.md)
- [ADR-0012: Environment Flavors and Pure Production Builds](../../adr/0012-environment-flavors-and-pure-production.md)
