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

On an empty production Library, use **Import from File (.ezp)** to load a bank. Open **Where do I get a question bank?** for file preparation help. To recover existing progress, use **Restore from Backup** with a `.gotitbackup` file. Read the confirmation carefully. A full library backup replaces all local records, including any remaining test history.

In the development build you will see 7 sample question banks covering multiple-choice, true/false, fill-in-the-blank, cloze, flashcards, reading passages, and comprehensive exams.

---

## 3. Practice Mode

1. Tap *示例：单项选择题* to start practice or resume your last session.
2. Read the question stem and tap your chosen answer:
   - A correct answer shows a green checkmark. You can turn on **Confetti Celebration** in **Practice & Feedback** for a brief effect inside the **Next** button.
   - If incorrect, you will see a red error shake animation and hear a gentle error tone.
3. If you want help, tap **AI Tutor** in the practice toolbar. You can skip this step and use all practice and test features. If you connect your own AI provider, check its rates before sending a message. The provider may charge you for API usage.
4. Swipe horizontally or use the bottom navigation buttons to navigate between questions. Practice saves your position, unsubmitted text and multiple selections for this round. Submit to record a grade.
5. Finish the remaining questions and open **Summary**. Review the answers you submitted this round. Choose **Retry mistakes from this round** to work on them again. Your new answers go into a separate round. You can still review the original results.

Revealing a flashcard counts toward progress. Only graded answers contribute to accuracy. A star can appear alongside any result.

When practicing or previewing the whole bank, tap **Chapters** in the top bar to see each chapter’s question numbers. Tap a chapter to jump to its first question. You can keep paging across chapter boundaries. To practice a chapter separately, open **Chapters** in the bank details.

If you tapped the wrong choice, choose **More options → Reset this question**. This clears the draft or undoes the answer in this round. Your star and earlier rounds stay intact. When you submit again, only the replacement counts for this round. **Previous answer** can still show a response from another round. Backups retain submitted responses even after a reset.

---

## 4. Resume a selection and compare rounds

1. Star two questions while practicing and return to **Library**. Long-press the question bank and tap **Starred**. Answer one question and advance to the second.
2. Leave practice and tap the eye icon beside **Starred**. Remove a star in preview and return to **Starred**. Continue the round. Both questions remain in the round. The next new selection uses your updated stars.
3. Finish the round. From **Library**, open the question bank’s **Quick Actions** menu and choose its details. Under **History**, select the completed round and choose **Repeat same questions**.
4. Submit a response to see your answer, the solution and the previous response where available. Finish the round and open **History** to see which answers improved and which became mistakes.

**Mistakes** starts practice on questions whose latest grade was incorrect. Use the preview icon next to **Mistakes** to see all past mistakes, including corrected questions. Preview leaves your progress unchanged.

## 5. Timed Test Mode

1. Open the **Test** tab. Pick a question bank, scope and question count, then tap **Start Test**.
2. Notice the live timer counting upward in the app bar.
3. Type an answer or select choices. You can change questions without pressing Done. Clearing every blank marks the question unanswered.
4. Go back and choose **Save and exit**. Under **In progress**, tap **Resume test**. The same questions, answers and position return. Time spent away from the app does not count.
5. Tap **Submit** and confirm. Review your score, time and answers. Use **Practice Mistakes** to retry the questions you missed.
6. Return to **Test** and open the submitted attempt in **Test History**.

To start over in the same scope, use **Discard test** and confirm. Discard permanently removes that unfinished paper.

---

## 6. Move one question bank to another device

1. In **Library**, tap the bank’s **⋮** menu. Choose **Export bank and progress**.
2. Confirm and save the `.gotitbackup` file somewhere private. It contains answers, drafts and AI chats. Check that the saved file is available before removing any local data.
3. On the destination device, open **Settings → Data & Storage → Restore from Backup**. Select the file. Verify the bank name and confirm.
4. If the same bank already exists, the app asks to replace that bank’s local progress. Cancel and export the local copy first if you want to keep it. Other question banks remain unchanged.

## 7. Next Steps

- [How to Create a Question Package](../how-to/create-a-quiz-package.md)
- [How to Configure AI Providers](../how-to/configure-custom-ai-provider.md)
