# Manual Testing & Full-Stack Verification Guide

This document defines the comprehensive manual testing procedures, exploratory testing playbooks, and release verification checklists for **GotIt** — the native Flutter structured learning, question bank management, and practice application.

It ensures that developers, QA engineers, and release gatekeepers can verify end-to-end functionality, user experience ergonomics, tactile physics, audio/haptic feedback, and platform resilience from a clean cold start without synthetic test harnesses or internal backdoor bypasses.

---

## 1. Principles & Verification Invariants

Manual verification complements automated testing (`flutter test`, `flutter analyze`) by focusing on visual aesthetics, animation physics, acoustic timing, and gesture ergonomics that automated unit tests cannot evaluate:

1. **`[INV-VAL-01]` Real User Journey Parity**:
   All manual verifications must be performed directly through the public UI on a real mobile device, tablet, or simulator from a clean cold start. Using private mock overrides or test-only shortcuts during manual sign-off is strictly prohibited.
2. **`[INV-DB-01]` Relational Database Integrity**:
   The local SQLite database (`quiz.db`) enforces strict foreign keys (`PRAGMA foreign_keys = ON;`). Deleting a book must remove its nodes, live questions, practice records, stars and unfinished tests. Submitted tests retain their archived papers and associated assets.
3. **`[INV-REVIEW-01]` Review Membership**
   Quick actions use the latest graded practice answer still in effect for mistakes and explicit stars for favorites. Test submissions leave both sets unchanged.
4. **`[INV-SEC-01]` Hardware Keystore Protection**:
   Sensitive credentials (AI API keys) must be sealed using platform-native hardware keystores (Android KeyStore AES-GCM / iOS Keychain) via `SecretStore`. Keys must never be stored in plaintext preferences, backups, logs, or crash reports.
5. **`[INV-UI-01]` Tactile Physics & Feedback**:
   With motion enabled, choice cards scale on press and wrong submissions shake. Check streak sounds, haptics and optional confetti against the learner's settings.
6. **`[INV-AI-01]` ADR-0008 AI Tutor Scroll Discipline**:
   Conversations and starter prompts use 72% of the viewport with the keyboard closed. The first-use setup sheet fits its content. Messages follow chronological order with follow-or-pin scrolling during streaming.
7. **`[INV-KEY-01]` Critical UI Node Key Mounting**:
   All interactive, navigational, input, and dynamic list elements must mount explicit semantic Keys (governed by `AppKeys` in `lib/core/constants/app_keys.dart`). This ensures test automation harnesses (`WidgetTester.find.byKey`, integration tests) and DevTools inspectors can unambiguously locate and verify UI components without fragile text-matching or positional heuristics.

---

## 2. Environment Preparation & Clean Launch

### Prerequisites

- **Flutter SDK**: 3.50+ (Dart 3.14+).
- **Target Device or Simulator**:
  - Android Emulator (API 34+) or physical Android phone.
  - iOS Simulator (iOS 17+) or physical iPhone.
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
flutter analyze --fatal-infos
(cd packages/ezp && dart analyze --fatal-infos && dart test)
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
  - The bottom navigation bar renders three primary destinations **Library**, **Test**, and **Settings** in a compact 50 dp bar with no indicator pill — the selected destination is conveyed solely by its icon and label color.
  - In **`prod`**, the empty Library offers **Import from File (.ezp)**, **Restore from Backup** and **Where do I get a question bank?** Check that help scrolls at 2× text scale. No demo banks or QA controls appear.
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
  - Fresh banks show a title, chapter count and question count. A progress bar appears after the first saved answer.

#### Scenario 2.2: Duplicate Import Protection
- **Action**:
  1. In **Settings** → **Data & Storage**, tap **Import 7 Built-in Demo Banks** a second time.
  2. Return to **Library**.
- **Expected Outcome**:
  - The import completes without throwing primary key collision errors (`SQLITE_CONSTRAINT`).
  - The total number of books in the Library remains exactly 7 (duplicate packages are skipped gracefully inside database transactions).

#### Scenario 2.3: Manual File Picker Import
- **Action**:
  1. In the **Library** top bar, tap the **Import** icon (`AppIcons.importFile`).
  2. In the native file picker, select a valid `.ezp` file.
- **Expected Outcome**:
  - The package is unpacked, images are copied to `<app_doc_dir>/packages/<package_id>/`, and questions are committed into SQLite.
  - A confirmation SnackBar displays the imported package name.

