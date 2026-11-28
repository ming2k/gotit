# Manual Testing & Full-Stack Verification Guide

This document defines the comprehensive manual testing procedures, exploratory testing playbooks, and release verification checklists for **GotIt** — the native Flutter structured learning, question bank management, and spaced repetition (SRS) application.

It ensures that developers, QA engineers, and release gatekeepers can verify end-to-end functionality, user experience ergonomics, tactile physics, audio/haptic feedback, and platform resilience from a clean cold start without synthetic test harnesses or internal backdoor bypasses.

---

## 1. Principles & Verification Invariants

Manual verification complements automated testing (`flutter test`, `flutter analyze`) by focusing on visual aesthetics, animation physics, acoustic timing, and gesture ergonomics that automated unit tests cannot evaluate:

1. **`[INV-VAL-01]` Real User Journey Parity**:
   All manual verifications must be performed directly through the public UI on a real mobile device, tablet, simulator, or desktop window from a clean cold start. Using private mock overrides or test-only shortcuts during manual sign-off is strictly prohibited.
2. **`[INV-DB-01]` Relational Database Integrity**:
   The local SQLite database (`quiz.db`) enforces strict foreign keys (`PRAGMA foreign_keys = ON;`). Deleting a book must cascade-delete all child nodes, questions, user answers, study sessions, and review records without leaving orphaned rows.
3. **`[INV-SRS-01]` SM-2 Mathematical Fidelity**:
   Spaced repetition scheduling must follow the SM-2 variant: Ease Factor must clamp strictly between `1.3` and `2.5`; answering `Again` must reset repetitions to `0`, increment lapses, and schedule a relearning step within `< 1 day`.
4. **`[INV-SEC-01]` Hardware Keystore Protection**:
   Sensitive credentials (AI API keys) must be sealed using platform-native hardware keystores (Android KeyStore AES-GCM / iOS Keychain) via `SecretStore`. Keys must never be stored in plaintext preferences, backups, logs, or crash reports.
5. **`[INV-UI-01]` Tactile Physics & Feedback**:
   Answering questions must produce responsive physical feedback: choice cards must spring-scale on press, wrong submissions must trigger an error shake animation, and correct streaks must play ascending audio scales (streak 1 to 6) alongside haptic impulses and confetti particle bursts.
6. **`[INV-AI-01]` ADR-0008 AI Tutor Scroll Discipline**:
   The AI Tutor companion drawer must occupy a fixed 72% viewport height (preserving 30% of the screen for the question stem). The message list must follow chronological order (`reverseLayout = false`) with smart follow-or-pin scrolling to prevent viewport jitter during streaming generation.
7. **`[INV-KEY-01]` Critical UI Node Key Mounting**:
   All interactive, navigational, input, and dynamic list elements must mount explicit semantic Keys (governed by `AppKeys` in `lib/core/constants/app_keys.dart`). This ensures test automation harnesses (`WidgetTester.find.byKey`, integration tests) and DevTools inspectors can unambiguously locate and verify UI components without fragile text-matching or positional heuristics.

---

## 2. Environment Preparation & Clean Launch

### Prerequisites

- **Flutter SDK**: 3.50+ (Dart 3.14+).
- **Target Device or Simulator**:
  - Android Emulator (API 34+) or physical Android phone.
  - iOS Simulator (iOS 17+) or physical iPhone.
  - Linux x86_64 desktop session (Wayland or X11); see [Supported Platforms](../reference/supported-platforms.md).
- **AI Provider API Key**: (Optional, for AI Tutor verification) A valid Google Gemini API key or OpenAI-compatible key.

### Clean Cold-Start Procedure

Run these commands in your shell to ensure a pristine build:

```bash
# 1. Navigate to gotit directory
cd gotit

# 2. Clean temporary build caches
flutter clean

# 3. Resolve dependencies
flutter pub get

# 4. Verify static analysis and tests pass
flutter analyze
flutter test

# 5. Launch the dev flavor (auto-seeds 7 demo banks on clean install) or prod flavor (clean library)
flutter run --flavor dev -t lib/main_dev.dart
# flutter run --flavor prod -t lib/main_prod.dart
```

---

## 3. Step-by-Step Verification Scenarios

### Suite 1: Clean Launch, Flavor Isolation, Navigation & Visual Themes

