# Supported Platforms

This reference defines what "supported" means for **GotIt**: which platforms have
a verified runtime, how each platform stores data, and what is intentionally not
covered.

---

## 1. Support Tiers

| Tier | Platform | Verification |
| :--- | :--- | :--- |
| 1 | Android (minimum API 26) | CI builds and API 34 emulator tests, plus manual device sign-off |
| 1 | iOS 15+ | Release compile check in CI; manual device sign-off |
| — | Web, Windows, macOS, Linux | Not supported; no platform runners or CI jobs |

Tier 1 requires CI build coverage and manual device sign-off. The repository ships no `linux/`, `windows/`, or `macos/`
runner; desktop support was withdrawn in
[ADR-0015](../adr/0015-remove-linux-desktop-target.md).

---

## 2. Mobile Requirements

### 2.1 Build Toolchain

- **Android**: Android SDK Platform matching `flutter.compileSdkVersion` (36 on Flutter 3.50.1), JDK 17+, and Flutter 3.50+.
- **iOS**: macOS with Xcode and CocoaPods for plugin dependencies.

### 2.2 Runtime Dependencies

- Android Keystore (API 23+) or the iOS Keychain for AI credentials, provided by
  `flutter_secure_storage` through `SecretStore`.
- The platform share sheet for backup, restore, and diagnostics export.
- No external binary (for example `zenity`) is required to pick or save files.

If secure storage is unavailable, startup surfaces a retry screen with an explicit
**Continue without AI** path. Credentials are never written to preferences or
plain files.

---

## 3. Running and Building

```bash
flutter pub get

# Development flavor (com.hihusky.gotit.dev, seeds 7 demo banks once)
flutter run --flavor dev -t lib/main_dev.dart

# Production flavor in debug mode (com.hihusky.gotit, clean UI)
flutter run --flavor prod -t lib/main_prod.dart

# Release artifacts
flutter build appbundle --release --flavor prod -t lib/main_prod.dart
flutter build ios --release --flavor prod -t lib/main_prod.dart --no-codesign
```

`--flavor` and `-t` are mandatory: there is no default `lib/main.dart`, and each
Dart entrypoint rejects a mismatched flavor.

---

## 4. Data Locations

| Platform | Database | Packages | Diagnostics |
| :--- | :--- | :--- | :--- |
| Android / iOS | sqflite databases directory | `Documents/packages/` | application support `diagnostics/` |

`dev` and `prod` installs use separate application IDs, so the two flavors never
share a database, package cache, or diagnostics log.

Backups and diagnostics are written to a temporary file and shared through the OS
share sheet.

---

## 5. Capability Matrix

`AppCapabilities` in `lib/platform/app_capabilities.dart` is the single source of
truth for what the current platform can do. Feature code reads capabilities, never
the operating system.

| Behavior | Android / iOS |
| :--- | :--- |
| Practice haptics | Off, Gentle, Standard |
| Share sheet for backups | Available |
| Native file picker | Platform picker |
| Edge-to-edge system UI | Applied |
| Secure storage startup probe | Not run |

Desktop-only capabilities (`desktopWindow`, `saveFileDialog`,
`probeSecureStorage`) stay defined in the composition root for a future desktop
target, but no supported build selects them.

---

## 6. Known Limitations

- Desktop builds are not produced, tested, or distributed; there is no offline
  desktop packaging path.
- `integration_test/` runs only on a device, simulator, or emulator. The
  nightly **Integration** workflow covers Android (API 34 emulator); iOS is
  verified manually per the [Manual Testing Guide](../dev/manual-testing.md).
- Window chrome, resizing, and keyboard-shortcut behavior are outside the verified
  surface.

---

## 7. Related Documents

- [ADR-0015: Removal of the Linux Desktop Target](../adr/0015-remove-linux-desktop-target.md)
- [ADR-0014: Multi-Platform Runtime and Desktop Support](../adr/0014-multi-platform-runtime-and-desktop-support.md) (superseded)
- [Build & Release Guide](../dev/build-and-release.md)
- [Local Development Guide](../dev/local-dev.md)
- [Manual Testing Guide](../dev/manual-testing.md)