---

### Suite 3: Question Types & Interactive Answering

#### Scenario 3.1: Single Choice Card & Tactile Physics
- **Action**:
  1. Open **Library**.
  2. Tap *示例：单项选择题* to start practice.
  3. Locate question: `"计算 $3^2 + 4^2$ 的值。"`.
  4. Press and hold option **A** ("16").
  5. Release on option **A**.
- **Expected Outcome**:
  - Each choice has a borderless surface. Holding a choice scales it down slightly.
  - After the save, **A** shows a red cross and the incorrect label, and **B** ("25") shows a green check and the correct answer label.
  - With motion enabled, the incorrect choice shakes. With reduced motion, the labels and icons remain visible without the shake or press animation.
  - With sound enabled, the app plays `wrong.mp3`. When the question has an explanation, it appears below the choices or behind the explanation button according to **Show Explanations**.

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
  - Streak audio and haptics follow the learner's settings.

#### Scenario 3.5: Reading Comprehension / Passage Sub-Questions
- **Action**:
  1. Open *示例：阅读理解* and tap **Practice**.
  2. Tap **Chapters** in the top bar. Check that *科普阅读* spans questions 1–4, *黑洞简介* spans 1–2 and *历史短文* spans 3–4.
  3. Tap *历史短文*, go back one question, then advance one question.
- **Expected Outcome**:
  - The parent passage text ("A black hole is a region of spacetime...") renders docked in a styled surface above the sub-question.
  - The first sub-question ("According to the passage, what can escape from a black hole?") displays choices below the passage.
  - Swiping to next question retains the passage context while updating the active sub-question.
  - The jump opens the Great Wall passage at 3 / 4. **Previous** returns to the black hole passage at 2 / 4 and **Next** crosses back to 3 / 4. The chapter list highlights the current chapter without a checkmark.

#### Scenario 3.6: Multi-select Choice
- **Action**:
  1. Open *综合测试题库* and tap **Practice**.
  2. Open **Chapters** and select *Section 2.1: 选择题 (Single & Multi-select)*.
  3. Navigate to `"以下哪些数是**质数**？（多选）"`.
  4. Tap **A** ("2"), advance with the arrow and return. Verify the selection, then tap **Check**.
  5. Choose **More options → Reset this question**. Tap **A** and **C**, toggle **B** twice and tap **Check**.
  6. Repeat with large text on a small phone and check reachability on a tall phone.
  7. In **Simulated Test**, select **A**, navigate away and back, deselect it, then choose **C** and **A** and submit the test.
- **Expected Outcome**:
  - In practice, page between short questions with two, four and five choices. The prompt starts 20 dp below the progress bar. The choice section follows within 24–72 dp. Spare space stays below the content. Check that selecting answers and revealing an explanation preserve the positions of the options. Long prompts and choices scroll together above the fixed action bar. The whole row responds to taps, with a checkmark and updated selection count.
  - **Check** stays disabled until a choice is selected. Leaving the question preserves the ungraded draft across round resumes.
  - Step 4 locks the choices. **A** shows a green check and **C** shows an amber missed state. The summary identifies **C** as missed. TalkBack or VoiceOver announces the selection and result of each choice.
  - Step 5 grades **A** and **C** as correct. The page waits for **Next** even with **Auto Advance** enabled. On the last question the primary button opens **Summary** for a completed round or **Overview** if questions remain.
  - In a simulated test each toggle updates the response without revealing the result. Clearing every choice restores the unanswered state. There is no per-question **Check**. The submitted review shows `A, C`.

#### Scenario 3.7: Reading and quick practice

1. Enable **Auto Advance** and **Show Explanations**. Correctly answer a single-answer question with an explanation. Confirm the page stays open for reading.
2. Disable **Show Explanations** and correctly answer another single-answer question. With no interaction, expect the next question after about 900 ms.
3. Repeat while scrolling, opening the explanation or entering the AI tutor. Verify the question stays in place.

#### Scenario 3.8: Practice images and spacing

