# Widget Inspector and Diagnostics Guide

This guide explains how GotIt widgets describe themselves to Flutter DevTools' Widget Inspector, `debugDumpApp()`, and test failure output, and the rules every public widget follows.

---

## 1. Inspecting a Running App

1. Start a debug or profile build (see [Local Development](local-dev.md)):

   ```bash
   flutter run --flavor dev -t lib/main_dev.dart
   ```

2. Press `v` in the `flutter run` terminal (or run `dart devtools`) and open the **Flutter Inspector** tab.
3. Select a widget. The **Properties** panel lists the values reported by its `debugFillProperties` override, for example a `QuizChoiceCard` shows `choiceKey`, `selected`, `answer shown`, and `has onTap`.

For a text dump of the whole tree, press `w` in the `flutter run` terminal, which calls `debugDumpApp()`.

Diagnostics are a debug-time facility: `debugFillProperties` is only invoked by tooling, so release builds pay no cost.

---

## 2. What a Widget Reports

Every public widget in `lib/ui` that takes configuration overrides `debugFillProperties` and reports:

| Report | Property class | Example |
| :--- | :--- | :--- |
| Identifiers and routing arguments | `IntProperty`, `StringProperty`, `DiagnosticsProperty` | `PracticeScreen`: `bookId`, `scope: ChapterScope(ch-2)`, `mode` |
| Modes and boolean state | `FlagProperty` with `ifTrue`/`ifFalse` | `FlashcardView`: `revealed` |
| Enumerations | `EnumProperty` | `ChoiceQuestionView`: `questionType` |
| Sizes, counts, progress | `IntProperty`, `DoubleProperty`, `PercentProperty` | `OverviewSheet`: `totalQuestions`, `currentIndex` |
| Whether callbacks are wired | `ObjectFlagProperty.has` | `MnemoraCard`: `has onTap` |
| Colors and geometry | `ColorProperty`, `DiagnosticsProperty<EdgeInsetsGeometry>` | `SettingsIconBadge`: `color`, `size` |

Conventions:

- Use `defaultValue` so properties at their default are hidden (for example `MarkdownView.selectable` defaults to `true`).
- Value types passed to `DiagnosticsProperty` must have a meaningful `toString`. `PracticeScope` subclasses override it for this reason (`lib/data/models/practice_scope.dart`).
- Report the configuration the widget received, not derived layout state.

---

## 3. Privacy Rule

Diagnostics end up in `debugDumpApp()` output, test logs, and bug reports. **Never report learner content or secrets**:

- Question stems, choices, explanations, flashcard sides, Markdown text, and typed answers are reported as identifiers, counts, or lengths. `MarkdownView` reports `dataLength` and `hasMath`; `ClozeInputView` reports `responseCount`; `QuizChoiceCard` reports `choiceKey`.
- API keys, endpoints, and AI conversation text are never reported.
- UI copy supplied by the app itself (titles, labels, button text) may be reported.

---

## 4. Enforcement

`test/widget/widget_diagnostics_test.dart` enforces this guide:

- **Coverage guard**: scans `lib/ui` for public `StatelessWidget`/`StatefulWidget` classes and fails if one lacks `debugFillProperties`. Widgets that take no configuration are listed explicitly in `_widgetsWithoutConfiguration`.
- **Behaviour checks**: asserts the rendered properties of representative widgets through `toDiagnosticsNode().getProperties()`, the same API the Inspector uses.
- **Privacy checks**: asserts that question text, choice text, Markdown content, and typed answers never appear in any property.

When adding a widget, add its `debugFillProperties` override and, if it renders learner content, extend the privacy test.

---

## 5. Related Documentation

- [Local Development](local-dev.md)
- [Manual Testing Guide](manual-testing.md)
- [Architecture Overview](../explanation/architecture-overview.md)
