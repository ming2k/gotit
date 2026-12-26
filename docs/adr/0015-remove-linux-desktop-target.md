# ADR-0015: Removal of the Linux Desktop Target

- **Status**: Accepted
- **Date**: 2026-11-30
- **Deciders**: Engineering Team
- **Supersedes**: [ADR-0014](0014-multi-platform-runtime-and-desktop-support.md)

---

## 1. Context

ADR-0014 promoted Linux x86_64 to a Tier 2 platform and backed that claim with a
GTK runner, two CI jobs (`linux-smoke`, `linux-runtime-smoke`), an Xvfb runtime
integration test, and a checksummed `gotit-linux-x64.tar.gz` release artifact.

GotIt now ships Android and iOS only. Keeping the Linux target means maintaining a
native runner, a desktop toolchain in CI, a release artifact, and a Linux-specific
manual testing suite for a platform outside the product scope. Every one of those
surfaces claims support that the team no longer verifies, which is the exact
failure mode ADR-0014 was written to prevent.

---

## 2. Decision

### 2.1 Delete the Native Runner

`linux/` is deleted in full: `CMakeLists.txt`, the runner sources
(`main.cc`, `my_application.cc`, `my_application.h`), and the generated Flutter
integration (`flutter/CMakeLists.txt`, `generated_plugin_registrant.*`,
`generated_plugins.cmake`). The `linux` entry is removed from `.metadata` and
`linux/**` from the analyzer exclusions in `analysis_options.yaml`.

### 2.2 Remove Linux Build and Release Automation

- `.github/workflows/ci.yml` no longer defines `linux-smoke` or
  `linux-runtime-smoke`.
- `.github/workflows/release.yml` no longer defines the `linux` job, so tagged
  releases publish no desktop tarball.

### 2.3 Supported Tiers

| Tier | Platform | Verification |
| :--- | :--- | :--- |
| 1 | Android (API 34+) | Debug/release builds in CI; manual device sign-off |
| 1 | iOS 15+ | Release compile check in CI; manual device sign-off |
| — | Web, Windows, macOS, Linux | No runner, no CI job, no release artifact |

### 2.4 Keep the Platform-Agnostic Composition Root

`lib/platform/` is not Linux-specific and is deliberately retained:

- `createAppServices()` remains the single OS branch and still selects
  `sqfliteFfiInit()` plus `DesktopAppPaths` on Windows and macOS.
- `AppCapabilities.desktop`, `DesktopAppPaths`, and the `file_selector` branch of
  `PlatformFileDialog` stay available for a future desktop target. Linux is no
  longer part of that branch: `Platform.isLinux` is gone from the composition
  root and the integration test.
- `test/unit/platform_bootstrap_test.dart` keeps asserting WAL mode, foreign keys, and
  the single-root path policy against `databaseFactoryFfi`.

No supported build selects those branches, but removing them would ripple through
`bootstrap.dart`, `PracticeScreen`, and the data settings screen without changing
mobile behavior.

### 2.5 Documentation Follows the Code

The Supported Platforms reference, Build & Release guide, Manual Testing guide,
README, and CHANGELOG describe mobile targets only. Linux verification steps
(Section 6 of the manual testing guide) are deleted rather than marked optional, so
no checklist item can be signed off for a platform that is not built.

---

## 3. Consequences

### Positive

- CI no longer installs GTK3, Xvfb, and the rest of the desktop toolchain, and the
  release workflow publishes only Android and iOS artifacts.
- Documentation, CI, and the repository tree agree: three supported targets become
  two.
- No packaging or desktop runtime dependency burden remains for users.

### Negative / Trade-offs

- Reintroducing desktop support means restoring a runner and a job that actually
  runs the app, per ADR-0014 section 2.8; a compile-only target remains
  unacceptable.
- The `linux/` GTK window contract (1280×800 default, 900×600 minimum, header-bar
  behavior) is historical only; it must be rebuilt from ADR-0014 if a desktop
  target returns.
- `integration_test/platform_boot_test.dart` is no longer executed by CI; it runs
  only when a developer targets a connected device.

---

## 4. Alternatives Considered

1. **Keep compiling the Linux target without shipping it.** Rejected: it was the
   original defect ADR-0014 fixed, and it spends CI minutes on an artifact nobody
   consumes.
2. **Keep `linux/` and only stop documenting it.** Rejected: the runner, CI jobs,
   and release tarball still advertise support, and the documentation would
   contradict the workflow files.
3. **Also delete `DesktopAppPaths`, `AppCapabilities.desktop`, and the FFI path
   policy.** Rejected: they are operating-system-agnostic (Windows and macOS),
   covered by tests, and independent of the removed GTK runner.

---

## 5. References

- [ADR-0014: Multi-Platform Runtime, Desktop Data Policy, and Platform Capabilities](0014-multi-platform-runtime-and-desktop-support.md) (superseded)
- [Supported Platforms Reference](../reference/supported-platforms.md)
- [Build & Release Guide](../dev/guides/build-and-release.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