1. Open *综合测试题库* in practice and use **Overview** to jump to question 5. Check the SVG in light and dark mode. The green circle, red star, gold rectangle and labels must render.
2. Scroll if needed and check that **D** is fully visible above the fixed controls. Select **B** and verify it is correct.
3. Jump to question 10. Check that the page opens at the top and the choices follow the short prompt. All four choices should be reachable on a phone at normal text size.
4. Repeat with a short multiple-choice question in a simulated test. Check the same prompt and choice spacing above the fixed navigation buttons. At 2× text scale, scroll to the final option and verify the buttons remain fixed.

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
  - Confetti is off by default. Enable **Confetti Celebration** in **Practice & Feedback** and answer correctly again. A single burst stays within the leading edge of the bottom button for less than half a second. Changing pages clears it immediately. System reduced motion suppresses it.
  - The thin neutral progress bar follows the question number. With reduced motion enabled it updates immediately.

#### Scenario 4.2: Streak Reset on Error
- **Action**:
  1. After achieving a streak of 6, deliberately choose an incorrect answer on question 7.
- **Expected Outcome**:
  - Wrong audio effect (`wrong.mp3`) plays.
  - Standard and Gentle modes request one selection click. The question stays visible.
  - Streak counter resets to 0.
  - Answer a fresh question correctly and listen for `streak_1.mp3`.

#### Scenario 4.3: Practice Haptics

Use physical Android and iOS phones with system haptics enabled. Record the device and OS version. Check timing by feel because motor response varies across devices.

1. Open **Settings → Practice & Feedback → Haptic Feedback** and select **Standard**. Enable ascending pitch and sound effects.
2. Toggle a star, then select and deselect a multiple-choice option. Each change gives one selection click. A single-choice tap or a manual submission gives only the grading pattern.
3. Start a new practice session. Answer ten fresh questions correctly. Expect one light impact on ordinary answers. On the third and sixth answers, expect a click followed by a light and medium impact respectively. On the tenth, expect a click, light impact and medium impact with `milestone.mp3`. The service schedules pulses 70 ms apart.
4. Answer a fresh question incorrectly, reset it and answer correctly in the same round. Expect ordinary correct feedback. Miss a second question and open **Mistakes** from Library. Correct it there and expect a light then medium impact with `recovered.mp3`. This pattern takes priority over streak rewards.
5. Disable sound and repeat. Confirm the patterns still play. Switch questions immediately after grading or send the app to the background and check that pending pulses stop.
6. In **Gentle**, verify one light impact for a correct answer and one click for an error. Selection changes and stars stay silent. In **Off**, verify no practice haptics even with sound enabled. Restart and verify the chosen mode persists.

---

#### Scenario 4.4: Practice completion and flashcards

1. On a fresh mixed bank, answer one choice correctly and reveal one card. Verify two studied items and 100% graded accuracy in Library and Book Detail. Check that the overview marks the card viewed. A card-only bank should omit accuracy.
2. Type a fill-in response, change questions, then return. Verify that the text survives and no result appears until explicit submission. Check with the keyboard visible at 2× text scale in both languages.
3. Complete the scope with at least one wrong answer. Read the last explanation before opening **Summary**. Verify the summary covers every saved result in this round, including work from before a restart.
4. With two mistakes, choose **Retry mistakes from this round** from the last question. Check that the first question matches its number. Correct it and leave the second unanswered. Only the second mistake should remain under **Quick Actions → Mistakes** for this pair.

### Suite 5: Practice and Test Isolation

1. Answer a practice question incorrectly and star it.
2. Submit a simulated test containing the same question with the correct answer.
3. Verify that test history shows the correct response and the practice question still appears in both **Mistakes** and **Starred**.

---

### Suite 6: Timed Test Mode

#### Scenario 6.1: Exam Flow, Timer & Submission
- **Action**:
  1. Open **Test**. Choose a bank and a chapter using the two bottom sheets. Dismiss a sheet and verify the selection stays unchanged. Switch banks and check that the scope returns to the whole book. Select a question count and tap **Start Test**.
  2. Observe the top bar timer ticking `00:01`, `00:02`, etc.
  3. Jump to another question using the grid. Confirm the progress bar stays empty. Answer half the questions and verify the bar fills halfway. Responses must give no indication of correctness before submission.
  4. Tap **Submit** in the top bar.
  5. Confirm submission in the dialog.
- **Expected Outcome**:
  - Timer stops immediately.
  - Test Results screen displays:
    - Accuracy percentage (Green if $\ge 60\%$, Red if $< 60\%$).
    - Assessment message ("Passed!" or "Needs more practice").
    - A segmented bar with counts for correct, wrong and unanswered questions. When answers are wrong, the practice action appears above the question review.
    - Time spent formatted as `MM:SS`.
    - Collapsible Question Review list detailing every question, your selected answer, the correct answer, and full explanations.

