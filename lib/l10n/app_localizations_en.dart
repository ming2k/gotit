// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get confirm => 'Confirm';

  @override
  String get cancel => 'Cancel';

  @override
  String get create => 'Create';

  @override
  String get delete => 'Delete';

  @override
  String get clear => 'Clear';

  @override
  String get resume => 'Resume';

  @override
  String get practice => 'Practice';

  @override
  String get test => 'Test';

  @override
  String get preview => 'Preview';

  @override
  String get add => 'Add';

  @override
  String get reset => 'Reset';

  @override
  String get submit => 'Submit';

  @override
  String get previous => 'Previous';

  @override
  String get next => 'Next';

  @override
  String get reload => 'Reload';

  @override
  String get retry => 'Retry';

  @override
  String get backToBook => 'Back to Book';

  @override
  String get ready => 'Ready';

  @override
  String get noKey => 'No Key';

  @override
  String get manage => 'Manage';

  @override
  String get system => 'System';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get english => 'English';

  @override
  String get chinese => '中文';

  @override
  String get explanation => 'Explanation';

  @override
  String get explanationColon => 'Explanation:';

  @override
  String get correct => 'Correct';

  @override
  String get wrong => 'Wrong';

  @override
  String get unanswered => 'Unanswered';

  @override
  String get total => 'Total';

  @override
  String get completed => 'Completed';

  @override
  String get active => 'Active';

  @override
  String get history => 'History';

  @override
  String get allQuestions => 'All Questions';

  @override
  String get selectChapter => 'Select Chapter';

  @override
  String get collections => 'Collections';

  @override
  String get sectionDisplayError => 'This section could not be displayed.';

  @override
  String get navLibrary => 'Library';

  @override
  String get navRecords => 'Records';

  @override
  String get navCollections => 'Collections';

  @override
  String get navSettings => 'Settings';

  @override
  String get searchBooksHint => 'Search books...';

  @override
  String get searchTooltip => 'Search';

  @override
  String get closeSearchTooltip => 'Close search';

  @override
  String get importPackageTooltip => 'Import Package';

  @override
  String get questionBanks => 'Question Banks';

  @override
  String dueCount(int count) {
    return '$count due';
  }

  @override
  String get continueLearning => 'CONTINUE LEARNING';

  @override
  String questionOf(int current, int total) {
    return 'Question $current of $total';
  }

  @override
  String percentComplete(int percent) {
    return '$percent% complete';
  }

  @override
  String resumeMode(Object mode) {
    return 'Resume $mode';
  }

  @override
  String answeredProgress(int total, int answered, int percent) {
    return '$total questions • $answered answered ($percent%)';
  }

  @override
  String questionsChapters(int questions, int chapters) {
    return '$questions questions • $chapters chapters';
  }

  @override
  String correctPercent(int percent) {
    return ' • $percent% correct';
  }

  @override
  String dueCountShort(int count) {
    return '$count due';
  }

  @override
  String dueToday(int count) {
    return '$count due today';
  }

  @override
  String get quickActions => 'Quick Actions';

  @override
  String get importingPackage => 'Importing Package';

  @override
  String get deleteQuestionBank => 'Delete Question Bank';

  @override
  String deleteBookAllProgress(String name) {
    return 'Are you sure you want to delete \"$name\"? All progress will be lost.';
  }

  @override
  String deleteBookSimple(String name) {
    return 'Are you sure you want to delete \"$name\"?';
  }

  @override
  String get loadDemoBanks => 'Load 7 Built-in Demo Banks';

  @override
  String get importFromFile => 'Import from File (.ezp)';

  @override
  String get readyToPractice => 'Ready to Practice';

  @override
  String get readyToPracticeMessage =>
      'Load 7 built-in sample question banks covering all question types to test immediately, or import your own study packages.';

  @override
  String get readyToPracticePureMessage =>
      'Import a .ezp question package from your device to start learning.';

  @override
  String noResults(String query) {
    return 'No results for \"$query\"';
  }

  @override
  String get tryDifferentSearch => 'Try a different search keyword.';

  @override
  String importedSuccess(String name) {
    return 'Imported \"$name\" successfully';
  }

  @override
  String alreadyInLibrary(String name) {
    return '\"$name\" is already in your library';
  }

  @override
  String importFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String demoLoaded(int count) {
    return 'Successfully loaded $count demo question banks!';
  }

  @override
  String get selectingFile => 'Selecting file...';

  @override
  String get loadingDemoBanks => 'Loading sample question banks...';

  @override
  String get viewDetailsChapters => 'View Details & Chapters';

  @override
  String get resumePractice => 'Resume Practice';

  @override
  String get startPractice => 'Start Practice';

  @override
  String get simulatedTest => 'Simulated Test';

  @override
  String get simulatedTestSubtitle =>
      'Timed mock exam with scored assessment report';

  @override
  String get previewFlashcards => 'Preview Flashcards';

  @override
  String get previewFlashcardsSubtitle =>
      'Browse questions, formulations, and answers freely';

  @override
  String questionsChaptersInline(int questions, int chapters) {
    return 'Total $questions Questions • $chapters Chapters';
  }

  @override
  String get learningOverview => 'Learning Overview';

  @override
  String get answered => 'Answered';

  @override
  String get accuracy => 'Accuracy';

  @override
  String get marked => 'Marked';

  @override
  String get collectionsLabel => 'Collections';

  @override
  String get noCustomCollections => 'No custom collections yet.';

  @override
  String get chaptersSections => 'Chapters & Sections';

  @override
  String get noChapters => 'No chapters available.';

  @override
  String questionCount(int count) {
    return '$count questions';
  }

  @override
  String get practiceAllChapter => 'Practice All Chapter Questions';

  @override
  String get clearStudyRecords => 'Clear Study Records';

  @override
  String get clearRecordsMessage =>
      'Are you sure you want to clear all answer records and sessions for this book? This cannot be undone.';

  @override
  String get clearRecords => 'Clear Records';

  @override
  String get deleteBook => 'Delete Book';

  @override
  String deleteBookAllData(String name) {
    return 'Are you sure you want to delete \"$name\"? All data will be permanently deleted.';
  }

  @override
  String continueSession(String mode) {
    return 'Continue $mode Session';
  }

  @override
  String progressInline(int current, int total) {
    return 'Progress: $current/$total';
  }

  @override
  String get newCollection => 'New Collection';

  @override
  String get collectionName => 'Collection name';

  @override
  String get noCollectionsYet => 'No collections yet';

  @override
  String get noCollectionsMessage =>
      'Create collections from question bank details or while practicing.';

  @override
  String itemCount(int count) {
    return '$count items';
  }

  @override
  String get collectionIsEmpty => 'Collection is empty';

  @override
  String get collectionEmptyMessage =>
      'Add questions to this collection while practicing.';

  @override
  String get practiceCollection => 'Practice Collection';

  @override
  String get deleteCollection => 'Delete Collection';

  @override
  String deleteCollectionMessage(String name) {
    return 'Are you sure you want to delete \"$name\"?';
  }

  @override
  String answerLabel(String answer) {
    return 'Answer: $answer';
  }

  @override
  String get quiz => 'Quiz';

  @override
  String get noQuestionsSection => 'No questions in this section';

  @override
  String get noQuestionsMessage => 'Try selecting a different chapter or mode.';

  @override
  String get bookmark => 'Bookmark';

  @override
  String get chapters => 'Chapters';

  @override
  String get overview => 'Overview';

  @override
  String get resetThisQuestion => 'Reset this question';

  @override
  String get resetAllQuestions => 'Reset all questions';

  @override
  String get resetAllQuestionsTitle => 'Reset All Questions';

  @override
  String get resetAllQuestionsMessage =>
      'Are you sure you want to clear your answers for all questions in this session?';

  @override
  String get showExplanationAnalysis => 'Show Explanation & Analysis';

  @override
  String get aiTutor => 'AI Tutor';

  @override
  String get newCollectionName => 'New collection name...';

  @override
  String get noCollectionsCreate => 'No collections yet. Tap + to create one.';

  @override
  String questionOverview(int total) {
    return 'Question Overview ($total)';
  }

  @override
  String correctCount(int count) {
    return 'Correct ($count)';
  }

  @override
  String wrongCount(int count) {
    return 'Wrong ($count)';
  }

  @override
  String markedCount(int count) {
    return 'Marked ($count)';
  }

  @override
  String pendingCount(int count) {
    return 'Pending ($count)';
  }

  @override
  String get answerBack => 'ANSWER / BACK';

  @override
  String get questionFront => 'QUESTION / FRONT';

  @override
  String get tapToFlip => 'Tap to flip and reveal answer';

  @override
  String get tapToFlipBack => 'Tap to flip back';

  @override
  String get typeAnswerHint => 'Type your answer here...';

  @override
  String answerForBlankHint(int index) {
    return 'Answer for blank $index...';
  }

  @override
  String blank(int index) {
    return 'Blank $index';
  }

  @override
  String get yourAnswer => 'Your Answer';

  @override
  String get noAnswer => '(No answer)';

  @override
  String correctAnswer(String expected) {
    return 'Correct: $expected';
  }

  @override
  String get askAboutQuestion => 'Ask about this question...';

  @override
  String get newSession => 'New Session';

  @override
  String get deleteCurrentSession => 'Delete Current Session';

  @override
  String session(int index) {
    return 'Session $index';
  }

  @override
  String get questionExplanation => 'Question Explanation';

  @override
  String chat(int index) {
    return 'Chat $index';
  }

  @override
  String failedToStartAiStream(String error) {
    return 'Failed to start AI stream: $error';
  }

  @override
  String aiError(String error) {
    return 'Error: $error';
  }

  @override
  String stoppedSuffix(String text) {
    return '$text (Stopped)';
  }

  @override
  String get submitAnswers => 'Submit Answers';

  @override
  String get testResults => 'Test Results';

  @override
  String get notEnoughQuestions => 'Not enough questions to generate test';

  @override
  String get submitTest => 'Submit Test';

  @override
  String submitTestMessage(int answered, int total) {
    return 'Are you ready to submit your test? You have answered $answered of $total questions.';
  }

  @override
  String get answerSaveFailed => 'Answer could not be saved. Please retry.';

  @override
  String get resultsSaveFailed =>
      'Test results could not be saved. Please retry.';

  @override
  String questionAnsweredCount(int count) {
    return '$count answered';
  }

  @override
  String get excellentWork => 'Excellent work!';

  @override
  String get passed => 'Passed!';

  @override
  String get needsMorePractice => 'Needs more practice';

  @override
  String timeSpent(String time) {
    return 'Time spent: $time';
  }

  @override
  String get questionReview => 'Question Review';

  @override
  String notAnsweredAnswer(String answer) {
    return 'Not answered • Answer: $answer';
  }

  @override
  String yourAnswerCorrect(String your, String correct) {
    return 'Your answer: $your • Correct: $correct';
  }

  @override
  String get testTitle => 'Test';

  @override
  String get studyRecords => 'Study Records';

  @override
  String get noStudyHistory => 'No study history yet';

  @override
  String get noStudyHistoryMessage =>
      'Start practicing to record your study progress.';

  @override
  String questionBankHash(int id) {
    return 'Question Bank #$id';
  }

  @override
  String sessionProgress(String mode, int current, int total, String relative) {
    return '$mode • Progress: $current/$total • $relative';
  }

  @override
  String get settings => 'Settings';

  @override
  String get preferences => 'Preferences';

  @override
  String get preferencesAi => 'Preferences & AI';

  @override
  String get customizePractice =>
      'Customize your practice workflow and intelligence settings';

  @override
  String get appearance => 'Appearance';

  @override
  String get practiceFeedback => 'Practice & Feedback';

  @override
  String get dataStorage => 'Data & Storage';

  @override
  String get data => 'Data';

  @override
  String versionLabel(String version) {
    return 'GotIt · Version $version';
  }

  @override
  String versionLabelDev(String version) {
    return 'GotIt Dev · Version $version';
  }

  @override
  String get craftedFor =>
      'Crafted for focused, deliberate, and delightful learning';

  @override
  String bankCount(int count) {
    return '$count Banks';
  }

  @override
  String testQuestionCountQs(int count) {
    return '$count Qs';
  }

  @override
  String get theme => 'Theme';

  @override
  String get themeDescription =>
      'Choose between Light, Dark, or automatically match your system appearance.';

  @override
  String get language => 'Language';

  @override
  String get languageDescription =>
      'Choose your preferred display language for navigation, controls, and prompts.';

  @override
  String get studyQuizExperience => 'Study & Quiz Experience';

  @override
  String get studyQuizDescription =>
      'Auto Advance proceeds immediately on correct answers. Ascending Pitch elevates chime frequency during consecutive streaks. Explanations reveal author notes upon submission.';

  @override
  String get autoAdvance => 'Auto Advance';

  @override
  String get showExplanations => 'Show Explanations';

  @override
  String get progressBar => 'Progress Bar';

  @override
  String get soundEffects => 'Sound Effects';

  @override
  String get ascendingPitch => 'Ascending Pitch Streak';

  @override
  String get hapticFeedback => 'Haptic Feedback';

  @override
  String get confettiCelebration => 'Confetti Celebration';

  @override
  String get examTestMode => 'Exam & Test Mode';

  @override
  String get examDescription =>
      'Default number of questions sampled from the active bank when starting a mock examination.';

  @override
  String get testQuestionCount => 'Test Question Count';

  @override
  String items(int count) {
    return '$count items';
  }

  @override
  String get aiTutorDescription =>
      'API keys are sealed into platform hardware secure storage (Android KeyStore / iOS Keychain). Providers connect via modern OpenAI Responses API, Google Gemini SSE, or standard Chat Completions.';

  @override
  String get gatewayModel => 'Gateway & Model';

  @override
  String get providerGateway => 'Provider Gateway';

  @override
  String get wireProtocol => 'Wire Protocol';

  @override
  String get modelSelection => 'Model Selection';

  @override
  String get customModel => 'Custom Model...';

  @override
  String get customModelHint =>
      'Enter model ID (e.g. deepseek-v3, gpt-4.5-preview)';

  @override
  String get customBaseUrl => 'Custom Base URL';

  @override
  String get apiKey => 'API Key';

  @override
  String get apiKeyHint => 'Enter provider API key';

  @override
  String get systemPersona => 'System Persona';

  @override
  String get systemPersonaDescription =>
      'Defines the AI tutor pedagogical tone, explanation style, and reasoning depth.';

  @override
  String get systemPersonaHint =>
      'Instructions guiding tutor tone and explanation depth...';

  @override
  String get tutorPromptContext => 'Tutor Prompt Context Inclusions';

  @override
  String get tutorPromptContextDescription =>
      'Specifies which question components from the active bank are injected into the prompt context when asking the AI tutor for an explanation.';

  @override
  String get questionStem => 'Question Stem';

  @override
  String get answerChoices => 'Answer Choices';

  @override
  String get correctAnswerLabel => 'Correct Answer';

  @override
  String get officialExplanation => 'Official Explanation';

  @override
  String get testAiGateway => 'Test AI Gateway Connection';

  @override
  String get testingConnection => 'Testing Connection...';

  @override
  String connectedIn(String latency) {
    return 'Connected in $latency';
  }

  @override
  String get systemPromptRestored => 'System prompt restored to default.';

  @override
  String get reasoningThinkingMode => 'Reasoning / Thinking Mode';

  @override
  String get effort => 'Effort:';

  @override
  String get sampleDataQa => 'Sample Data & QA';

  @override
  String get sampleDataDescription =>
      'Seeds 7 verified question banks covering Multiple Choice, True/False, Fill in Blank, Cloze, Flashcards, and Reading Passage.';

  @override
  String get builtInDemoBanks => 'Built-in Demo Banks';

  @override
  String get backupRestore => 'Backup & Restore';

  @override
  String get backupDescription =>
      'Exports a complete .gotitbackup archive containing your library, progress, SRS schedule, collections, AI history, and package images. The app never uploads this archive; it is handed to your share sheet.';

  @override
  String get exportBackup => 'Export Library Backup';

  @override
  String get restoreBackup => 'Restore from Backup';

  @override
  String get storageMetrics => 'Storage Metrics';

  @override
  String get storageMetricsDescription =>
      'Relational entity counts recorded in local SQLite database (quiz.db).';

  @override
  String get dataManagement => 'Data Management';

  @override
  String get dataManagementDescription =>
      'Permanently wipes all imported question banks, sessions, and answer history. This action cannot be undone.';

  @override
  String get clearAllDatabaseData => 'Clear All Database Data';

  @override
  String get resetAllData => 'Reset All Data';

  @override
  String get resetAllDataMessage =>
      'This will permanently erase all question banks, study sessions, answer history, and collections. This action cannot be undone.';

  @override
  String get allDataReset => 'All database records have been reset.';

  @override
  String backupCreated(int banks, int questions) {
    return 'Backup created: $banks banks, $questions questions.';
  }

  @override
  String backupFailed(String error) {
    return 'Backup failed: $error';
  }

  @override
  String get selectBackup => 'Select a GotIt backup';

  @override
  String get restoreLibraryBackup => 'Restore Library Backup';

  @override
  String get restoreMessage =>
      'This replaces every question bank, answer record, SRS schedule, collection, and AI conversation with the contents of the backup. The current data is kept as a rollback file only until the restore finishes. This cannot be undone afterwards.';

  @override
  String get restoreBackupConfirm => 'Restore Backup';

  @override
  String get validatingBackup => 'Validating backup...';

  @override
  String get restoreComplete => 'Restore complete';

  @override
  String restoredSummary(int banks, int questions) {
    return 'Restored $banks banks and $questions questions. The application will reload the restored library.';
  }

  @override
  String restoreFailed(String error) {
    return 'Restore failed: $error';
  }

  @override
  String get preparingBackup => 'Preparing backup...';

  @override
  String get preparingDemo => 'Preparing built-in demo packages...';

  @override
  String get banks => 'Banks';

  @override
  String get questions => 'Questions';

  @override
  String get sessions => 'Sessions';

  @override
  String get records => 'Records';

  @override
  String get startupTitle => 'GotIt could not start safely';

  @override
  String get startupMessage =>
      'Your local library was not modified. This usually means the platform secure store or database is temporarily unavailable.';

  @override
  String get creatingSnapshot => 'Creating database snapshot...';

  @override
  String get hashingSnapshot => 'Hashing database snapshot...';

  @override
  String get packingArchive => 'Packing archive...';

  @override
  String get packingAssets => 'Packing assets...';

  @override
  String get backupComplete => 'Backup complete.';

  @override
  String get readingArchive => 'Reading backup archive...';

  @override
  String get validatingDatabase => 'Validating database...';

  @override
  String get installingBackup => 'Installing backup...';

  @override
  String get exporting => 'Exporting library backup...';

  @override
  String backupShareText(int banks, int questions) {
    return 'GotIt library backup ($banks banks, $questions questions)';
  }

  @override
  String get dueTodayLabel => 'Due Today';

  @override
  String get importDemoBanks => 'Import 7 Built-in Demo Banks';

  @override
  String get readingPackage => 'Reading package...';

  @override
  String get verifyingPackage => 'Verifying and parsing package...';

  @override
  String get savingQuestions => 'Saving questions...';

  @override
  String get importComplete => 'Import complete.';

  @override
  String get loadFailed => 'Could not load this content.';

  @override
  String get tryAgain => 'Try Again';

  @override
  String get aiKeyMissing =>
      'AI API key is not configured. Add it in Settings → AI Tutor.';

  @override
  String get aiTimeout => 'The AI provider did not respond in time. Try again.';

  @override
  String get aiRequestFailed =>
      'The AI request failed. Check your provider configuration and network.';

  @override
  String get exportDiagnostics => 'Export Diagnostics';

  @override
  String get diagnosticsUnavailable =>
      'No local diagnostics are available yet.';

  @override
  String get diagnosticsExport => 'GotIt diagnostics';

  @override
  String get continueWithoutAi => 'Continue without AI';

  @override
  String get secureStorageUnavailable =>
      'Secure storage is unavailable. Your API key was not saved.';

  @override
  String get modePractice => 'Practice';

  @override
  String get modeTest => 'Test';

  @override
  String get modePreview => 'Preview';
}
