# Developer Rules & Style Guides

> Before writing, modifying, or archiving any documentation, please read and follow the `docs/dev/documentation/style-guide.md` file in the project root.

## Architecture & Code Discipline

- Follow pure Flutter/Dart idioms and clean architecture principles.
- Avoid platform bridges or hacked implementations. Use standard Flutter packages (`sqflite`, `provider`, `flutter_secure_storage`, `flutter_math_fork`, `audioplayers`, `confetti`).
- Import Material widgets and theming from `package:material_ui/material_ui.dart`, and Cupertino from `package:cupertino_ui/cupertino_ui.dart`. `package:flutter/material.dart` is deprecated and its `ThemeData`/`MaterialLocalizations` types are distinct from `material_ui`'s, so mixing the two breaks theming and localization at runtime. The only sanctioned exception is a third-party package that has not migrated yet; keep that import isolated to the single adapter file with an explanatory comment (see the `MarkdownStyleSheet` adapter in `lib/ui/common/markdown_view.dart`).
- **Critical UI Nodes Must Mount Keys**: All key UI nodes (navigation destinations, primary action buttons, search/text inputs, hero cards, choice cards, dialog confirm/cancel buttons, and dynamic list tiles) must mount explicit, semantic `Key`s (managed via `AppKeys` in `lib/core/constants/app_keys.dart`). This guarantees deterministic widget tree reconciliation, automated test targetability (`find.byKey`), and robust accessibility inspection.
- Ensure all tests pass: `flutter test` and zero issues in `flutter analyze`.
- All manual verification procedures must follow `docs/dev/manual-testing.md`.
