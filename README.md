# GotIt

A cross-platform native Flutter application for structured learning, question bank management, and spaced repetition (SRS).

## Key Features

- **Local-First & Offline Capable**: SQLite persistence with exact relational schema matching for packages, chapters, questions, answers, and study sessions.
- **Rich Question Types**:
  - Single / Multiple choice questions with tactile cards and instant verification feedback.
  - 3D physical flip flashcards.
  - Fill-in-the-blank & cloze questions with automatic answer comparison.
  - Reading comprehension & passage questions with parent context preservation.
- **Spaced Repetition System (SRS)**: Built-in SM-2 scheduling algorithm with intervals, ease factor adaptation, and review states (New, Learning, Review, Relearning).
- **Gamified Audio & Haptic Feedback**: Ascending streak sound effects, custom vibrations, and confetti celebration on correct answers.
- **AI Tutor Companion**: 70% viewport companion drawer supporting modern OpenAI Responses API, Google Gemini, and OpenAI chat completions streaming protocols with question-aware context injection.
- **Study Modes**:
  - **Practice Mode**: Flexible interactive learning with chapter filtering, bookmarking, and instant explanations.
  - **Test Mode**: Simulated exam mode with customizable question counts and timer.
  - **Preview Mode**: Read-only browsing with answers and explanations revealed.
- **Package Management**: Import question banks from `.ezp` (Easy Quiz Package) files with image asset extraction.
- **Built-in Demo Packages**: Instant one-click seeding in Settings for all 7 reference question types.

## Getting Started

### Prerequisites

- Flutter SDK 3.47+ (Dart 3.13+)
- Android SDK 34+ / iOS 15+ / Desktop

### Run

```bash
flutter pub get
flutter run
```

### Test

```bash
flutter test
flutter analyze
```
