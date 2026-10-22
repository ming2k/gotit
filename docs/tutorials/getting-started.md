# Getting Started Tutorial

Welcome to **GotIt**! This tutorial walks you through installing the application, seeding sample question banks, studying in interactive practice mode, and taking a timed test.

---

## 1. Installation & Cold Start

Ensure you have the Flutter SDK installed on your workstation:

```bash
# Clone or navigate to the gotit project
cd gotit

# Fetch dependencies
flutter pub get

# Run on your connected device, emulator, or desktop
flutter run
```

---

## 2. Seeding Sample Question Banks

When you launch the app for the first time, your library will be empty:

1. Tap the **Settings** tab in the bottom navigation bar, then open **Data & Storage**.
2. Under **Sample Data & QA**, tap **Import 7 Built-in Demo Banks**.
3. Wait for the progress overlay to complete.
4. Tap the **Library** tab to return to the home screen.

You will see 7 sample question banks covering multiple-choice, true/false, fill-in-the-blank, cloze, flashcards, reading passages, and comprehensive exams.

---

## 3. Practice Mode

1. Tap *示例：单项选择题* to open its detail overview, then tap **Practice** (or tap the **···** quick-action menu on the card to start immediately).
2. Read the question stem and tap your chosen answer:
   - If correct, you will hear an ascending streak chime and see a confetti celebration.
   - If incorrect, you will see a red error shake animation and hear a gentle error tone.
3. Tap the **AI Tutor** button in the bottom navigation bar to open the AI companion drawer for personalized clarification.
4. Swipe horizontally or use the bottom navigation buttons to navigate between questions.

---

## 4. Timed Test Mode

1. From **Book Detail** (or via the **···** quick-action menu on the bookshelf), tap **Test**.
2. Notice the live timer counting upward in the app bar.
3. Answer each question in exam conditions without immediate answer reveal.
4. Tap **Submit** in the top bar to finish your exam.
5. Review your score percentage, time spent, and detailed question-by-question diagnostic report.

---

## 5. Next Steps

- [How to Create a Question Package](../how-to/create-a-quiz-package.md)
- [How to Configure AI Providers](../how-to/configure-custom-ai-provider.md)
- [SuperMemo-2 (SM-2) Scheduling Reference](../reference/srs-algorithm.md)