#### Scenario 1.1: Cold Launch & Default Viewport (`prod` vs `dev`)
- **Action**: Launch the `prod` build from a clean installation (`flutter run --flavor prod -t lib/main_prod.dart`), and also verify the `dev` build (`flutter run --flavor dev -t lib/main_dev.dart`).
- **Expected Outcome**:
  - Both apps install under separate application IDs (`com.hihusky.gotit` labeled **GotIt** vs `com.hihusky.gotit.dev` labeled **GotIt Dev**) and coexist on the device with isolated data.
  - The bottom navigation bar renders 4 primary destinations: **Library**, **Records**, **Collections**, and **Settings** in a compact 50 dp bar with no indicator pill — the selected destination is conveyed solely by its solid icon variant.
  - In **`prod`**, the Library opens clean and empty with only an **"Import from File (.ezp)"** button (no demo banks auto-seeded, no **Sample Data & QA** section in Settings).
  - In **`dev`**, a clean installation automatically seeds the 7 demo question banks on startup and exposes the QA seeding controls in **Settings → Data & Storage**.
  - System status bar and navigation bar adapt transparently in edge-to-edge mode.

#### Scenario 1.2: Theme Switching (System / Light / Dark)
- **Action**:
  1. Navigate to the **Settings** tab.
  2. Tap the **Appearance** entry, then use the **Theme Mode** segmented control.
  3. Select **Dark**.
  4. Select **Light**.
  5. Select **System**.
- **Expected Outcome**:
  - Theme switches instantly across the entire interface without flickering or app restarts.
  - In Dark mode, surface colors become true neutral dark tones (`#1C1C1E` / `#000000`) with legible high-contrast typography and subtle border delimiters.
  - In Light mode, surface colors revert to crisp Apple-neutral cards (`#FFFFFF` on `#F5F5F7` background).

---

### Suite 2: Question Package Management & Built-in Demo Seeding (`dev`)

#### Scenario 2.1: Seed Built-in Demo Packages (`dev` Flavor)
- **Action**:
  1. Using the `dev` build, verify the 7 demo banks are seeded automatically on first cold install, or reset all data first to verify manual re-seeding.
  2. Navigate to the **Settings** tab, then open **Data & Storage**.
  3. Under **Sample Data & QA**, tap **Import 7 Built-in Demo Banks**.
  4. Observe progress dialog and toast.
  5. Return to **Library** tab.
- **Expected Outcome**:
  - A loading overlay displays progress while extracting packages.
  - A SnackBar confirms: `"Successfully loaded 7 demo question banks!"`.
  - The Library displays 7 book cards representing all reference question types:
    - *示例：单项选择题* (Multiple Choice)
    - *示例：判断题* (True / False)
    - *示例：填空题* (Fill in the Blank)
    - *示例：完形填空* (Cloze)
    - *示例：闪卡* (Flashcards)
    - *示例：阅读理解* (Passage Comprehension)
    - *示例：综合练习* (Comprehensive Test Suite)
  - Each card shows a typographic title, question count, chapter count, and progress/SRS indicators.

#### Scenario 2.2: Duplicate Import Protection
- **Action**:
  1. In **Settings** → **Data & Storage**, tap **Import 7 Built-in Demo Banks** a second time.
  2. Return to **Library**.
- **Expected Outcome**:
  - The import completes without throwing primary key collision errors (`SQLITE_CONSTRAINT`).
  - The total number of books in the Library remains exactly 7 (duplicate packages are skipped gracefully inside database transactions).

#### Scenario 2.3: Manual File Picker Import
- **Action**:
  1. In the **Library** top bar, tap the **Import** icon (`Icons.file_upload_outlined`).
  2. In the native file picker, select a valid `.ezp` file.
- **Expected Outcome**:
  - The package is unpacked, images are copied to `<app_doc_dir>/packages/<package_id>/`, and questions are committed into SQLite.
  - A confirmation SnackBar displays the imported package name.

---

### Suite 3: Question Types & Interactive Answering

#### Scenario 3.1: Single Choice Card & Tactile Physics
- **Action**:
  1. Open *示例：单项选择题*.
  2. Tap **Practice**.
  3. Locate question: `"计算 $3^2 + 4^2$ 的值。"`.
  4. Press and hold option **A** ("16").
  5. Release on option **A**.
- **Expected Outcome**:
  - While pressing, the choice card responds with a spring-damped press scale animation (`0.98x`).
  - Upon release, option **A** is submitted:
    - Option **A** turns soft red with red border and `X` cancel badge.
    - An error shake animation vibrates the card horizontally.
    - Correct option **B** ("25") illuminates in soft green with green border and checkmark badge.
    - A wrong answer audio effect (`wrong.mp3`) plays.
    - An explanation container smoothly expands below with an **Ask AI** chip.