---

### Suite 7: AI Tutor Companion Drawer (ADR-0008)

#### Scenario 7.1: Open AI Tutor & Viewport Preservation
- **Action**:
  1. Configure a provider or use the offline tutor in a development build. In Practice, tap the sparkle icon in the bottom action bar.
- **Expected Outcome**:
  - A companion drawer uses 72% of the viewport with the keyboard closed. When the keyboard opens, the drawer grows by the keyboard inset up to the top safe area.
  - The top 28% of the screen remains visible with the keyboard closed. Closing the drawer returns to the same question and scroll position.

#### Scenario 7.2: Token Streaming & Follow-or-Pin State Machine
- **Action**:
  1. Configure a valid API Key in **Settings** → **AI Tutor** (or use Mock provider).
  2. Send a prompt: `"Explain why choice B is correct in detail."`.
  3. While tokens stream into the chat window, drag the chat list upward to read earlier message history.
- **Expected Outcome**:
  - When user drags upward, the drawer immediately triggers **Detached Pin Mode**:
    - Viewport scrolling locks in place; earlier messages remain stationary without jitter.
    - New tokens continue generating silently below the viewport.
    - A floating circular **Jump to latest** button appears centred at the bottom of the conversation.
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

#### Scenario 7.5: Turn Lifecycle States (ADR-0020)
- **Action**:
  1. Remove the API key in **Settings** → **AI Tutor**, then open the AI Tutor drawer.
  2. Restore a valid key, select a reasoning model (e.g. `Gemini 4 Neon`), and tap **Explain it**.
  3. Tap **Stop** while the status reads `Reasoning…`, then send another prompt and tap **Stop** after some answer text has appeared.
  4. Enter an invalid API key and send a prompt.
- **Expected Outcome**:
  - Without a key or prior messages, a short setup sheet offers **Add API key** and Close. It has no model picker, session controls or composer. Verify that adding a key and immediately returning opens the starter prompts without sending a request.
  - Remove the key after a conversation. Reopen that question and verify the history is still readable. Delete the last conversation and check that the short setup sheet returns.
  - The status line progresses `Connecting…` → `Reasoning…` → streamed text; the new-session, delete, and session-tab controls are disabled until the turn ends.
  - Stop while reasoning, then repeat after text appears. The first case keeps the prompt. The second also keeps the partial text ending in `(Stopped)`. Both offer **Regenerate**. Disconnect the network and regenerate. The previous text must remain. Reconnect and retry. A successful reply replaces the earlier attempt without duplicating the prompt.
  - In new chats, compare the quick prompts before submission, after a correct answer, after a mistake and after missing a correct option. **Explain it** comes first by default. Check the passage prompt with stem context enabled and disabled. Long-press a prompt to read the message without sending it.
  - Tap **Edit**. Add a prompt, move it to the top and hide one built-in prompt. Return to the chat and verify the visible actions and their order. Restart the app and check **Settings → AI Tutor → Quick prompts**. Cancel a reset, verify your changes remain, then confirm a reset and verify the original actions return. Editing should send no messages.
  - An invalid key shows `The AI request failed: HTTP 401: …` with the provider's own reason in a red card and a **Retry** button; the error text is never sent back to the model on the next turn.

#### Scenario 7.6: Unified Reasoning Setting (ADR-0020)
- **Action**:
  1. In **Settings** → **AI Tutor**, select `Google AI Studio` → `Gemini 4 Neon`.
  2. Switch to `OpenCode Go` → `DeepSeek V4.1 Flash`, then to `Custom Gateway` → `GPT-4o`.
- **Expected Outcome**:
  - The page opens directly on **Connection** (no provider summary card) and shows no "Thinking Mode" wording.
  - `Gemini 4 Neon` shows one **Reasoning** row with `Auto · Low · Medium · High`; `Auto` is selected on a fresh install.
  - `DeepSeek V4.1 Flash` offers `Auto · Low · High` only; `GPT-4o` (a non-reasoning preset) shows no Reasoning row.

---

### Suite 8: Library quick actions and round history

#### Scenario 8.1: Live review rounds sync pending items and keep answered work

