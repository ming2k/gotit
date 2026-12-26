# ADR-0009: Release Engineering, Crash Reporting, and Distribution

- **Status**: Accepted
- **Date**: 2026-11-09
- **Deciders**: Engineering Team

---

## 1. Context

The pre-production release build was signed with the Android debug certificate, used the default Flutter application icon, carried the template description, and had no CI, tags, or repeatable release process. Crash handling consisted of whatever the Flutter framework printed to the console.

A debug-signed build cannot be published to Google Play and cannot be updated safely: the debug certificate is public and not controlled as a release identity. Without a crash/error pipeline, production failures are invisible unless a user manually reports them.

---

## 2. Decision

### 2.1 Signing and build identity

- Release builds use a dedicated keystore supplied through `android/key.properties` (local) or environment variables (CI). The file is git-ignored and never committed.
- The Gradle configuration **fails the release build** when release signing material is missing. It never falls back to the debug certificate.
- iOS uses an explicit development team and distribution provisioning profile configured outside the repository; the repository must not contain certificates or profiles.
- The application version follows semantic versioning in `pubspec.yaml`; every release is tagged `vX.Y.Z+N`. Build metadata is injected into backups and crash reports.
- Application identity, icon, splash branding, store listing text, and privacy policy are release artifacts, not template defaults.

### 2.2 Continuous integration

- Every push and pull request runs:
  1. `flutter analyze --fatal-infos`
  2. `flutter test --coverage`
  3. A coverage threshold gate
  4. A debug APK build on Linux
- Releases are built by a separate workflow with protected signing secrets and produce an Android App Bundle (`.aab`) and an iOS archive (`.ipa`) on macOS.
- Release artifacts are immutable and attached to the tagged GitHub release with checksums.

### 2.3 Crash and error reporting

- Introduce a `CrashReporter` port with two production sinks:
  - `LocalCrashReporter`: append-only, size-capped JSONL diagnostics in the application support directory.
  - `SentryCrashReporter`: enabled only when `SENTRY_DSN` is provided at compile time; otherwise it is a no-op.
- `main()` installs `FlutterError.onError`, `PlatformDispatcher.instance.onError`, and a guarded zone. Fatal startup failures render a retryable failure screen instead of a white screen.
- Crash reports include app version, build number, platform, schema version, and a non-sensitive breadcrumb trail. They never include API keys, prompts, question content, or backup data.
- Users can export diagnostics from Settings → Data & Storage; the export is explicit and reviewed by the user.

### 2.4 Quality gates

- No release is tagged with analyzer warnings, failing tests, a failed migration test, or a failed backup round-trip test.
- Real-device smoke tests are required for Android and iOS before a production tag; the manual checklist in `docs/dev/guides/manual-testing.md` is part of the release gate.

---

## 3. Consequences

### Positive

- Release artifacts have a stable, private signing identity and are reproducible.
- Production crashes and startup failures become observable.
- The repository no longer depends on one developer's local machine for a valid release.
- Store submission and update paths are explicit.

### Negative / Trade-offs

- Release builds require secret provisioning; local release builds fail without a keystore by design.
- Sentry introduces a third-party processor when enabled; the privacy policy and data processing disclosure must cover it.
- A coverage gate can slow small changes; the threshold is intentionally set below the current baseline and raised only with tests.

---

## 4. Alternatives Considered

- **Keep debug signing until store submission.** Rejected: it normalizes an insecure artifact and makes "works on my machine" release builds possible.
- **Use only console logging for crashes.** Rejected: it is unavailable on user devices and violates the observability requirement.
- **Hard-code a Sentry DSN in the repository.** Rejected: DSNs are project identifiers and must be injected per environment; they are not secrets, but they do not belong in source control either.

---

## 5. Related

- [Manual Testing Guide](../dev/guides/manual-testing.md)
- [Local Development Guide](../dev/guides/local-dev.md)
- [Build & Release Engineering Guide](../dev/guides/build-and-release.md)
- [ADR-0007: Secret Storage and Credential Lifecycle](0007-secret-storage-and-credential-lifecycle.md)
