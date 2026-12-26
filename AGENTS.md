# Developer Rules & Style Guides

> Before writing, modifying, or archiving any documentation, please read and follow `docs/dev/standards/documentation.md` and `docs/dev/standards/style.md`.

## Architecture & Code Discipline

- Follow pure Flutter/Dart idioms and clean architecture principles.
- Avoid platform bridges or hacked implementations. Use standard Flutter packages (`sqflite`, `provider`, `flutter_secure_storage`, `flutter_math_fork`, `audioplayers`, `confetti`).
- Import Material widgets and theming from `package:material_ui/material_ui.dart`, and Cupertino from `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/material.dart` is deprecated and its `ThemeData`/`MaterialLocalizations` types are distinct from `material_ui`'s, so mixing the two breaks theming and localization at runtime. The only sanctioned exception is a third-party package that has not migrated yet; keep that import isolated to the single adapter file with an explanatory comment (see the `MarkdownStyleSheet` adapter in `lib/ui/common/markdown_view.dart`).
- **Critical UI Nodes Must Mount Keys**: All key UI nodes (navigation destinations, primary action buttons, search/text inputs, hero cards, choice cards, dialog confirm/cancel buttons, and dynamic list tiles) must mount explicit, semantic `Key`s (managed via `AppKeys` in `lib/core/constants/app_keys.dart`). This guarantees deterministic widget tree reconciliation, automated test targetability (`find.byKey`), and robust accessibility inspection.
- **The `.ezp` format lives in `packages/ezp`** (pure Dart, no Flutter). Format rules, validation, and archive handling change there, never in `lib/`; regenerate `packages/ezp/schema/ezp-v2.schema.json` with `dart run ezp schema -o packages/ezp/schema/ezp-v2.schema.json` and rebuild demo banks with `tool/build_demo_packages.sh` (ADR-0019).
- **Widgets describe themselves**: every configurable public widget overrides `debugFillProperties`, reporting ids, modes, counts, and callback presence but never learner content or secrets (`docs/dev/guides/widget-inspector.md`, enforced by `test/widget/widget_diagnostics_test.dart`).
- **Layouts survive large text**: UI must lay out without overflow at 2.0x text scale on a 320x568 screen in every shipped locale, and controls keep 48x48 touch targets. Extend `test/widget/large_text_layout_test.dart` (or the screen's large-text group) for new UI. Clamp text scaling only for fixed-width chrome, never for content.
- Put shared test helpers in `test/support/` and tests in `test/unit`, `test/widget`, or `test/flows`.
- Ensure all tests pass: `flutter test`, `dart test` in `packages/ezp`, and zero issues in `flutter analyze --fatal-infos`. Before tagging, run `tool/check_release_readiness.sh --tag vX.Y.Z`.
- All manual verification procedures must follow `docs/dev/guides/manual-testing.md`.