1. Star three questions in whole-bank practice (`Q1`, `Q2`, `Q3`). In **Library**, long-press the bank and tap **Starred**. Check the round contains three questions and starts with zero studied.
2. Answer `Q1` and unstar `Q1`, then move to `Q2` without answering it. Return to **Library** and whole-bank practice: unstar `Q2` (untouched) and star a fourth question `Q4`.
3. Terminate the app and relaunch, or return to **Library** and resume **Starred**. Verify the active starred round retained answered `Q1`, dropped untouched unstarred `Q2`, appended newly starred `Q4` (`Q1`, `Q3`, `Q4`), and kept the bookmark on the next surviving question (`Q3`).
4. Remove the remaining stars (`Q3`, `Q4`) while leaving them untouched and return to **Library**. Verify the round auto-completes with only answered `Q1` (`1 / 1`) in **History**, leaving no stale active starred round. Starting a fresh starred round requires adding a star again.
5. Repeat with **Mistakes**: answer one mistake, fix another untouched mistake in whole-bank practice, and create a new mistake in whole-bank practice. Verify the active mistakes round keeps the answered mistake, drops the fixed untouched mistake and appends the new mistake without changing the whole-bank round's recency order.
6. From **History**, choose **Repeat same questions** on an earlier starred round after removing a star. Verify the repeated paper stays fixed with its original questions even while live stars are empty.

#### Scenario 8.2: Correcting mistakes and previewing history

1. Answer a question incorrectly in whole-bank practice and star it. In **Library**, open the bank’s quick actions and tap **Mistakes**. Check that the earlier choice and solution stay hidden until submission.
2. Answer correctly and verify the current response, solution and prior response. Return to Library. The question leaves pending mistakes and stays starred. Check the original round still shows the wrong response.
3. Tap the eye icon beside **Mistakes** in quick actions. Verify the corrected question appears with both responses and their source rounds. Browsing changes neither progress nor the active practice position.
4. Repeat with a test submission. Check that the grade affects only the test paper.

#### Scenario 8.3: Repeat, compare and archive

1. Complete a round with two wrong answers. From **History**, repeat the same questions. Correct one mistake and change a formerly correct answer to a wrong one. Verify the comparison shows one correction and one new mistake.
2. Change the starred selection between two starred rounds. Use a different selection of the same size. Verify the history omits the percentage comparison unless an earlier round contains exactly the same questions.
3. Start a round and answer one question. In **In progress**, choose **End round** and cancel. Verify that continuation still works. Confirm ending, then review the archived partial round in **History**. Check that earlier answers and stars remain available.
4. Check every action in English and Chinese at 2× text scale on a compact phone. With TalkBack or VoiceOver, listen for the scope, progress, preview and continuation actions.

#### Scenario 8.4: Undo a submission without changing earlier rounds

1. In a fresh copy of *示例：单项选择题*, star the first question from Scenario 3.1, choose **A** and use **More options → Reset this question** twice. Restart and resume. Check that the question is unanswered, the star remains and the round shows zero studied. Check that neither **Mistakes** nor its preview includes the question.
2. Choose **B**. Verify that the page shows no **Previous answer**. Complete the round, then choose **Repeat same questions** in **History**.
3. Choose **C** on the same question, reset it and restart. Confirm the second round still needs an answer. Choose **B**. Verify that **Previous answer** shows the first round’s **B** and that the summary records no correction for this question.
4. Open the bank preview. Verify the question has exactly two responses, both **B**. Repeat the check after the backup round-trip in Scenario 5.1.

#### Scenario 8.5: Keep a review draft when the original mistake is undone

1. In a fresh copy of *综合测试题库*, open the multi-select question in Scenario 3.6 during whole-bank practice. Submit only **A**. From **Library**, open **Mistakes**, select **C** and leave without checking it.
2. Resume the whole-bank round through **In progress** and reset that question. Restart. Check that the question no longer qualifies for mistake preview.
3. Resume the **Mistakes** round through **In progress**. Check that **C** remains selected. Add **A** and submit. Verify the response has no **Previous answer** and the whole-bank question remains unanswered.

---

### Suite 9: Session Resumption & Test History

#### Scenario 9.1: Scoped Resume Positions

