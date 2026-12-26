# ADR-0014: Multi-Platform Runtime, Desktop Data Policy, and Platform Capabilities

- **Status**: Superseded by [ADR-0015](0015-remove-linux-desktop-target.md)
- **Date**: 2026-11-20
- **Deciders**: Engineering Team

---

## 1. Context

The repository shipped a `linux/` runner and CI compiled it for both flavors, but the
application could not actually run on Linux:

1. `sqflite` supports only Android, iOS, and macOS. `AppDatabase` called
   `getDatabasesPath()` through the sqflite plugin, which throws
   `MissingPluginException` on Linux before the first screen renders.
2. `AppDatabase` was a mutable process-wide singleton configured by
   `setMockInstance` in tests, so the database factory and path were implicit
   rather than selected at a composition root.
3. `PackageService` stored package assets in `getApplicationDocumentsDirectory()`
   (a user-visible folder) and opened files through `file_picker`, which on Linux
   shells out to `zenity`/`kdialog`.
4. README prerequisites mentioned "Desktop", while the runtime had never been
   exercised. CI compiled the Linux target, so the defect was invisible.
5. Screens created repositories in field initializers, which made explicit
   dependency injection impossible without touching every screen.

Keeping a compile-only desktop target is worse than not having one: it advertises
support that does not exist and forces maintenance of untested platform code.

---

## 2. Decision

### 2.1 Explicit Platform Tiers

- **Tier 1 — Android / iOS**: release targets; mobile layout, haptics, share
  sheet, KeyStore/Keychain.
- **Tier 2 — Linux x86_64 desktop**: build, run, test, and distribute. Native GTK3
  window under both Wayland and X11. Portable release tarball.
- **Not supported**: web, Windows, macOS. No runners are committed for them; adding
  one requires the same runtime gate described in 2.8.

Every claim of support must be backed by a job that runs the app, not only a job
that compiles it.

### 2.2 Single Platform Composition Root

`lib/platform/app_services.dart` owns platform selection:

```dart
// The only place in lib/ allowed to branch on the operating system.
final isDesktop = Platform.isLinux || Platform.isWindows || Platform.isMacOS;

if (isDesktop) {
  sqfliteFfiInit();
  factory = databaseFactoryFfi;
  paths = const DesktopAppPaths();
  capabilities = AppCapabilities.desktop;
} else {
  factory = databaseFactory;
  paths = const MobileAppPaths();
  capabilities = AppCapabilities.mobile;
}
```

`AppServices` carries the resolved `AppPaths`, `DatabaseFactory`, `SecretStore`,
`FileDialogPort`, `AppCapabilities`, and the single `AppDatabase` instance. It is
provided once through `MultiProvider`; domain, data, and UI code receive ports and
never inspect `Platform.is*`.

### 2.3 Path Policy per Platform

`AppPaths` is the only authority for filesystem locations.

| Location | Android / iOS | Linux desktop |
| :--- | :--- | :--- |
| Database | `getDatabasesPath()/quiz.db` (unchanged) | `~/.local/share/<application-id>/db/quiz.db` |
| Package assets | `Documents/packages/` (unchanged) | `~/.local/share/<application-id>/packages/` |
| Import/restore staging | `getTemporaryDirectory()` | `getTemporaryDirectory()` |
| Diagnostics | `<support>/diagnostics/` | `~/.local/share/<application-id>/diagnostics/` |

Mobile paths are deliberately unchanged so existing installations need no data
migration. Desktop keeps all mutable state under one XDG data directory.

Because the GTK runner registers a distinct `GApplication` id per flavor
(`com.hihusky.gotit` / `com.hihusky.gotit.dev`), `path_provider_linux` resolves a
distinct support directory per flavor. `dev` and `prod` desktop installs therefore
never share a database, package cache, or diagnostics log.

### 2.4 Injected Database Factory

`AppDatabase` is a normal object:

```dart
AppDatabase(factory: factory, path: await paths.databaseFile());
AppDatabase.attach(db); // tests and tooling only
```

- `AppDatabase` creates the database parent directory before opening.
- Repositories take the instance as a required constructor argument.
- Screens that previously created repositories in field initializers now read
  `AppDatabase`/`AppPaths` in `initState`.
- Backup restore closes and reopens the injected instance; application code no
  longer mutates the process-wide `databaseFactory`.
