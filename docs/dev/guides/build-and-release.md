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
| **Diagnostics** | Local by default. An explicit `SENTRY_DSN` enables Sentry for development. | Local logs only, even with a build-time `SENTRY_DSN`. |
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

- Match CI with Flutter 3.50.1 and install JDK 17 or later. Check the active Java installation with `flutter doctor -v`.
- For local release verification, install Android SDK Platform 36, Build Tools 35 or later and the Android SDK Command-line Tools. The scripts use Bash, Python 3, `sha256sum`, `jarsigner` and `keytool`.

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

On the signing machine, configure the **existing** production keystore
in `android/key.properties` using `android/key.properties.example` as the
template. Keep both the key and its configuration out of version control.
The certificate must match the fingerprint in `tool/android-release.sha256`
so installed copies can receive updates.

Commit the candidate changes first. From a clean checkout at the intended
`HEAD`, run the [local preparation script](../../../tool/prepare_release.sh).

```bash
tool/prepare_release.sh
```

The script runs the [release gate](#release-gate), embeds the commit in
the production manifest, then builds, signs and verifies an obfuscated APK
and Android App Bundle (AAB). It rejects a dirty tree and checks again that
the tree is clean and `HEAD` is unchanged after both builds. It publishes
nothing. Use only the directory printed after a successful run.

For candidate `1.4.0+14`, each run creates a fresh
`build/releases/v1.4.0-<short-sha>.<random>/` directory.

| Path in the candidate directory | Purpose |
| :--- | :--- |
| `commit.txt` | Full 40-character commit SHA for the release draft and tag. |
| `github/gotit-v1.4.0.apk` | Signed APK for device checks and direct installation. |
| `github/gotit-v1.4.0.apk.sha256` | Checksum of that exact APK. |
| `private/gotit-v1.4.0.aab` | Signed Google Play bundle with debugging metadata. Its checksum and verification log also stay local. |
| `private/apk-symbols/` and `private/appbundle-symbols/` | Per-build Dart symbols, obfuscation map and R8 mapping. |

Move the candidate directory to secure storage on the signing machine
before `flutter clean` removes `build/`. This repository is public. GitHub
Actions needs no Android signing secrets and never uploads the debugging files.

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

### Verify the candidate without publishing

Push the candidate commit to `main`. [CI](../../../.github/workflows/ci.yml)
runs on every push to `main` and on pull requests. It checks the app and
`ezp` package, generated schema and demo archives, shell scripts, a 50%
line-coverage floor and both Android debug flavors.

Use the GitHub CLI to start a separate [Release](../../../.github/workflows/release.yml)
run for the same commit on `main`.

```bash
gh workflow run release.yml --ref main -R ming2k/gotit
```

Check that both runs used the intended SHA. The manual run checks the
source and release tooling on Linux and compiles unsigned `prod` iOS on
macOS. It skips publication. **Stop here for candidate verification.**
The `1.4.0+14` candidate needs no draft or tag at this stage.

### Publish an approved GitHub release

Complete the [device sign-off](manual-testing.md#6-release-sign-off-checklist)
on Android and iOS first. Use the [locally prepared APK](#production-apk--app-bundle-prod)
for Android. Confirm that `origin` points to `ming2k/gotit` and that the
commit in `commit.txt` matches the approved commit on GitHub.

1. Create the draft **before pushing the tag**. Set `candidate` to the
   directory you retained from `tool/prepare_release.sh`. Target the full SHA
   and name both attachments explicitly.

   ```bash
   candidate='build/releases/v1.4.0-<short-sha>.<random>'
   sha="$(cat "$candidate/commit.txt")" &&
     (cd "$candidate/github" && sha256sum -c gotit-v1.4.0.apk.sha256) &&
     gh release create v1.4.0 --draft --target "$sha" -R ming2k/gotit \
       --title "GotIt 1.4.0" --generate-notes \
       "$candidate/github/gotit-v1.4.0.apk" \
       "$candidate/github/gotit-v1.4.0.apk.sha256"
   ```

2. Review the draft notes, target SHA and two uploaded files. Leave the
   release in draft status with the prerelease option off. When ready to
   publish, use the same shell to create an annotated tag at that commit
   and push just the tag.

   ```bash
   git tag -a v1.4.0 "$sha" -m "GotIt 1.4.0" &&
     git push origin refs/tags/v1.4.0
   ```

3. Watch the Release run for the new tag. Source checks and the unsigned
   iOS compile must both pass before the only job with write access can
   [verify and publish](../../../tool/publish_release.sh) the existing draft.
   It checks the exact tag, commit, draft and attachment list, verifies the
   downloads against GitHub's digests and compares the APK checksum. The
   [APK verifier](../../../tool/verify_release_apk.sh) checks the signing
   certificate, alignment, production package, version, source SHA and
   contents. The job rechecks the tag and draft before making it public.

If verification fails, keep the draft unpublished and inspect the failing
check. A manual workflow run cannot publish a draft.

### Store submissions

Submit the private AAB to Google Play separately. For the App Store,
prepare a [signed iOS archive](#4-ios-builds) on macOS. Publishing the
GitHub release leaves both store submissions and their settings unchanged.

### Store availability

For the initial Google Play and App Store releases, select all countries and
regions each store makes available for GotIt. The launch plan adds no regional
exclusions. Check the selection in both store consoles before submission.

### Target audience and age ratings

GotIt is designed for adults and teenagers aged 13 and older preparing for
exams or studying independently. This describes the intended audience.
Complete the content rating questionnaires separately for each store.

- **Google Play.** Select **13–15**, **16–17** and **18 and over** in
  [Target audience and content](https://support.google.com/googleplay/android-developer/answer/9867159?hl=en).
  Review the rules for younger users in each launch region, including how
  the optional AI service handles their data.
- **App Store.** Complete the
  [age rating questionnaire](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/)
  using the features in the shipping build. Review the calculated global
  and regional ratings before submission. Leave **Made for Kids** off.

### First release pricing

GotIt is free to download and use on both stores. The first release contains
no ads, in-app purchases or subscriptions. Before submission, verify the free
price in both consoles, check the ads declaration in Google Play and confirm
that neither listing offers paid products.

All practice and test features work without AI Tutor. If the store description
mentions AI Tutor, explain that users supply their own API key and that their
chosen provider may charge them for API usage.

### Store licenses

- **App Store.** The first release uses
  [Apple’s standard end-user license agreement](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/).
  In App Store Connect, open **App Information → License Agreement** and
  verify that no country or region has a custom agreement.
- **Google Play.** The first Android release relies on the license in
  section 5.3 of the
  [Google Play Developer Distribution Agreement](https://play.google/developer-distribution-agreement.html).
  Ship the app without a separate end-user license agreement.

Keep the [optional terms draft](../../legal/terms-of-service.md) out of both
store submissions. It has no effective date.

### Privacy policy

The [bilingual privacy page](../../../site/privacy/index.html) remains a local
draft. The developer plans to publish it under their own domain later.
The exact URL and deployment date are still open. The policy takes effect
on the first public release in either store.

1. Update the [English](../../legal/privacy-policy.md) and
   [Simplified Chinese](../../legal/privacy-policy.zh-CN.md) sources together.
   Keep the numbered sections in the same order so shared links keep working.
   After review against the production build, remove the draft notice from
   both sources.
2. Run `dart run tool/build_privacy_page.dart` from the project root. The
   generator replaces the articles between the markers in the HTML file.
   Run `flutter test test/unit/privacy_page_test.dart` to check the result.
3. Open `site/privacy/index.html` in a browser. Chinese browser locales get
   Simplified Chinese. Other locales get English. The language links use
   `?lang=zh` and `?lang=en` and retain the current section. With scripting
   disabled, the page shows both languages.
4. When ready to deploy, confirm the domain and path, then publish the
   approved HTML file there. Add the public URL without a language or
   section suffix to both store listings and **Settings → Privacy & Data**.
   Check the links while signed out.

### Release Gate

Local preparation and the Release workflow both run the full gate. To
check the source separately before tagging, run it from a clean checkout.

```bash
tool/check_release_readiness.sh --tag v1.4.0          # full gate
tool/check_release_readiness.sh --metadata-only       # quick version/changelog check
```

| Check | Failure means |
| :--- | :--- |
| Clean working tree | Commit the candidate changes before preparing the build. |
| `pubspec.yaml` is `MAJOR.MINOR.PATCH+BUILD` | The store version code cannot be derived |
| Release workflow tag equals `vMAJOR.MINOR.PATCH` | The tag must match the version without its build suffix. |
| `CHANGELOG.md` has `## [MAJOR.MINOR.PATCH] - YYYY-MM-DD` | The release is undocumented |
| `BUILD` exceeds the previous tag's build | Google Play and App Store reject non-increasing version codes |
| `packages/ezp` version is consistent | The CLI reports a different version than its package |
| Generated localizations, schema, and demo archives are current | Generated sources were edited by hand or not regenerated |
| Format, analyze, `ezp` tests, `flutter test` | Quality bar from ADR-0009 |

Use `tool/build_demo_packages.sh` to refresh the demo banks. It pins the
build to UTC because the ZIP encoder writes local time into the archive
headers. The CI check compares the entire archive byte for byte.

### Rolling out schema 6

1. Keep a signed copy of the previous build and a verified pre-upgrade backup of a representative test library. Use the [upgrade and restore checks](manual-testing.md#5-backup-restore--upgrade-scenarios) on both mobile platforms. Record device, OS, build identifiers and results.
2. Upgrade schema 4 and 5 libraries in place. Include a schema 5 bank with a reset question and check the answer timeline and mistake count. Restart, resume a round, load images and restore an older backup. Exercise a second launch after restoring a text-only bank. Include an interrupted upgrade and a low-storage retry on disposable test data.
3. Roll out in stages. If users report lost records, missing assets or startup failures, pause distribution and preserve the affected app data. Ask for the build, free space, last action and redacted diagnostics. Do not ask learners to uninstall, clear storage or send private backups.
4. For a library already upgraded to schema 6, ship a fix that can open schema 6 with the original application identifier, signing identity and a higher build number. The schema 5 app cannot open the new database or backups. Verify the fix against both pre-upgrade and upgraded libraries before resuming distribution.

### Reading Obfuscated Stack Traces

Match the distribution channel, build number and device architecture to
the retained candidate. For a trace from the GitHub APK on Android arm64,
set `candidate` to that build's directory and run locally.

```bash
flutter symbolize -i stack_trace.txt \
  -d "$candidate/private/apk-symbols/app.android-arm64.symbols"
```

For a Google Play installation use `private/appbundle-symbols/`. Each
directory holds its own `obfuscation.map.json` and `r8-mapping.txt`.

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