1. In whole-bank practice, answer questions 1 through 5 of 20, navigate to question 6 and go back.
2. Open question bank details, choose **Chapters**, start a chapter round, answer its first question and go back.
3. Open **In progress**. Check that the two rounds have their own question counts and positions. Resume the entire bank and verify it opens at question 6 with five studied.
4. In the top bar, tap **Chapters** and choose the same chapter. Check that the counter shows its first question out of 20 and the round still has five studied. Leave practice and resume the whole bank at that question.
5. Resume the separate chapter round through **In progress**. Verify its position and saved answer. Start a new whole-bank round after confirmation and check that the chapter remains active.

#### Scenario 9.2: Deferred Grading and Test History
- **Action**:
  1. Start a test with blanks. Type an answer and use the question map without pressing Done. Return and check the text. Clear it and check that the answered count drops. Enter another answer.
  2. Background the app for a minute and return. Elapsed time should exclude the minute away. Use Back and cancel. Use Back again and choose **Save and exit**.
  3. Restart GotIt and choose **Test → In progress → Resume test**. Verify the same question order, text, position and time. Edit a response and submit directly. The latest edit must determine the result.
  4. Tap **Practice Mistakes** with at least one wrong answer, return to **Test** and reopen the submitted paper in history.
  5. Start another paper in that scope and save it. Check that a second paper cannot replace it. Cancel a discard, then confirm discard and check that the submitted paper is still available.
- **Expected Outcome**:
  - The unfinished paper changes neither the Library progress nor **Mistakes**.
  - The submitted test shows its score and offers **Practice Mistakes**, which opens only the questions answered incorrectly in that attempt. Verify that unrelated practice mistakes and skipped test questions are absent.
  - **Test History** lists the submitted test with its score, date, correct count, and duration, and reopens the full results, including unanswered questions.

#### Scenario 9.3: Test Tab Navigation and History Deletion
- **Action**:
  1. Open the **Test** tab, pick a question count, and tap **Start Test**.
  2. Tap the `1 / N` header under the progress bar, then pick a later question in **Question Map**.
  3. Answer one question, **Submit**, and tap **Done**.
  4. Swipe the new history row to the left and confirm.
  5. Run and submit another test, open its history row, and tap the delete action in the app bar.
- **Expected Outcome**:
  - The Test hub has equal top and bottom spacing, and **Test History** shows no icons: an empty history is text only.
  - The question map marks answered questions and the current one, and jumps straight to the picked question.
  - The bottom bar shows equal-width **Previous** and **Next** buttons; on the last question **Next** becomes **Submit**.
  - Both delete paths ask for confirmation, remove the record, and return the hub to **No tests yet**.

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

#### Scenario 10.2: Individual bank deletion

1. On a disposable bank, try swiping its Library card and open its quick actions. Check that neither offers deletion.
2. Open the bank's details menu and choose **Delete Question Bank**. Verify the dialog names the bank. Cancel and check that every round remains accessible.
3. Repeat and confirm. Verify the bank disappears from the Library and submitted test papers remain readable.

#### Scenario 10.3: Reset All Data & Cold Cleanup
- **Action**:
  1. In **Settings** → **Data & Storage**, tap **Reset All Data**.
  2. Confirm in the destructive dialog.
  3. Return to **Library** and verify the bank list is empty.
- **Expected Outcome**:
  - All books, sessions, answers, test history, and stars are purged cleanly.
  - All tabs display their respective empty states without crashes or residual artifacts.

---

## 4. Exploratory Edge Cases & Stress Scenarios

| Test Case | Procedure | Expected Resilience Behavior |
| :--- | :--- | :--- |
| **Corrupted ZIP file** | Import a non-ZIP file renamed to `.ezp`. Repeat in the other language. | A localized message suggests getting another copy or asking the author to validate the package. The library stays unchanged. |
| **Invalid answer field** | Import a bank whose manifest references a missing choice key. | Check that the feedback identifies the answer field and gives a localized correction. The library stays unchanged. |
| **Rapid Double Tap** | Rapidly double tap choice cards or submit buttons. | Only the first tap registers. Duplicate submissions are debounced. |
| **Network Loss in AI Stream** | Disconnect Wi-Fi while AI Tutor is streaming tokens. | The stream aborts cleanly, keeps the partial answer as a normal reply, and shows an error card with a **Retry** button that replaces both. |
| **Empty Blanks in Cloze** | Submit a cloze question with all blanks left empty. | The submit button remains disabled or warns the user without recording an empty crash. |
| **Extreme Screen Rotation** | Rotate tablet or fold/unfold foldable device during quiz. | Responsive layout adapts; PageView index and answered state remain stable. |