- Tests wrap their own connection with `AppDatabase.attach`; the public API no
  longer exposes a settable singleton.

WAL (`PRAGMA journal_mode = WAL`) and foreign-key enforcement are asserted on a
desktop factory in `test/unit/platform_bootstrap_test.dart`, because a build-only check
cannot catch connection-level regressions.

### 2.5 Capability Model

`AppCapabilities` replaces OS checks in widgets:

| Capability | Mobile | Desktop |
| :--- | :--- | :--- |
| `haptics` | yes | no |
| `shareSheet` | yes | no |
| `saveFileDialog` | no | yes |
| `desktopWindow` | no | yes |
| `systemChrome` | yes | no |
| `probeSecureStorage` | no | yes |

- `SystemChrome.setEnabledSystemUIMode` runs only when `systemChrome` is set.
- The haptic toggle is omitted from Practice & Feedback when `haptics` is false.
- Backup, diagnostics, and package import use `FileDialogPort`: `file_selector`
  native dialogs on desktop, `file_picker` on mobile. Desktop exports use "Save
  as"; mobile keeps the share sheet. No shell-out to `zenity` is required.
- `PracticeScreen` installs desktop shortcuts only when `desktopWindow` is set:
  Left/Right navigate, Space reveals a flashcard, Escape leaves the session.
  Fill-in-the-blank and cloze keep native caret behavior.

### 2.6 Fail-Closed Credentials

`SecretStore` gains `verify()`. On desktop the composition root probes
write/read/delete of a canary key before the first frame. A missing or locked
Secret Service surfaces the existing retry screen with the explicit
"continue without AI" option. No plaintext or file-backed fallback is permitted.

### 2.7 Window Contract

The GTK runner opens at 1280×800 with a 900×600 minimum. The runner keeps the
upstream Wayland-aware header-bar branch: X11 only adjusts the title bar when the
window manager is not GNOME Shell; Wayland always uses the header bar.

### 2.8 Runtime Gate in CI

`linux-runtime-smoke` runs `integration_test/platform_boot_test.dart -d linux`
under `xvfb-run`. The test resolves the real composition root, opens an on-disk
database with the selected factory, and asserts WAL mode. A compile-only failure
mode can no longer reach a release.

The release workflow packages `build/linux/x64/release/bundle` as
`gotit-linux-x64.tar.gz` with a SHA-256 checksum.

---

## 3. Consequences

### Positive

- Linux is a supported runtime: data lands in XDG paths, SQLite works, imports and
  backups use native dialogs, and the same database guarantees apply.
- `dev` and `prod` desktop installs are isolated by `GApplication` id.
- No process-wide database factory or mutable singleton; every dependency is
  explicit at the composition root.
- Platform-specific UI is driven by capabilities, so adding a platform does not
  require editing feature code.

### Negative / Trade-offs

- Desktop packaging is currently a portable tarball, not Flatpak/AppImage. Users
  must install GTK3, GStreamer runtime plugins, and a Secret Service provider.
- Window geometry is not persisted across launches yet; the runner enforces the
  default and minimum size only.
- Desktop keyboard shortcuts cover navigation and flashcards, not choice-key
  selection or a discoverable shortcut sheet.
- Linux support is x86_64 only; ARM64 builds are produced by Flutter but not
  verified by CI.

---

## 4. Alternatives Considered

1. **Add `sqfliteFfiInit()` inside `bootstrap` and ship.** Rejected: the FFI path
   defaults to a working-directory-relative database, paths stay split across
   `Documents` and the CWD, and the singleton/global factory problems remain.
2. **Keep the compile-only Linux target.** Rejected: it advertises unsupported
   behavior, as demonstrated by the current defect.
3. **Remove `linux/` and declare mobile-only.** A legitimate option, but it
   discards the existing flavor/CI investment and contradicts the product's
   cross-platform requirement.
4. **Use `file_picker` on desktop.** Rejected: it depends on an external
   `zenity`/`kdialog` binary and has no save-as contract.

---

## 5. References

- [Supported Platforms Reference](../reference/supported-platforms.md)
- [ADR-0012: Environment Flavors and Pure Production Builds](0012-environment-flavors-and-pure-production.md)
- [Build & Release Guide](../dev/guides/build-and-release.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
