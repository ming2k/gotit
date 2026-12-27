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

# Run the development build (com.hihusky.gotit.dev, auto-seeds demo banks)
flutter run --flavor dev -t lib/main_dev.dart

# Or run the pure production build (com.hihusky.gotit, clean library)
flutter run --flavor prod -t lib/main_prod.dart
```

---

## 2. Seeding Sample Question Banks (`dev` Flavor)

When you launch the `dev` flavor for the first time, the 7 sample question banks are automatically imported on startup. If you reset the database and want to re-seed them manually:

1. Tap the **Settings** tab in the bottom navigation bar, then open **Data & Storage**.
2. Under **Sample Data & QA**, tap **Import 7 Built-in Demo Banks**.
3. Wait for the progress overlay to complete.
4. Tap the **Library** tab to return to the home screen.

On an empty production Library, use **Import from File (.ezp)** to load a bank. Open **Where do I get a question bank?** for file preparation help. To recover existing progress, use **Restore from Backup** with a `.gotitbackup` file. Confirm only if you want to replace all local records, including any remaining test history.

In the development build you will see 7 sample question banks covering multiple-choice, true/false, fill-in-the-blank, cloze, flashcards, reading passages, and comprehensive exams.

---

## 3. Practice Mode

1. Tap *示例：单项选择题* to start practice or resume your last session.
2. Read the question stem and tap your chosen answer:
   - A correct answer shows a green checkmark. You can turn on **Confetti Celebration** in **Practice & Feedback** for a brief effect inside the **Next** button.
   - If incorrect, you will see a red error shake animation and hear a gentle error tone.
3. Tap the **AI Tutor** action in the practice toolbar to open the companion drawer for personalized clarification.
4. Swipe horizontally or use the bottom navigation buttons to navigate between questions. Practice keeps unsubmitted text and multiple selections while the screen stays open. Submit to record a grade.
5. Finish the remaining questions and open **Summary**. Review the answers you submitted this round. Choose **Retry mistakes from this round** to work on them again. Your old mistakes stay available until you submit replacements.

Revealing a flashcard counts toward progress. Only graded answers contribute to accuracy. A star can appear alongside any result.

---

## 4. Timed Test Mode

1. Open the **Test** tab. Pick a book, scope and question count, then tap **Start Test**.
2. Notice the live timer counting upward in the app bar.
3. Type an answer or select choices. You can change questions without pressing Done. Clearing every blank marks the question unanswered.
4. Go back and choose **Save and exit**. Under **In progress**, tap **Resume test**. The same questions, answers and position return. Time spent away from the app does not count.
5. Tap **Submit** and confirm. Review your score, time and answers. Use **Practice Mistakes** to retry the questions you missed.
6. Return to **Test** and open the submitted attempt in **Test History**.

To start over in the same scope, use **Discard test** and confirm. Discard permanently removes that unfinished paper.

---

## 5. Next Steps

- [How to Create a Question Package](../how-to/create-a-quiz-package.md)
- [How to Configure AI Providers](../how-to/configure-custom-ai-provider.md)
