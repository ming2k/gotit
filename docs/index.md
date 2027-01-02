# GotIt Documentation

Welcome to the technical documentation for **GotIt** — the native Flutter structured learning, question bank management, and practice application.

The documentation follows the [Diátaxis framework](dev/standards/style.md), organizing knowledge into four distinct user-centric categories, alongside technical architecture records and developer guides.

---

## 1. Tutorials (Learning-Oriented)

Step-by-step practical walk-throughs for new learners and developers:

- [Getting Started Tutorial](tutorials/getting-started.md) — Install, seed sample question banks, practice questions, and run a simulated test.

---

## 2. How-To Guides (Task-Oriented)

Direct, problem-solving recipes for end users and content authors:

- [How to Create a Question Package](how-to/create-a-quiz-package.md) — Authoring, formatting `data.json`, and bundling `.ezp` question archives.
- [How to Configure AI Providers](how-to/configure-custom-ai-provider.md) — Setting up DeepSeek, OpenCode Go, Google AI Studio (Gemini), OpenAI, or custom self-hosted gateways.

---

## 3. Reference (Information-Oriented)

Authoritative specifications and schemas:

- [EZP Package Format (v2)](reference/package-format.md) — The strict, versioned `.ezp` package contract and every supported question type.
- [Backup Format Reference](reference/backup-format.md) — The `.gotitbackup` archive, manifest, validation limits, and atomic restore contract.
- [Supported Platforms](reference/supported-platforms.md) — Support tiers, runtime dependencies, data locations, capability matrix, and known limitations.

---

## 4. Explanation (Understanding-Oriented)

High-level architecture, design rationale, and domain concepts:

- [Architecture Overview](explanation/architecture-overview.md) — Clean layered architecture, UI components, domain services, and data repositories.
- [Database Design](explanation/database-design.md) — SQLite tables, column types, relationships, migrations and cascade rules.

---

## 5. Developer & Quality Assurance Guides

Engineering standards, build procedures, manual testing playbooks, and release verification:

- [Local Development Guide](dev/guides/local-dev.md) — Running `dev` / `prod` flavors, hot reload, IDE debugging, DevTools, testing, migrations, localization, and `dev` demo seeding.
- [Build & Release Engineering Guide](dev/guides/build-and-release.md) — `dev` / `prod` flavor matrix, Android signing, iOS builds, fail-closed guards, and CI workflows.
- [Widget Inspector & Diagnostics Guide](dev/guides/widget-inspector.md) — `debugFillProperties` conventions, the privacy rule for diagnostics, and the tests that enforce them.
- [Documentation Style Guide](dev/standards/style.md) — Documentation standards, Diátaxis taxonomy, and relative hyperlink hygiene.
- [Manual Testing & Full-Stack Verification Guide](dev/guides/manual-testing.md) — Comprehensive manual testing suites, testing invariants, exploratory playbooks, and release sign-off checklist.

---

## 6. Legal

- [Bilingual privacy page](../site/privacy/index.html) — [English](legal/privacy-policy.md) and [Simplified Chinese](legal/privacy-policy.zh-CN.md) sources, with [build and publication instructions](dev/guides/build-and-release.md#privacy-policy).
- [Store licenses](dev/guides/build-and-release.md#store-licenses) — License choices for the App Store and Google Play.
- [Optional terms of service](legal/terms-of-service.md) — An internal draft with no effective date.

---

## 7. Architecture Decision Records (ADRs)

Historical record of critical architectural decisions and trade-offs:

- [ADR-0001: Native Flutter Architecture & Idiomatic Clean Design](adr/0001-native-flutter-architecture.md)
- [ADR-0002: Settings Information Architecture and Navigation Ergonomics](adr/0002-settings-information-architecture-and-navigation.md)
- [ADR-0003: Library Interface Information Architecture and Bookshelf Ergonomics](adr/0003-library-interface-and-bookshelf-ergonomics.md)
- [ADR-0004: Typography-First Bookshelf Architecture and Generic Icon Retirement](adr/0004-typography-first-bookshelf-and-avatar-retirement.md)
- [ADR-0005: EZP Format v2 and Canonical-Schema Hard Reset](adr/0005-ezp-format-v2-and-hard-reset.md)
- [ADR-0006: Production Data Lifecycle, Versioned Migrations, and Backup/Restore](adr/0006-production-data-lifecycle-and-backup.md)
- [ADR-0007: Secret Storage and Credential Lifecycle](adr/0007-secret-storage-and-credential-lifecycle.md)
- [ADR-0008: AI Tutor Runtime, Network Timeouts, and Stream Lifecycle](adr/0008-ai-tutor-runtime-and-network-lifecycle.md)
- [ADR-0009: Release Engineering, Crash Reporting, and Distribution](adr/0009-release-engineering-and-crash-reporting.md)
- [ADR-0010: Internationalization and Accessibility Baseline](adr/0010-internationalization-and-accessibility.md)
- [ADR-0011: Isolated Package Import and Atomic Asset Installation](adr/0011-isolated-import-and-atomic-assets.md)
- [ADR-0012: Environment Flavors and Pure Production Builds](adr/0012-environment-flavors-and-pure-production.md)
- [ADR-0013: Relay Channel Affinity and the OpenCode Go Provider](adr/0013-relay-channel-affinity-and-opencode-go.md)
- [ADR-0014: Multi-Platform Runtime, Desktop Data Policy, and Platform Capabilities](adr/0014-multi-platform-runtime-and-desktop-support.md)
- [ADR-0015: Removal of the Linux Desktop Target](adr/0015-remove-linux-desktop-target.md)
- [ADR-0016: Question Type Scope and Multi-select Grading](adr/0016-question-type-scope.md)
- [ADR-0017: Practice-Centered Review Loop](adr/0017-practice-centered-review-loop.md)
- [ADR-0018: Decoupled Tests and Minimalist Review](adr/0018-decoupled-tests-and-minimalist-review.md)
- [ADR-0019: Standalone `ezp` Pure-Dart Package, CLI Toolchain, and JSON Schema](adr/0019-standalone-ezp-package-and-cli.md)
- [ADR-0020: Unified Reasoning Setting and AI Turn Lifecycle](adr/0020-unified-reasoning-and-ai-turn-lifecycle.md)
- [ADR-0021: Retire background scheduling](adr/0021-retire-scheduling.md)
- [ADR-0022: Library maintenance and recovery](adr/0022-library-maintenance-and-recovery.md) (Proposed)
- [ADR-0023: Resume unfinished tests from their original papers](adr/0023-resumable-tests.md) (Proposed)
- [ADR-0024: Practice progress and round summaries](adr/0024-practice-progress-and-rounds.md) (Proposed)
- [ADR-0025: Replace tutor replies after a successful retry](adr/0025-tutor-reply-replacement.md) (Proposed)
- [ADR-0026: Keep practice rounds and answer history in the Library](adr/0026-persistent-practice-rounds.md) (Proposed)
- [ADR-0027: Back up one question bank with its learning records](adr/0027-single-bank-backup.md) (Proposed)
- [ADR-0028: Sync pending items in active review rounds](adr/0028-dynamic-review-rounds.md) (Proposed)
- [ADR-0029: Undo a practice answer within its round](adr/0029-practice-answer-reset.md) (Proposed)