---

## 5. Backup, Restore & Upgrade Scenarios

### Scenario 5.1: Complete Backup Round-Trip

1. Import at least two `.ezp` packages with images.
2. Answer several questions in Practice and complete a Test.
3. Save an unfinished test. Export a backup from **Settings → Data & Storage → Export Library Backup**. Dismiss the share sheet and check that the app reports cancellation or an unconfirmed handoff. Retry, save and verify the actual file in the destination.
4. Delete one bank and clear the study records of another.
5. Choose **Restore from Backup**, then cancel during validation. Verify that the current library remains unchanged. Repeat and allow installation. During installation verify that Back, tab switching and reset cannot interrupt the operation.
6. Verify the library, rounds, drafts, answer timelines, stars, unfinished and submitted papers, AI history and package images match the pre-delete state. Check every previously opened tab for stale records.
7. On a clean installation repeat the restore from the empty Library. Check the same replacement warning and results.

### Scenario 5.2: Rejected Restore

1. Attempt to restore a truncated or renamed non-ZIP file with the `.gotitbackup` extension.
2. Verify a clear error appears and the existing library remains unchanged.

### Scenario 5.3: Schema Upgrade Preservation (v1–v5 → v6)

1. Install a 1.0.x build (schema v1). Answer several questions, bookmark one question, add a different question to a collection, practice part of a collection, and submit a simulated test.
2. Install the new build without uninstalling.
3. Verify the app opens normally and every answer, submitted test, and AI chat is still present.
4. Verify both the bookmarked and the collected question appear under **Quick Actions → Starred**, and the Library card's answered count matches the questions actually answered.
5. Verify the whole-book practice position resumes where it was; the collection's practice position is no longer offered.
6. Delete the source book and verify the submitted test remains readable in **Test History** with its archived questions intact.
7. Repeat the upgrade with a v4 library containing active whole-bank and chapter positions. Check that the existing scopes show round 1 and retain their positions. The next round should be numbered 2 and start at zero progress. A bookmark with no saved answers should show a compact card without a progress bar.
8. Reopen the upgraded library twice. Check each original response appears only once in preview and no extra round appears.
9. In a v5 library, miss two fresh questions and reset both. Answer only the second correctly. Save a library backup and a single-bank backup. Upgrade the installation. Verify the first question is unanswered, the second has one correct response in preview and neither appears in **Mistakes** or its preview. Restart and check again.

### Scenario 5.4: Restore an Older Backup

1. With a 1.0.x build (schema v1), export a backup that includes a bookmarked question.
2. On the new build, restore it from **Settings → Data & Storage → Restore from Backup**.
3. Verify the restore succeeds, and the bookmarked question appears under **Quick Actions → Starred**.
4. Verify a backup produced by a newer build is rejected with a message asking to update the app, and the library is unchanged.
5. Restore each v5 backup from Scenario 5.3 to a clean test installation. Check the same responses, counts and bookmark as after the in-place upgrade.

### Scenario 5.5: Interrupted Import Reconciliation

1. Start importing a large package and terminate the process before completion.
2. Relaunch the app.
3. Verify no partial book, orphan package directory, or staging directory remains.

---

### Scenario 5.6: Move one bank with progress

1. In a disposable library, start rounds in two banks. Leave a multi-select draft, star a question, save a test and open a tutor conversation in the first bank.
2. In Library, open that bank’s quick actions. Choose **Export bank and progress**, check the privacy notice, and cancel. Repeat and save to Files. Verify the same action in the details menu.
3. On another device with an unrelated bank, choose **Settings → Data & Storage → Restore from Backup**. Select the file. The confirmation should name only the incoming bank.
4. Confirm. Check the original bank on the destination still has its assets and progress. Verify the imported bank’s draft, bookmark, stars, test, images and conversation.
5. Change an answer on the destination, restore the same file and cancel the replacement. Check the new answer remains. Repeat and explicitly confirm replacement. Verify only the selected bank reverts.
6. Repeat the confirmation checks in English and Chinese at 2× text size on a compact screen. Check the complete library backup still asks to replace the whole library.
7. Repeat with a text-only bank. Close the app completely after recovery, open it twice and verify the bank, answers and bookmark each time.

### Scenario 5.7: Upgrade an existing production installation

