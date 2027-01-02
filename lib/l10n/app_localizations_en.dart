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
  String get jumpToChapter => 'Jump to chapter';

  @override
  String chapterNumbers(String numbers) {
    return 'Q$numbers';
  }

  @override
  String chapterQuestion(int number) {
    return 'Question $number';
  }

  @override
  String chapterQuestionRange(int first, int last) {
    return 'Questions $first–$last';
  }

  @override
  String get sectionDisplayError => 'This section could not be displayed.';

  @override
  String get navLibrary => 'Library';

  @override
  String get navSettings => 'Settings';

  @override
  String get searchQuestionBanksHint => 'Search question banks…';

  @override
  String get searchTooltip => 'Search';

  @override
  String get closeSearchTooltip => 'Close search';

  @override
  String get importPackageTooltip => 'Import Package';

  @override
  String get questionBanks => 'Question Banks';

  @override
  String questionOf(int current, int total) {
    return 'Question $current of $total';
  }

  @override
  String answeredProgress(int total, int answered, int percent) {
    return '$total questions • $answered studied ($percent%)';
  }

  @override
  String questionsChapters(int questions, int chapters) {
    return '$questions questions • $chapters chapters';
  }

  @override
  String get quickActions => 'Quick Actions';

  @override
  String get importingPackage => 'Importing Package';

  @override
  String get deleteQuestionBank => 'Delete Question Bank';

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
  String get previewQuestions => 'Preview Questions';

  @override
  String get previewQuestionsSubtitle =>
      'View answers without changing your progress';

  @override
  String questionsChaptersInline(int questions, int chapters) {
    String _temp0 = intl.Intl.pluralLogic(
      questions,
      locale: localeName,
      other: '$questions questions',
      one: '1 question',
    );
    String _temp1 = intl.Intl.pluralLogic(
      chapters,
      locale: localeName,
      other: '$chapters chapters',
      one: '1 chapter',
    );
    return '$_temp0 · $_temp1';
  }

  @override
  String get learningOverview => 'Bank and chapter progress';

  @override
  String get answered => 'Answered';

  @override
  String get accuracy => 'Accuracy';

  @override
  String get chaptersSections => 'Chapters & Sections';

  @override
  String get noChapters => 'No chapters available.';

  @override
  String questionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count questions',
      one: '1 question',
    );
    return '$_temp0';
  }

  @override
  String get practiceAllChapter => 'Practice All Chapter Questions';

  @override
  String get clearStudyRecords => 'Clear Study Records';

  @override
  String get clearRecordsMessage =>
      'Clear all practice rounds, answers, drafts, test history and AI chats for this question bank? Starred questions are kept. This cannot be undone.';

  @override
  String get clearRecords => 'Clear Records';

  @override
  String get confirmDeletion => 'Confirm Deletion';

  @override
  String deleteQuestionBankMessage(String name) {
    return 'Deleting “$name” removes its practice records, starred questions, AI chats and unfinished tests. Submitted tests and their resources are kept. This cannot be undone.';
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
  String get chapters => 'Chapters';

  @override
  String get overview => 'Overview';

  @override
  String get resetThisQuestion => 'Reset this question';

  @override
  String get showExplanationAnalysis => 'Show Explanation & Analysis';

  @override
  String get aiTutor => 'AI Tutor';

  @override
  String get aiConsentTitle => 'Share with a third-party AI?';

  @override
  String aiConsentMessage(String provider, String origin) {
    return '$provider\n$origin\n\nTo answer you, this service receives your message, this chat’s history, tutor instructions, the question details enabled in Settings, and your answer and result when available. Your API key authenticates each request. The provider’s privacy policy applies.\n\nPermission lasts until you leave practice or test review. Tap the lock to withdraw it sooner.';
  }

  @override
  String get aiConsentSend => 'Allow and send';

  @override
  String get aiConsentRevoke => 'Withdraw AI sharing permission';

  @override
  String get aiConsentRevoked =>
      'Permission withdrawn. You’ll be asked again before sending.';

  @override
  String get aiConsentInvalidTarget =>
      'Check the AI service address in Settings before sending.';

  @override
  String get aiConsentChanged =>
      'Sharing settings changed. Nothing was sent. Retry to review the recipient.';

  @override
  String get overviewProgress => 'Progress';

  @override
  String questionRange(int total) {
    return 'Enter a number from 1 to $total';
  }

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
  String selectionCount(int count) {
    return '$count selected';
  }

  @override
  String missedChoices(String keys) {
    return 'Missed $keys';
  }

  @override
  String wrongChoices(String keys) {
    return 'Incorrect $keys';
  }

  @override
  String get nextWithoutChecking => 'Next question, keep selection';

  @override
  String get practiceUpdateFailed => 'Could not save this change. Try again.';

  @override
  String get singleChoice => 'Single choice';

  @override
  String get multiSelect => 'Multi-select';

  @override
  String get choiceCorrect => 'Correct';

  @override
  String get choiceIncorrect => 'Incorrect';

  @override
  String get choiceMissed => 'Missed';

  @override
  String get choiceAnswer => 'Correct answer';

  @override
  String get checkAnswer => 'Check';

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
  String get deleteSessionMessage =>
      'All messages in this chat will be permanently deleted.';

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
  String get settings => 'Settings';

  @override
  String get preferences => 'Preferences';

  @override
  String get appearance => 'Appearance';

  @override
  String get practiceFeedback => 'Practice & Feedback';

  @override
  String get dataStorage => 'Data & Storage';

  @override
  String get privacyTitle => 'Privacy & Data';

  @override
  String get privacyDeviceTitle => 'On this device';

  @override
  String get privacyDeviceBody =>
      'GotIt stores question banks, practice rounds, drafts, answers, stars, tests and AI chats on this device. Displaying an online image in a question or chat can contact the image host.';

  @override
  String get privacyBackupTitle => 'Backup files';

  @override
  String get privacyBackupBody =>
      'Backups of one bank or the full library include study records, local images and AI chats. GotIt does not encrypt these files. Keep them private. App settings and saved API keys are excluded.';

  @override
  String get privacyAiTitle => 'Sharing with AI Tutor';

  @override
  String privacyAiProvider(String provider) {
    return 'Your current provider is $provider. Before your first message in practice or test review, check the service address and confirm sharing. Permission expires when you leave. Tap the lock to withdraw it sooner.';
  }

  @override
  String get privacyAiBody =>
      'The service receives your message, chat history, tutor instructions, the question details enabled in AI Tutor settings and, when available, your answer and result. The provider’s privacy policy applies.';

  @override
  String get privacyKeysTitle => 'API keys';

  @override
  String get privacyKeysBody =>
      'GotIt keeps each provider’s key in secure device storage. Chats and connection tests use the key to authenticate with the configured service. To remove a key, select the provider in Settings → AI Tutor and clear the API Key field.';

  @override
  String get privacyDiagnosticsTitle => 'Diagnostics';

  @override
  String get privacyDiagnosticsBody =>
      'GotIt saves error details, stack traces, app version and platform in local logs. You can export a log from Settings → Data & Storage.';

  @override
  String get privacyDiagnosticsLocal =>
      'GotIt saves logs on this device and never uploads crash reports automatically. You choose whether to share a log.';

  @override
  String get privacyDiagnosticsRemote =>
      'This version can also send crash reports to Sentry automatically to help diagnose errors. Screenshots are disabled.';

  @override
  String get privacyDeletionTitle => 'Deleting records';

  @override
  String get privacyDeletionBody =>
      'Deleting a bank keeps submitted tests. Delete them separately in Test History. To remove all banks, study records and chats, go to Settings → Data & Storage → Reset All Data.';

  @override
  String get privacyDeletionLimits =>
      'This reset leaves preferences, API keys, diagnostic logs, exported files and copies held by AI providers in place.';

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
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count question banks',
      one: '1 question bank',
    );
    return '$_temp0';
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
      'Auto Advance moves on after a correct answer unless you have multiple selections or an explanation to read. Scrolling pauses it. Ascending Pitch raises the chime during a correct streak.';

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
  String get hapticOff => 'Off';

  @override
  String get hapticGentle => 'Gentle';

  @override
  String get hapticStandard => 'Standard';

  @override
  String get hapticGentleHint => 'Only when you check an answer';

  @override
  String get hapticStandardHint => 'Selections, answers and streaks';

  @override
  String get hapticFeedback => 'Haptic Feedback';

  @override
  String get confettiCelebration => 'Confetti Celebration';

  @override
  String get testQuestionCount => 'Test Question Count';

  @override
  String get customModel => 'Custom Model...';

  @override
  String get customModelHint =>
      'Enter model ID (e.g. deepseek-flash, gpt-6-luna)';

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
  String get effortLow => 'Low';

  @override
  String get effortMedium => 'Medium';

  @override
  String get effortHigh => 'High';

  @override
  String get aiConnection => 'Connection';

  @override
  String get aiConnectionDescription =>
      'API keys are kept in the platform secure store (Android KeyStore / iOS Keychain) and are never written to preferences or backups.';

  @override
  String get aiProviderLabel => 'Provider';

  @override
  String get aiProtocolLabel => 'Protocol';

  @override
  String get aiModelLabel => 'Model';

  @override
  String get aiModelReasoning => 'Model & Reasoning';

  @override
  String get aiModelReasoningDescription =>
      'Auto lets the model decide how much to reason. Reasoning models always reason; a level only bounds it. Higher levels are slower and use more tokens.';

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
      'Export all banks here, or choose Export bank and progress from a bank’s quick actions. Restore either type of .gotitbackup file here. Backups include personal answers and AI chats.';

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
      'This will permanently erase all question banks, study sessions, answer history, and starred questions. This action cannot be undone.';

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
      'This replaces every question bank, answer record, starred question, and AI conversation with the contents of the backup. The current data is kept as a rollback file only until the restore finishes. This cannot be undone afterwards.';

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
      'GotIt couldn’t open the library or secure storage. Keep the app and its data on this device and try again later.';

  @override
  String get startupStorageFull =>
      'There isn’t enough space on this device. Free up space elsewhere and try again. Keep GotIt installed and its data intact.';

  @override
  String get startupUpdateRequired =>
      'A newer version of GotIt saved this library. Update GotIt in place without uninstalling it or clearing app data.';

  @override
  String get startupRecoveryRequired =>
      'GotIt paused startup because it couldn’t verify your library. Keep the app installed and preserve its data and your backups. Email me@hihusky.com for help. Do not send backups or API keys.';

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
  String backupShareText(int banks, int questions) {
    return 'GotIt library backup ($banks banks, $questions questions)';
  }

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
  String get aiTimeout =>
      'The AI provider did not respond in time. Reasoning models can take a while to start; try again or choose a lower reasoning level.';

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
  String get navTest => 'Test';

  @override
  String get star => 'Star';

  @override
  String get unstar => 'Remove star';

  @override
  String get reviewMistakes => 'Mistakes';

  @override
  String get reviewStarred => 'Starred';

  @override
  String starredCount(int count) {
    return 'Starred ($count)';
  }

  @override
  String get newTest => 'New Test';

  @override
  String get questionBank => 'Question Bank';

  @override
  String get testScope => 'Scope';

  @override
  String get wholeBook => 'Entire Question Bank';

  @override
  String get startTest => 'Start Test';

  @override
  String get questionMap => 'Question Map';

  @override
  String get testHistory => 'Test History';

  @override
  String get noTestsYet => 'No tests yet';

  @override
  String get noTestsYetMessage =>
      'Configure a test above to evaluate yourself.';

  @override
  String get noBanksForTest => 'No question banks';

  @override
  String get noBanksForTestMessage =>
      'Import a question bank in Library to start testing.';

  @override
  String get archivedQuestionUnavailable =>
      'The original question is no longer available.';

  @override
  String get deleteTestRecord => 'Delete Test Record?';

  @override
  String get deleteTestRecordMessage =>
      'This test result will be permanently removed.';

  @override
  String get done => 'Done';

  @override
  String get practiceTestMistakes => 'Practice Test Mistakes';

  @override
  String get relativeJustNow => 'Just now';

  @override
  String relativeMinutes(int count) {
    return '${count}m ago';
  }

  @override
  String relativeHours(int count) {
    return '${count}h ago';
  }

  @override
  String relativeDays(int count) {
    return '${count}d ago';
  }

  @override
  String chapterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chapters',
      one: '1 chapter',
    );
    return '$_temp0';
  }

  @override
  String answeredAccuracy(int answered, int total, int accuracy) {
    return '$answered/$total answered · $accuracy% correct';
  }

  @override
  String get notStarted => 'Not started';

  @override
  String get continuePractice => 'Continue Practice';

  @override
  String testHistorySummary(int correct, int total, String time) {
    return '$correct/$total correct · $time';
  }

  @override
  String get aiTutorEmptyTitle => 'How can I help with this question?';

  @override
  String get aiQuickPrompts => 'Quick prompts';

  @override
  String get aiQuickPromptsHelp =>
      'Drag to reorder. Tap a prompt to edit it. The first available prompt is highlighted. Some prompts depend on the question or your answer.';

  @override
  String get aiQuickPromptAdd => 'Add prompt';

  @override
  String get aiQuickPromptEdit => 'Edit prompt';

  @override
  String get aiQuickPromptLabel => 'Button label';

  @override
  String get aiQuickPromptMessage => 'Message to send';

  @override
  String get aiQuickPromptSave => 'Save';

  @override
  String get aiQuickPromptResetTitle => 'Reset quick prompts?';

  @override
  String get aiQuickPromptResetMessage =>
      'This restores the original prompts and their order. Your edits and custom prompts will be removed.';

  @override
  String get aiQuickPromptDeleteMessage =>
      'This removes the custom prompt from AI Tutor.';

  @override
  String aiQuickPromptResponseHint(String token) {
    return 'Use $token to include your submitted answer.';
  }

  @override
  String get aiActionHint => 'Give me a hint';

  @override
  String get aiActionSimpler => 'Simpler method';

  @override
  String get aiActionMistake => 'Where did I go wrong?';

  @override
  String get aiActionMissed => 'What did I miss?';

  @override
  String get aiActionEvidence => 'Find evidence';

  @override
  String get aiActionExplain => 'Explain it';

  @override
  String get aiActionWhyAnswer => 'Why this answer?';

  @override
  String get aiActionWrongOptions => 'Other options';

  @override
  String get aiActionSteps => 'Step by step';

  @override
  String get aiActionConcept => 'Key concept';

  @override
  String get aiPromptExplain => 'Explain this question';

  @override
  String get aiPromptWhyAnswer => 'Why is this the correct answer?';

  @override
  String get aiPromptWrongOptions => 'Why are the other options wrong?';

  @override
  String get aiPromptStepByStep => 'Walk me through it step by step';

  @override
  String get aiPromptKeyConcept => 'What concept is this testing?';

  @override
  String get aiJumpToLatest => 'Jump to latest';

  @override
  String get close => 'Close';

  @override
  String get send => 'Send';

  @override
  String get stopGenerating => 'Stop generating';

  @override
  String get reasoning => 'Reasoning';

  @override
  String get reasoningAuto => 'Auto';

  @override
  String get aiConnecting => 'Connecting…';

  @override
  String get aiReasoningInProgress => 'Reasoning…';

  @override
  String get aiWriting => 'Writing…';

  @override
  String get aiRetry => 'Retry';

  @override
  String get aiEmptyResponse =>
      'The model finished without an answer. Try again, or pick a different model or reasoning level.';

  @override
  String aiRequestFailedDetail(String detail) {
    return 'The AI request failed: $detail';
  }

  @override
  String get aiSetUpMessage =>
      'Connect your AI provider for hints and step-by-step explanations.';

  @override
  String get aiOpenSettings => 'Add API key';

  @override
  String get activeTests => 'In progress';

  @override
  String get resumeTest => 'Resume test';

  @override
  String get discardTest => 'Discard test';

  @override
  String get discardTestMessage =>
      'This permanently deletes the unfinished paper and all its answers.';

  @override
  String get discardTestFailed =>
      'Could not discard this test. Please try again.';

  @override
  String get testAlreadyActive =>
      'Finish or discard the test above to start another one for this scope.';

  @override
  String get pauseTestTitle => 'Save and exit?';

  @override
  String get pauseTestMessage =>
      'The timer will pause. Resume this paper from the Test tab.';

  @override
  String get saveAndExitTest => 'Save and exit';

  @override
  String testDraftProgress(int answered, int total, String time) {
    return '$answered/$total answered · $time';
  }

  @override
  String get studied => 'Studied';

  @override
  String get viewed => 'Cards viewed';

  @override
  String get viewedCard => 'Viewed';

  @override
  String viewedCount(int count) {
    return 'Viewed ($count)';
  }

  @override
  String studiedProgress(int studied, int total) {
    return '$studied/$total studied';
  }

  @override
  String gradedAccuracy(int correct, int graded, int accuracy) {
    return '$correct/$graded correct ($accuracy%)';
  }

  @override
  String get practiceComplete => 'Practice complete';

  @override
  String roundStudied(int count) {
    return 'This round · $count studied';
  }

  @override
  String retryRoundMistakes(int count) {
    return 'Retry mistakes from this round ($count)';
  }

  @override
  String get finishPractice => 'Finish practice';

  @override
  String get summary => 'Summary';

  @override
  String get homeHelpTitle => 'Where do I get a question bank?';

  @override
  String get homeHelpBody =>
      'Ask your teacher or the author for a .ezp file. Save it to Files or Downloads, then choose Import from File.\n\nTo make your own on a computer, prepare data.json and any images in a folder. From the GotIt project, run dart run ezp pack my-bank/ -o my-bank.ezp using your folder name.\n\nAlready have a .gotitbackup file? Choose Restore from Backup to bring back your library and progress.';

  @override
  String get packageTypeError =>
      'Select a .ezp question bank. For a .gotitbackup file, use Restore from Backup.';

  @override
  String get packageSizeError =>
      'This file exceeds the size limit. Ask the author to split the bank.';

  @override
  String get packageReadError =>
      'Check that the file is on this device and can be opened, then try again.';

  @override
  String get packageArchiveError =>
      'This package could not be opened. Download it again or ask the author to validate it with ezp.';

  @override
  String packageAnswerError(String field) {
    return 'Check the answer at $field and repack the bank.';
  }

  @override
  String packageFieldError(String field) {
    return 'Check $field in data.json, then validate and repack the bank.';
  }

  @override
  String get packageEmptyError =>
      'Add an answerable question and repack the bank.';

  @override
  String get libraryWriteError =>
      'Could not update your library. Check available storage and try again.';

  @override
  String get libraryCleanupError =>
      'Records cleared. Some images could not be removed. Restart the app to retry cleanup.';

  @override
  String get backupShared =>
      'Backup sent to the selected app. Check the destination before deleting any data.';

  @override
  String get backupDismissed =>
      'Sharing cancelled. The backup is only in temporary storage.';

  @override
  String get backupUnconfirmed =>
      'Could not confirm sharing. Check the destination before deleting any data.';

  @override
  String get backupInvalid => 'Select a complete, undamaged .gotitbackup file.';

  @override
  String get exportMissingAssets =>
      'A question bank or saved test has missing or damaged images. Keep your local data and recover the images from a complete backup before trying again.';

  @override
  String get restoreMissingAssets =>
      'This backup has missing or damaged images. Choose a complete backup. Your local library is unchanged.';

  @override
  String get backupInconsistentLibrary =>
      'A question bank or learning record is incomplete. Keep your data and earlier backups and contact support for help.';

  @override
  String get backupUnsupported =>
      'This backup version is unsupported. Update GotIt or choose another backup.';

  @override
  String get backupSizeError =>
      'This backup exceeds the size or file count limit.';

  @override
  String get backupRecoveryRequired =>
      'Restart GotIt to recover the library. Keep the backup file until recovery completes.';

  @override
  String get backupStorageError =>
      'Check file access and available storage, then try again.';

  @override
  String get cancellingOperation => 'Cancelling…';

  @override
  String get aiPromptHint => 'Give me a hint without revealing the answer.';

  @override
  String get aiPromptSimpler => 'I got this right. Is there a simpler way?';

  @override
  String aiPromptMistake(String response) {
    return 'I answered $response. Where did I go wrong?';
  }

  @override
  String aiPromptMissed(String response) {
    return 'I selected $response. Explain the options I missed.';
  }

  @override
  String get aiPromptEvidence => 'Where in the passage can I find evidence?';

  @override
  String get aiRequestFailed =>
      'The AI request failed. Check your connection and try again.';

  @override
  String get practiceSearchHint => 'Search or jump to #';

  @override
  String get searchQuestionsHint => 'Search questions...';

  @override
  String get searchQuestionsEmpty => 'Search stems, choices, or explanations.';

  @override
  String get searchScopeStem => 'Stem';

  @override
  String get searchScopeChoices => 'Choices';

  @override
  String get searchScopeExplanation => 'Explanation';

  @override
  String searchMatchedIn(String fields) {
    return 'Matched in $fields';
  }

  @override
  String get searchAlsoIncludeExplanation => 'Also search explanations';

  @override
  String searchResultsTruncated(int count) {
    return '$count+ questions';
  }

  @override
  String get searchQuestionPreview => 'Question preview';

  @override
  String get searchBackToResults => 'Back to results';

  @override
  String get searchShowAnswer => 'Show answer';

  @override
  String get searchHideAnswer => 'Hide answer';

  @override
  String searchJumpToQuestionNumber(int number) {
    return 'Jump to #$number';
  }

  @override
  String get searchCurrentQuestion => 'Current question';

  @override
  String get searchOutsideCurrentSet => 'Outside current practice set';

  @override
  String get moreOptionsTooltip => 'More options';

  @override
  String practiceMatchingQuestions(int count) {
    return 'Practice matching ($count)';
  }

  @override
  String get viewFullImage => 'View full image';

  @override
  String roundNumber(int number) {
    return 'Round $number';
  }

  @override
  String get savedAnswer => 'Saved answer';

  @override
  String startRoundNumber(int number) {
    return 'Start round $number';
  }

  @override
  String get exportBank => 'Export bank and progress';

  @override
  String get exportBankAction => 'Export';

  @override
  String exportBankMessage(String name) {
    return 'Save “$name” as a .gotitbackup file with its images, practice rounds, drafts, stars, tests and AI chats. Keep the file private. On another device, open Settings → Data & Storage → Restore from Backup.';
  }

  @override
  String get bankBackupShare => 'GotIt question bank and progress';

  @override
  String get bankBackupCreated => 'Saved the question bank and its progress.';

  @override
  String get restoreBankTitle => 'Restore question bank';

  @override
  String restoreBankMessage(String name) {
    return 'Add “$name” and its progress to your library? Your existing question banks will stay unchanged.';
  }

  @override
  String get replaceBankTitle => 'Replace this question bank?';

  @override
  String replaceBankMessage(String name) {
    return 'This replaces “$name” and its local progress, drafts, stars, tests and AI chats with the backup. Other question banks stay unchanged. This cannot be undone.';
  }

  @override
  String get replaceBankConfirm => 'Replace this bank';

  @override
  String get bankRestored =>
      'Restored the question bank and its progress. Other question banks are unchanged.';

  @override
  String get roundSelected => 'Selected questions';

  @override
  String get roundRetry => 'Retry mistakes';

  @override
  String get roundHistory => 'History';

  @override
  String get roundActive => 'In progress';

  @override
  String get roundNew => 'Start new round';

  @override
  String get roundContinue => 'Continue';

  @override
  String get roundEnded => 'Ended';

  @override
  String get roundCompleted => 'Completed';

  @override
  String get roundEnd => 'End round';

  @override
  String get roundRepeat => 'Repeat same questions';

  @override
  String get roundLatest => 'Most recent';

  @override
  String get roundOthers => 'Other rounds';

  @override
  String get roundAllMistakes => 'All past mistakes';

  @override
  String get roundNoHistory => 'Completed and ended rounds will appear here.';

  @override
  String get roundEndMessage =>
      'This round will move to History. You can still review your answers and score. You won’t be able to continue this round.';

  @override
  String roundReplaceMessage(String name) {
    return '“$name” will move to History. You’ll keep all submitted answers and scores. The new round starts at zero.';
  }

  @override
  String get roundNewAll => 'New round for entire bank';

  @override
  String roundCompare(String name) {
    return 'Compare with $name';
  }

  @override
  String get roundBothCorrect => 'Correct both times';

  @override
  String get roundRecovered => 'Corrected';

  @override
  String get roundRegressed => 'New mistakes';

  @override
  String get roundBothWrong => 'Wrong both times';

  @override
  String get roundPrevious => 'Cumulative practice';

  @override
  String get roundFailed => 'Could not update the round. Please try again.';

  @override
  String get roundReview => 'Review answers';

  @override
  String get roundOptions => 'Round options';

  @override
  String get roundPreview => 'Preview this round';

  @override
  String roundNewMessage(String name) {
    return 'Start a new round for “$name”? Earlier answers, scores and stars will be kept.';
  }

  @override
  String get homeRoundStart => 'Start';

  @override
  String homePending(int count) {
    return '$count to correct';
  }

  @override
  String homeStarred(int count) {
    return '$count starred';
  }

  @override
  String roundCompletedCount(int count, int total) {
    return '$count / $total completed';
  }

  @override
  String roundAccuracy(int accuracy) {
    return '$accuracy% correct';
  }

  @override
  String roundPreviewScope(String scope) {
    return 'Preview $scope';
  }

  @override
  String get practicePreviewNote => 'Preview · Does not affect progress';

  @override
  String get practiceThisAnswer => 'This time';

  @override
  String get practiceLastAnswer => 'Previous answer';

  @override
  String get practiceNoAttempts => 'No previous answers';

  @override
  String get practiceAnswers => 'Answer history';

  @override
  String get practiceDraftFailed =>
      'Couldn’t save this draft. Check it before leaving.';

  @override
  String practiceChanges(int corrected, int regressed) {
    return '$corrected corrected · $regressed newly wrong';
  }

  @override
  String practiceScoreChange(int before, int after) {
    return 'Same questions · $before% → $after%';
  }

  @override
  String get roundSearchSource => 'Search results';

  @override
  String get roundTestSource => 'Test mistakes';
}
