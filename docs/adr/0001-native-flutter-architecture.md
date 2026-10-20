# ADR-0001: Native Flutter Architecture & Idiomatic Clean Design

- **Status**: Accepted
- **Date**: 2026-10-20
- **Deciders**: Engineering Team

---

## Context

The original project (Mnemora) was implemented in Android Kotlin and Jetpack Compose. While robust on Android, this tightly coupled the application to the Android operating system and Android Keystore, preventing cross-platform distribution across iOS, macOS, Windows, and Linux.

The objective of migrating to **GotIt** is to produce a 100% native Flutter solution that provides complete feature parity, native tactile immersion, and local-first persistence without synthetic bridges or non-standard workarounds.

---

## Decision

We have migrated and re-architected the application onto pure native Flutter and Dart:

1. **Local Relational SQLite (`sqflite`)**:
   Preserve the exact Room schema (v21) with 10 tables, cascade deletes, foreign keys, and indexes. This ensures seamless binary portability of imported databases and avoids proprietary ORM locking.

2. **Platform Hardware Keystore Encryption (`flutter_secure_storage`)**:
   Replace Android-only `KeystoreSecretsCodec` with `flutter_secure_storage`, binding API keys to the Android KeyStore (AES-GCM) on Android and Keychain on iOS / macOS.

3. **Pure-Dart Math Formulation (`flutter_math_fork`)**:
   Replace platform bitmap LaTeX rendering with pure-Dart vector math typesetting, eliminating platform bridges and enabling high-DPI mathematical formula display.

4. **ADR-0008 AI Tutor Companion Architecture**:
   Preserve the 72% viewport companion drawer design, forward chronological message orientation (`reverseLayout = false`), smart follow-or-pin state machine, and settle-based scroll offset persistence in SQLite.

5. **Gamified Feedback System**:
   Integrate native sound effects (`audioplayers`), platform haptics (`HapticFeedback`), and 2D physics celebration particles (`confetti`).

---

## Consequences

- **Positive**: Complete cross-platform runtime capability (Android, iOS, macOS, Linux, Windows).
- **Positive**: Zero JNI overhead or native platform bridge maintenance.
- **Positive**: 100% clean test execution in hermetic environments using `sqflite_common_ffi`.