#### Scenario 3.2: LaTeX Formula Rendering
- **Action**:
  1. Swipe to question `"求导数：$\frac{d}{dx}(x^3)$"`.
  2. Observe the mathematical formula in the question stem and choices.
- **Expected Outcome**:
  - The fraction $\frac{d}{dx}(x^3)$ renders as a crisp native vector math formula via `flutter_math_fork`.
  - Exponents $3x^2$, $x^2$, $3x$ render with correct superscripts and font metrics without layout clipping or text overlap.

#### Scenario 3.3: 3D Physical Flip Flashcard
- **Action**:
  1. Open *示例：闪卡* and tap **Practice**.
  2. Observe the flashcard showing `"QUESTION / FRONT"` badge and Japanese kana `"**あ**"`.
  3. Tap anywhere on the card.
- **Expected Outcome**:
  - The card executes a realistic 3D perspective rotation around the Y-axis (`Matrix4.identity()..setEntry(3, 2, 0.001)..rotateY(...)`).
  - At 90 degrees, content swaps from front to back without visual artifacts.
  - The reverse side reveals `"ANSWER / BACK"`, romanized pronunciation `"a（啊）"`, and explanation.
  - Tapping again flips the card back to the front face.

#### Scenario 3.4: Multi-Blank Cloze Input
- **Action**:
  1. Open *示例：完形填空* and tap **Practice**.
  2. Observe question with two blanks: `"Artificial intelligence (AI) is transforming the way we _______. ... without being explicitly programmed."`.
  3. Enter `"live"` into Blank 1.
  4. Press keyboard Next to focus Blank 2 and enter `"data"`.
  5. Tap **Submit Answers**.
- **Expected Outcome**:
  - Both blanks validate as correct with green badges and checkmark icons.
  - Streak audio plays, haptic impulse fires, and confetti triggers.

#### Scenario 3.5: Reading Comprehension / Passage Sub-Questions
- **Action**:
  1. Open *示例：阅读理解* and tap **Practice**.
- **Expected Outcome**:
  - The parent passage text ("A black hole is a region of spacetime...") renders docked in a styled surface above the sub-question.
  - The first sub-question ("According to the passage, what can escape from a black hole?") displays choices below the passage.
  - Swiping to next question retains the passage context while updating the active sub-question.

---

### Suite 4: Gamified Feedback, Ascending Audio & Confetti

#### Scenario 4.1: Ascending Streak Scale & Ace Sound
- **Action**:
  1. Answer 6 consecutive questions correctly in Practice mode.
- **Expected Outcome**:
  - Question 1 correct: Plays `streak_1.mp3`.
  - Question 2 correct: Plays `streak_2.mp3` (higher pitch).
  - Question 3 correct: Plays `streak_3.mp3`.
  - Question 4 correct: Plays `streak_4.mp3`.
  - Question 5 correct: Plays `streak_5.mp3`.
  - Question 6 correct: Plays `streak_ace.mp3` (celebratory chord).
  - A confetti particle explosion radiates from the top center of the screen.
  - Top dopamine progress bar smoothly animates forward.

#### Scenario 4.2: Streak Reset on Error
- **Action**:
  1. After achieving a streak of 6, deliberately choose an incorrect answer on question 7.
- **Expected Outcome**:
  - Wrong audio effect (`wrong.mp3`) plays.
  - Heavy haptic vibration triggers.
  - Streak counter resets to 0.
  - The next correct answer resets sound progression back to `streak_1.mp3`.

---

### Suite 5: Spaced Repetition Scheduling (SM-2)

#### Scenario 5.1: Review Rating Impact on Interval & Due Dates
- **Action**:
  1. In Book Detail, check **Learning Overview** and **Due Today** count.
  2. Answer a question correctly in Practice mode.
- **Expected Outcome**:
  - The question's repetition count increments to 1.
  - Next interval advances to 1 day.
  - `srs_reviews` record updates with `reviewState = 2` (Review) and `dueDate = now + 86400000`.

#### Scenario 5.2: Lapse on Incorrect Answer
- **Action**: Answer a question incorrectly in Practice mode.
- **Expected Outcome**:
  - Repetitions reset to 0.
  - Lapse counter increments by 1.
  - Ease factor decreases by 0.2 (clamped at minimum 1.3).
  - `reviewState` becomes Relearning with interval set to `< 1 day` (`now + 60000`).

