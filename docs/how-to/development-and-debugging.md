# How to Develop and Debug GotIt

This guide explains how to set up your development environment, run the app with live hot reload, debug interactively, inspect widgets and network streams, and execute tests in **GotIt**.

---

## 1. Prerequisites & Environment

Ensure you have the Flutter SDK installed on your system:

```bash
flutter --version
# Recommended: Flutter 3.47+ / Dart 3.13+
```

Verify your platform toolchains:

```bash
flutter doctor
```

---

## 2. Quick-Start Development Script

The repository includes a unified developer script `./scripts/dev.sh` located in the project root:

```bash
cd gotit

# 1. Run all static linter checks and tests
./scripts/dev.sh check

# 2. Run the application in interactive development mode
./scripts/dev.sh run
```

---

## 3. Interactive Hot Reload Workflow

When running via `./scripts/dev.sh run` or `flutter run`, the terminal terminal session connects directly to the Dart VM:

| Key | Action | Description |
| :--- | :--- | :--- |
| `r` | **Hot Reload** | Sub-second stateful code update without resetting current screen state. |
| `R` | **Hot Restart** | Re-runs `main()`, rebuilding application state and services. |
| `p` | **Toggle Layout Paint** | Overlays visual widget bounding boxes, padding, and alignments. |
| `o` | **Toggle Platform** | Switches simulated platform behavior between Android and iOS. |
| `b` | **Toggle Brightness** | Toggles platform brightness (Light / Dark). |
| `w` | **Widget Hierarchy Dump** | Dumps the active widget tree to stdout. |
| `q` | **Quit** | Gracefully disconnects and stops the running process. |

---

## 4. IDE Debugging (VS Code & Android Studio)

### Visual Studio Code
1. Open the `/data/projects/gotit` folder in VS Code.
2. Install the **Flutter** and **Dart** extensions from the Extensions marketplace.
3. Open `lib/main.dart` or any screen file.
4. Press `F5` (or go to **Run and Debug** and select **GotIt (Debug)**).
5. Set breakpoints by clicking the margin next to line numbers. Execution will pause when breakpoints are reached, allowing live variable inspection and step-by-step stepping.

### Android Studio / IntelliJ
1. Open the project folder in Android Studio.
2. Ensure the Flutter plugin is activated.
3. Select your target device from the top toolbar dropdown.
4. Click the green **Debug** bug icon (`Shift + F9`).

---

## 5. Flutter DevTools Integration

Flutter DevTools provides comprehensive performance, widget tree, network, and memory profiling:

```bash
# Launch DevTools standalone or via browser
./scripts/dev.sh devtools
```

Or while the app is running in debug mode, open the DevTools URL printed in your terminal:
- **Flutter Inspector**: Live visual tree navigation, select widget mode, and layout flex inspection.
- **Network Profiler**: Inspect HTTP and SSE streaming traffic (validating OpenAI and Google Gemini token streams).
- **Memory Profiler**: Detect memory leaks or unreleased image decoders.
- **Logging View**: Real-time console and SQLite query logs.

---

## 6. Test-Driven Development (TDD)

Run fast hermetic tests directly from your terminal:

```bash
# Run the entire test suite
./scripts/dev.sh test

# Run a specific test file
flutter test test/srs_service_test.dart

# Run tests matching a specific name pattern
flutter test --name "SM-2"
```

Because `test/` leverages `sqflite_common_ffi`, database operations run completely in-memory on desktop without requiring an Android emulator or device attached.

---

## 7. Immediate In-App QA Seeding

During manual testing or UI development:
1. Open the running app.
2. Go to **Settings** -> **Sample Data & QA**.
3. Tap **Load Built-in Demo Packages**.
4. The database is instantly populated with 7 question banks covering all question formats (Single Choice, Multi-blank Cloze, 3D Flashcards, LaTeX formulas, Reading passages), enabling instant functional verification.