1. Install the previous signed release on a dedicated test device. Import the comprehensive package from Files. Answer the first question incorrectly, star the first two questions and leave the second open. Return to Library and record the displayed counts.
2. Save a library backup outside the app and verify the destination. Install the candidate over the previous version with the same signing identity. Keep all app data.
3. Resume from Library if necessary. Confirm question 2, the diagram, both stars, one answer and one pending mistake. Preview the first question and verify its previous answer. Restart and check those values again.
4. On another disposable device, repeat with low free space. If the upgrade cannot finish, verify the app offers a retry. Free space outside the app, retry and compare the same records. Repeat with process termination during an upgrade of a large library.
5. If an issue appears after migration, test a repair build that supports the upgraded schema. Keep the original installation intact. Follow the [rollout guide](build-and-release.md#rolling-out-schema-6).

### Scenario 5.8: Privacy and AI sharing

1. In **Settings → Privacy & Data**, check the diagnostic behavior matches the installed build. Verify the controls in English and Chinese at 2× text size.
2. Configure a test provider using a test account and nonpersonal content. Open a question, enter a message and cancel at the sharing prompt. Verify the draft remains and the provider received no message.
3. Confirm the displayed destination. Send a test message. Use the lock control to withdraw permission. Confirm a new send needs permission again. Repeat after changing endpoints and reopening practice.
4. Repeat from a test result. Confirm the recipient before sending and check that the question details match the selected context.

## 6. Release Sign-Off Checklist

Before certifying a release candidate for production deployment, verify all gates:

- [ ] **Static Code Analysis**: `flutter analyze --fatal-infos` and `(cd packages/ezp && dart analyze --fatal-infos)` return zero issues.
- [ ] **Automated Tests**: `flutter test` and `(cd packages/ezp && dart test)` complete with a 100% pass rate, and `tool/check_release_readiness.sh --tag vX.Y.Z` passes.
- [ ] **Cold Start**: Clean app launch succeeds without unhandled exceptions or render overflow bars.
- [ ] **All 6 Question Types (7 Demo Packages)**: Verified interactive answering on all 7 built-in demo packages covering multiple choice (single and multi-select), true/false, fill-in-the-blank, cloze, flashcards, and passages.
- [ ] **Audio & Haptics**: Check ascending streak sounds (1–6), the short error tone and the optional button celebration.
- [ ] **AI Tutor Integration**: Verified sharing and withdrawal in scenario 5.8, streaming, stopping and ADR-0008 follow-or-pin scrolling.
- [ ] **Dark & Light Mode**: Verified visual contrast and typography across both modes.
- [ ] **Hardware Security**: Verified an API key persists through app restart, is absent from every SharedPreferences value, and survives provider switching without a plaintext copy.
- [ ] **Package Import**: Verified `.ezp` question banks import cleanly with image assets, duplicate imports are idempotent, and a corrupt archive leaves no book row.
- [ ] **Review loop** requires Scenarios 8.1–8.5 and 9.1–9.2 to pass. Live review rounds retain drafts and answered work. Fixed repeats preserve their original papers. Reset withdraws only the current answer. Correcting a mistake removes it from pending mistakes. Resume positions stay independent and tests grade only on submit.
- [ ] **Backup Round-Trip**: Export a `.gotitbackup`, mutate the library, restore the backup, and verify banks, answers, starred questions, test history, AI history, and package images are exactly restored.
- [ ] **Upgrade preservation** requires Scenarios 5.3, 5.4 and 5.7 to pass. A v1 database and backup upgrade to v6 with bookmarks, stars and submitted test papers preserved. Reset answers remain excluded after upgrading the previous signed release and restoring its backups.
- [ ] **Localization**: Switch between System, English, and 中文; verify navigation, settings, practice, review, test, and dialogs update immediately.
- [ ] **Crash Recovery**: Force a startup secure-store/database failure and verify the retry screen appears without a white screen; verify a recorded diagnostic exists in the app support directory.
- [ ] **Flavor Purity & Coexistence**: Confirm `dev` (`com.hihusky.gotit.dev`) and `prod` (`com.hihusky.gotit`) coexist with isolated data; confirm `prod` contains no demo banks, no QA seeding UI, and hides internal startup error details.
- [ ] **Release Signing**: Confirm the `prod` release AAB (`app-prod-release.aab`) is signed by the private release certificate and not `CN=Android Debug`.
