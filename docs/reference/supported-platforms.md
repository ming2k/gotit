# Supported Platforms

This reference defines what "supported" means for **GotIt**: which platforms have
a verified runtime, how each platform stores data, and what is intentionally not
covered.

---

## 1. Support Tiers

| Tier | Platform | Verification |
| :--- | :--- | :--- |
| 1 | Android (API 34+) | Debug/release builds in CI; manual device sign-off |
| 1 | iOS 15+ | Release compile check in CI; manual device sign-off |
| 2 | Linux x86_64 (Wayland and X11) | Debug/release builds, runtime integration test under Xvfb, manual Wayland sign-off |
| — | Web, Windows, macOS | Not supported; no runners or CI jobs |

A platform is Tier 1/2 only if a CI job executes it. Compilation alone does not
constitute support.

---

## 2. Linux Requirements

### 2.1 Build Toolchain

```bash
# Required once per Flutter installation
flutter config --enable-linux-desktop

sudo apt install libgtk-3-dev liblzma-dev libsecret-1-dev \
                 clang cmake ninja-build pkg-config
```

### 2.2 Runtime Dependencies

- GTK 3
- A Secret Service provider for AI credentials (`gnome-keyring`, KWallet, or an
  equivalent implementation of `org.freedesktop.secrets`)
- GStreamer 1.0 with base/good plugins for feedback audio
- A desktop portal or native GTK dialog implementation (provided by
  `file_selector_linux`; no `zenity` binary is required)

If the keyring is unavailable, startup offers an explicit **Continue without AI**
path. Credentials are never written to preferences or plain files.

---

## 3. Running and Building

```bash
flutter pub get

# Development flavor (com.hihusky.gotit.dev, seeds 7 demo banks once)
flutter run -d linux --flavor dev -t lib/main_dev.dart

# Production flavor in debug mode (com.hihusky.gotit, clean UI)
flutter run -d linux --flavor prod -t lib/main_prod.dart

# Release bundle
flutter build linux --release --flavor prod -t lib/main_prod.dart
```

`--flavor` and `-t` are mandatory. `linux/CMakeLists.txt` fails configuration when
`FLUTTER_APP_FLAVOR` is unset, and the Dart entrypoints reject a mismatched flavor.

---

## 4. Data Locations

| Platform | Database | Packages | Diagnostics |
| :--- | :--- | :--- | :--- |
| Android / iOS | sqflite databases directory | `Documents/packages/` | application support `diagnostics/` |
| Linux | `~/.local/share/<application-id>/db/quiz.db` | `~/.local/share/<application-id>/packages/` | `~/.local/share/<application-id>/diagnostics/crash.log` |

`<application-id>` is resolved from the running `GApplication`:

- `com.hihusky.gotit`
- `com.hihusky.gotit.dev`

The two flavors therefore never share data on the same desktop account.

Backups and diagnostics are written through the file dialog selected by the user
on desktop, and shared through the OS share sheet on mobile.

---

## 5. Capability Matrix

| Behavior | Android / iOS | Linux desktop |
| :--- | :--- | :--- |
| Haptic feedback toggle | Available | Hidden |
| Share sheet for backups | Available | Replaced by Save As dialog |
| Native file picker | Platform picker | GTK file chooser |
| Edge-to-edge system UI | Applied | Not applied |
| Keyboard shortcuts in practice | Not applicable | Left/Right, Space, Escape |
| Window minimum size | Not applicable | 900×600 (default 1280×800) |
| Secure storage startup probe | Not run | Run before first frame |

---

## 6. Known Limitations

- Window size and position are not persisted across launches.
- Linux desktop keyboard shortcuts do not yet include choice selection or a
  shortcut discovery sheet.
- Distribution is a portable tarball. Flatpak/AppImage packaging is not provided
  yet, so users manage runtime dependencies themselves.
- Wayland fractional scaling and CJK IME behavior require per-desktop manual
  verification; see the [Manual Testing Guide](../dev/manual-testing.md).
- Linux ARM64 binaries are not built or tested by CI.

---

## 7. Related Documents

- [ADR-0014: Multi-Platform Runtime and Desktop Support](../adr/0014-multi-platform-runtime-and-desktop-support.md)
- [Build & Release Guide](../dev/build-and-release.md)
- [Development & Debugging Guide](../dev/development-and-debugging.md)
- [Manual Testing Guide](../dev/manual-testing.md)