---

### Suite 6: Timed Test Mode

#### Scenario 6.1: Exam Flow, Timer & Submission
- **Action**:
  1. On any book card in Library, tap the **···** quick-action menu (or open Book Detail), and tap **Simulated Test**.
  2. Observe the top bar timer ticking `00:01`, `00:02`, etc.
  3. Answer half the questions.
  4. Tap **Submit** in the top bar.
  5. Confirm submission in the dialog.
- **Expected Outcome**:
  - Timer stops immediately.
  - Test Results screen displays:
    - Circular accuracy score percentage (Green if $\ge 60\%$, Red if $< 60\%$).
    - Assessment message ("Passed!" or "Needs more practice").
    - Metric cards: Correct count, Wrong count, Unanswered count.
    - Time spent formatted as `MM:SS`.
    - Collapsible Question Review list detailing every question, your selected answer, the correct answer, and full explanations.

---

### Suite 7: AI Tutor Companion Drawer (ADR-0008)

#### Scenario 7.1: Open AI Tutor & Viewport Preservation
- **Action**:
  1. In Practice mode, tap the floating AI Tutor icon (`Icons.auto_awesome_rounded`) or the **Ask AI** chip in the explanation box.
- **Expected Outcome**:
  - A companion drawer slides up to exactly 72% viewport height.
  - The top 28% of the screen remains visible, keeping the question stem in sight.

#### Scenario 7.2: Token Streaming & Follow-or-Pin State Machine
- **Action**:
  1. Configure a valid API Key in **Settings** → **AI Tutor** (or use Mock provider).
  2. Send a prompt: `"Explain why choice B is correct in detail."`.
  3. While tokens stream into the chat window, drag the chat list upward to read earlier message history.
- **Expected Outcome**:
  - When user drags upward, the drawer immediately triggers **Detached Pin Mode**:
    - Viewport scrolling locks in place; earlier messages remain stationary without jitter.
    - New tokens continue generating silently below the viewport.
    - A floating circular "scroll to bottom" button appears at the bottom right.
  - Tapping the floating button re-engages **Follow Mode** and smoothly glides to the newest token.

#### Scenario 7.3: Settle-Based Scroll Restoration
- **Action**:
  1. Scroll partway through a long chat conversation and close the drawer.
  2. Reopen the AI Tutor drawer for the same question.
- **Expected Outcome**:
  - The drawer restores the exact scroll position where the user left off without snapping to top or bottom.

#### Scenario 7.4: OpenCode Go Subscription Channel
- **Action**:
  1. In **Settings** → **AI Tutor**, select provider `OpenCode Go`.
  2. Confirm the model defaults to `DeepSeek V4.1 Flash`, paste an OpenCode Go subscription key, and tap **Test AI Gateway Connection**.
  3. Open any question in **Practice** mode and send a prompt from the AI Tutor drawer.
- **Expected Outcome**:
  - The connection test reports a latency value instead of `MissingSessionID` or `Invalid credential`.
  - The streamed answer arrives over the OpenAI Chat Completions wire format at `https://opencode.ai/zen/go/v1/chat/completions`.
  - Every outbound request carries `x-opencode-session`, `x-opencode-client: cli`, and a unique `x-opencode-request`; the session identifier stays stable across turns in the same practice session.

---

### Suite 8: Collections & Bookmark Management

#### Scenario 8.1: Bookmark Toggle & Status Indicator
- **Action**:
  1. In Practice mode, tap the top bar **Bookmark** icon on Question 3.
  2. Tap the **Overview** icon to open the Question Grid.
- **Expected Outcome**:
  - Bookmark icon fills solid amber.
  - Question 3 in the grid overview highlights with an amber Marked badge.
  - The total count of Marked items updates in Book Detail.

#### Scenario 8.2: Custom Collections Creation & Question Assignment
- **Action**:
  1. In Practice mode bottom bar, tap the **Collections** icon (`Icons.bookmark_add_outlined`).
  2. Tap **+** and create collection `"Hard Math Problems"`.
  3. Check the collection checkbox for Question 3.
  4. Navigate to the **Collections** tab in the main navigation.
- **Expected Outcome**:
  - `"Hard Math Problems"` appears with item count `1`.
  - Tapping it opens **Collection Detail** listing Question 3.
  - Tapping **Practice Collection** starts a session focused exclusively on collected items.

---

