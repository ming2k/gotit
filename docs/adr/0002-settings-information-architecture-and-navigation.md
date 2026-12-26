# ADR-0002: Settings Information Architecture and Navigation Ergonomics

- **Status**: Accepted
- **Date**: 2026-10-23
- **Deciders**: Engineering & Product Design Team

---

## 1. Context

The original preferences interface in **GotIt** presented two major architectural and usability issues:

1. **Monolithic Page Bloat & Squeezed Horizontal Space**:
   A single 1460-line screen packed appearance, practice toggles, test question volume, AI endpoints/keys/persona, demo imports, and destructive reset actions. Inside list items, verbose explanatory subtitles (50~60 characters) were crammed horizontally between leading icon badges and trailing controls (switches, pills, chevrons). On mobile viewports (320–393 dp width), this left only ~200 dp for middle text, forcing aggressive 2–3 line wrapping and ballooning row heights to 75–90 dp with uneven, ragged visual rhythm.

2. **Occluded Bottom Navigation During Secondary Drilldown**:
   Pushing secondary preferences on the global navigation stack occluded the primary bottom navigation bar. Because **Settings** is one of the four persistent top-level tabs (**Library**, **Records**, **Collections**, **Settings**), hiding the bottom bar broke user orientation, prevented one-tap cross-tab switching, and made returning to previous settings states clumsy.

---

## 2. Decision

We make a clean break from the legacy monolithic and text-heavy design by adopting Apple Human Interface Guidelines (HIG) and Android Material 3 (Jetpack Navigation Multiple Back Stacks) standards:

### 2.1 Tab-Scoped Navigation & Back Stack Discipline
- **Tab-Scoped `Navigator`**: Each main tab in `MainNavigationScreen` owns an independent `Navigator` and persistent `GlobalKey<NavigatorState>` inside an `IndexedStack`.
- **Persistent Compact Bottom Bar**: The 56 dp bottom bar remains anchored during drilldowns into secondary settings (`Appearance`, `Practice & Feedback`, `AI Tutor`, `Data & Storage`), book details, and collection details.
- **Re-tap to Root (`popToRoot`)**: Tapping the active bottom navigation destination immediately pops that tab's navigation stack to its root.
- **Predictive System Back Hierarchy (`PopScope`)**: System back actions pop within the active tab first; once at the tab root, they switch to the primary tab (**Library**); only at the root of the primary tab do they exit/minimize the application.
- **Immersive Flow Exception**: Timed quizzes (`PracticeScreen`) and mock exams (`TestScreen`) use `rootNavigator: true` to push on the global application stack, concealing the bottom bar during sessions to eliminate distractions.

### 2.2 Rhythmic 52 dp Single-Line Hub
- **Single-Line Hub Rows (`SettingsNavTile`)**: Hub entries are strictly single-line items structured as `[Semantic Icon Badge] [Title] [Right-aligned Value / Status] [Chevron]`.
- **Elimination of In-Tile Subtitle Bloat**: Multi-line descriptive paragraphs within navigation rows are removed. The current state (e.g. `System`, `20 Qs`, `7 Banks`) is communicated succinctly on the right edge.
- **Dedicated Provider & Key Status Semantics**: In the AI Tutor section, the left side displays the active provider (e.g., `DeepSeek`, `OpenAI`, `Google AI Studio`), while the right side displays the hardware-backed key readiness badge (`[Ready]` or `[No Key]`) followed by the disclosure chevron.
- **Clean Group Headers**: Section headers display crisp category labels without redundant subtitle paragraphs.

### 2.3 Section Footers Over In-Tile Bloat (Apple HIG Standard)
- **`SettingsSectionFooter`**: All explanatory context (e.g., auto-advance rules, continuous pitch streaks, AI context inclusions, secure storage encryption) is positioned beneath the grouped card as a full-width footer note.
- **Full-Width Typography**: Explanatory notes utilize 100% of the card width, preventing horizontal squeeze.
- **Compact Switch Rows**: Toggle rows maintain an uncompromised 50–52 dp height, keeping all interaction targets rhythmic and thumb-accessible.

### 2.4 Visual Theme & Language Selectors
- **Visual Preview Cards for Themes**: Replace box-within-box forms with Apple Display & Brightness style theme preview cards (`System`, `Light`, `Dark`) featuring borderless micro-mockup UI styling, soft elevation shadows, and radio indicators (eliminating subpixel anti-aliasing edge-bleeding defects).
- **Clean Language Group**: Provide an inline segmented control or structured card rows with checkmark states.

---

## 3. Consequences

### Positive
- **Visual Rhythm & Ergonomics**: Rows maintain consistent 50–52 dp heights. The Settings hub and primary sub-pages fit comfortably within standard mobile viewports with minimal or zero scrolling.
- **Zero Horizontal Squeezing**: Eliminating in-tile subtitles guarantees flawless rendering across narrow viewports (320 dp) without text wrapping or overflow.
- **Orientation & Continuity**: Users can switch tabs freely without losing in-progress AI configurations or preferences scroll positions.
- **Cleaner Architecture**: Settings components are decoupled into single-responsibility screens (`appearance_settings_screen.dart`, `practice_settings_screen.dart`, `ai_tutor_settings_screen.dart`, `data_settings_screen.dart`).

### Negative / Trade-Offs
- Slightly more files to maintain compared to a single monolithic screen. This is offset by higher cohesion, clean testability, and isolated state management.