### Suite 9: Study Records & Session Resumption

#### Scenario 9.1: Session Progress Resumption
- **Action**:
  1. In Practice mode, answer questions 1 through 5 of 20.
  2. Tap Back to return to Library.
- **Expected Outcome**:
  - The Library view displays a prominent **CONTINUE LEARNING** Hero banner at the top, showing the active book, mode, progress (`Question 6 of 20`), and a **Resume** call-to-action button.
  - Tapping **Resume** on the Hero banner jumps directly to Question 6 with previous answers intact.
  - The corresponding book card on the bookshelf displays updated progress indicators (`5/20 answered`).
  - The **Records** tab logs an active session with start time and relative timestamp ("Just now").

---

### Suite 10: Security & Destructive Data Management

#### Scenario 10.1: Secure Storage for API Keys
- **Action**:
  1. In **Settings** → **AI Tutor**, enter an API Key into the **API Key** field.
  2. Toggle password visibility eye icon.
  3. Terminate and restart the app.
  4. Return to **Settings** → **AI Tutor**.
- **Expected Outcome**:
  - The API Key remains masked with bullet characters when visibility is toggled off.
  - On restart, the key is securely decrypted from the platform keystore without data loss.

#### Scenario 10.2: Reset All Data & Cold Cleanup
- **Action**:
  1. In **Settings** → **Data & Storage**, tap **Reset All Data**.
  2. Confirm in the destructive dialog.
  3. Return to **Library**, **Records**, and **Collections**.
- **Expected Outcome**:
  - All books, sessions, answers, and collections are purged cleanly.
  - All tabs display their respective empty states without crashes or residual artifacts.

---

## 4. Exploratory Edge Cases & Stress Scenarios

| Test Case | Procedure | Expected Resilience Behavior |
| :--- | :--- | :--- |
| **Corrupted Zip File** | Attempt to import a non-zip file renamed to `.ezp`. | Graceful error SnackBar: `"Invalid package: data.json not found."` No crash, no database corruption. |
| **Rapid Double Tap** | Rapidly double tap choice cards or submit buttons. | Only the first tap registers. Duplicate submissions are debounced. |
| **Network Loss in AI Stream** | Disconnect Wi-Fi while AI Tutor is streaming tokens. | The stream aborts cleanly, saves the partial message marked as `(Stopped)`, and surfaces a user-friendly error card. |
| **Empty Blanks in Cloze** | Submit a cloze question with all blanks left empty. | The submit button remains disabled or warns the user without recording an empty crash. |
| **Extreme Screen Rotation** | Rotate tablet or fold/unfold foldable device during quiz. | Responsive layout adapts; PageView index and answered state remain stable. |

---

## 5. Backup, Restore & Upgrade Scenarios

### Scenario 5.1: Complete Backup Round-Trip

1. Import at least two `.ezp` packages with images.
2. Answer several questions in Practice and complete a Test.
3. Export a backup from **Settings → Data & Storage → Export Library Backup**.
4. Delete one book and reset another book's progress.
5. Restore the `.gotitbackup` file from **Restore from Backup**.
6. Verify the library, progress percentages, SRS due counts, collections, AI chat history, and package images match the pre-delete state.

### Scenario 5.2: Rejected Restore

1. Attempt to restore a truncated or renamed non-ZIP file with the `.gotitbackup` extension.
2. Verify a clear error appears and the existing library remains unchanged.

### Scenario 5.3: Schema Upgrade Preservation

1. Install a build using the previous schema version and create answers, SRS reviews, and a collection.
2. Install the new build without uninstalling.
3. Verify the app opens normally, the migration runs, and every row is still present.

### Scenario 5.4: Interrupted Import Reconciliation

1. Start importing a large package and terminate the process before completion.
2. Relaunch the app.
3. Verify no partial book, orphan package directory, or staging directory remains.

---

## 6. Linux Desktop & Wayland Verification

Run these scenarios on a real desktop session (both Wayland and X11) before
signing off a release that claims desktop support.

### 6.1 Cold Start and Data Location

1. Move any existing `~/.local/share/com.hihusky.gotit.dev/` aside.
2. Run `flutter run -d linux --flavor dev -t lib/main_dev.dart`.
3. Verify the window opens at 1280×800, cannot shrink below 900×600, and reaches
   the Library without a startup failure screen.
4. Verify `~/.local/share/com.hihusky.gotit.dev/db/quiz.db`, `packages/`, and
   `diagnostics/` are created, and no `quiz.db` appears in the working directory
   or `~/Documents`.
5. Launch the `prod` flavor and confirm it uses
   `~/.local/share/com.hihusky.gotit/` and never sees dev demo banks.

### 6.2 Wayland and Input

1. Confirm `XDG_SESSION_TYPE=wayland` and repeat the cold start.
2. Verify the header bar renders and the window moves/resizes.
3. In practice, verify Left/Right change questions, Space reveals a flashcard,
   and Escape leaves the session.
4. In a cloze or fill-in-the-blank question, verify arrow keys and Space edit the
   text instead of changing questions.
5. With fcitx5 and with ibus, verify Chinese candidate windows appear near the
   caret and committed text lands in the input field.
6. At 125% and 150% fractional scaling, verify text is not clipped and choice
   cards remain fully tappable.

### 6.3 Keyring Failure Is Explicit

1. Stop the Secret Service (`systemctl --user stop gnome-keyring-daemon` or the
   desktop equivalent), then launch the app.
2. Verify the startup failure screen explains the credential problem, Retry works
   after the keyring returns, and **Continue without AI** opens the app without
   ever storing a key in plaintext.

### 6.4 File Dialogs and Export

1. Import an `.ezp` package: verify a native GTK chooser appears without
   `zenity` installed.
2. Export a backup: verify a Save As dialog appears and the chosen path receives
   the `.gotitbackup` file; no share sheet is attempted.
3. Export diagnostics and verify the `.jsonl` file is written to the chosen path.
4. Restore the exported backup and verify the library round-trips.

### 6.5 Keyboard-Only Pass

1. Complete one practice session without touching the pointer.
2. Tab through the settings hub, open Practice & Feedback, and confirm the
   haptic toggle is absent on desktop.
3. Confirm focus is always visible and no `onLongPress`-only action is reachable
   exclusively by long-press.

---

## 7. Release Sign-Off Checklist

Before certifying a release candidate for production deployment, verify all gates:

- [ ] **Static Code Analysis**: `flutter analyze` returns `No issues found!`.
- [ ] **Automated Tests**: `flutter test` completes with a 100% pass rate (all suites green, including the settings hub navigation and AI Tutor sub-page suites).
- [ ] **Cold Start**: Clean app launch succeeds without unhandled exceptions or render overflow bars.
- [ ] **All 7 Question Types**: Verified interactive answering on all 7 built-in demo packages.
- [ ] **Audio & Haptics**: Ascending streak sounds (1~6), wrong buzzer, and confetti render without audio latency.
- [ ] **AI Tutor Integration**: Verified streaming generation, stopping, and ADR-0008 follow-or-pin scrolling.
- [ ] **Dark & Light Mode**: Verified visual contrast and typography across both modes.
- [ ] **Hardware Security**: Verified an API key persists through app restart, is absent from every SharedPreferences value, and survives provider switching without a plaintext copy.
- [ ] **Package Import**: Verified `.ezp` question banks import cleanly with image assets, duplicate imports are idempotent, and a corrupt archive leaves no book row.
- [ ] **Backup Round-Trip**: Export a `.gotitbackup`, mutate the library, restore the backup, and verify banks, answers, SRS state, collections, AI history, and package images are exactly restored.
- [ ] **Upgrade Preservation**: Install a previous schema build, create answer/SRS data, upgrade, and verify the migration preserves every row.
- [ ] **Localization**: Switch between System, English, and 中文; verify navigation, settings, practice, test, records, and dialogs update immediately.
- [ ] **Crash Recovery**: Force a startup secure-store/database failure and verify the retry screen appears without a white screen; verify a recorded diagnostic exists in the app support directory.
- [ ] **Flavor Purity & Coexistence**: Confirm `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) coexist with isolated data; confirm `prod` contains no demo banks, no QA seeding UI, and hides internal startup error details.
- [ ] **Release Signing**: Confirm the `prod` release AAB (`app-prod-release.aab`) is signed by the private release certificate and not `CN=Android Debug`.
- [ ] **Desktop Runtime**: On Linux, verify the composition root opens `db/quiz.db` under `~/.local/share/<application-id>/` and writes data only there.
- [ ] **Desktop Input**: Verify Left/Right/Space/Escape, native file dialogs, Save As export, the hidden haptic toggle, and Wayland plus X11 cold starts.
- [ ] **Desktop Flavor Isolation**: Verify `dev` and `prod` support directories are distinct and a `prod` launch contains no demo banks or QA controls.
