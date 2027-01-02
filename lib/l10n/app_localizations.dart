// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @practice.
  ///
  /// In en, this message translates to:
  /// **'Practice'**
  String get practice;

  /// No description provided for @test.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get test;

  /// No description provided for @preview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get preview;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @submit.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submit;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @reload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get reload;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @manage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get manage;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @chinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get chinese;

  /// No description provided for @explanation.
  ///
  /// In en, this message translates to:
  /// **'Explanation'**
  String get explanation;

  /// No description provided for @explanationColon.
  ///
  /// In en, this message translates to:
  /// **'Explanation:'**
  String get explanationColon;

  /// No description provided for @correct.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get correct;

  /// No description provided for @wrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong'**
  String get wrong;

  /// No description provided for @unanswered.
  ///
  /// In en, this message translates to:
  /// **'Unanswered'**
  String get unanswered;

  /// No description provided for @total.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @jumpToChapter.
  ///
  /// In en, this message translates to:
  /// **'Jump to chapter'**
  String get jumpToChapter;

  /// No description provided for @chapterNumbers.
  ///
  /// In en, this message translates to:
  /// **'Q{numbers}'**
  String chapterNumbers(String numbers);

  /// No description provided for @chapterQuestion.
  ///
  /// In en, this message translates to:
  /// **'Question {number}'**
  String chapterQuestion(int number);

  /// No description provided for @chapterQuestionRange.
  ///
  /// In en, this message translates to:
  /// **'Questions {first}–{last}'**
  String chapterQuestionRange(int first, int last);

  /// No description provided for @sectionDisplayError.
  ///
  /// In en, this message translates to:
  /// **'This section could not be displayed.'**
  String get sectionDisplayError;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @searchQuestionBanksHint.
  ///
  /// In en, this message translates to:
  /// **'Search question banks…'**
  String get searchQuestionBanksHint;

  /// No description provided for @searchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTooltip;

  /// No description provided for @closeSearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get closeSearchTooltip;

  /// No description provided for @importPackageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Import Package'**
  String get importPackageTooltip;

  /// No description provided for @questionBanks.
  ///
  /// In en, this message translates to:
  /// **'Question Banks'**
  String get questionBanks;

  /// No description provided for @questionOf.
  ///
  /// In en, this message translates to:
  /// **'Question {current} of {total}'**
  String questionOf(int current, int total);

  /// No description provided for @answeredProgress.
  ///
  /// In en, this message translates to:
  /// **'{total} questions • {answered} studied ({percent}%)'**
  String answeredProgress(int total, int answered, int percent);

  /// No description provided for @questionsChapters.
  ///
  /// In en, this message translates to:
  /// **'{questions} questions • {chapters} chapters'**
  String questionsChapters(int questions, int chapters);

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick Actions'**
  String get quickActions;

  /// No description provided for @importingPackage.
  ///
  /// In en, this message translates to:
  /// **'Importing Package'**
  String get importingPackage;

  /// No description provided for @deleteQuestionBank.
  ///
  /// In en, this message translates to:
  /// **'Delete Question Bank'**
  String get deleteQuestionBank;

  /// No description provided for @loadDemoBanks.
  ///
  /// In en, this message translates to:
  /// **'Load 7 Built-in Demo Banks'**
  String get loadDemoBanks;

  /// No description provided for @importFromFile.
  ///
  /// In en, this message translates to:
  /// **'Import from File (.ezp)'**
  String get importFromFile;

  /// No description provided for @readyToPractice.
  ///
  /// In en, this message translates to:
  /// **'Ready to Practice'**
  String get readyToPractice;

  /// No description provided for @readyToPracticeMessage.
  ///
  /// In en, this message translates to:
  /// **'Load 7 built-in sample question banks covering all question types to test immediately, or import your own study packages.'**
  String get readyToPracticeMessage;

  /// No description provided for @readyToPracticePureMessage.
  ///
  /// In en, this message translates to:
  /// **'Import a .ezp question package from your device to start learning.'**
  String get readyToPracticePureMessage;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\"'**
  String noResults(String query);

  /// No description provided for @tryDifferentSearch.
  ///
  /// In en, this message translates to:
  /// **'Try a different search keyword.'**
  String get tryDifferentSearch;

  /// No description provided for @importedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported \"{name}\" successfully'**
  String importedSuccess(String name);

  /// No description provided for @alreadyInLibrary.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is already in your library'**
  String alreadyInLibrary(String name);

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String importFailed(String error);

  /// No description provided for @demoLoaded.
  ///
  /// In en, this message translates to:
  /// **'Successfully loaded {count} demo question banks!'**
  String demoLoaded(int count);

  /// No description provided for @selectingFile.
  ///
  /// In en, this message translates to:
  /// **'Selecting file...'**
  String get selectingFile;

  /// No description provided for @loadingDemoBanks.
  ///
  /// In en, this message translates to:
  /// **'Loading sample question banks...'**
  String get loadingDemoBanks;

  /// No description provided for @viewDetailsChapters.
  ///
  /// In en, this message translates to:
  /// **'View Details & Chapters'**
  String get viewDetailsChapters;

  /// No description provided for @resumePractice.
  ///
  /// In en, this message translates to:
  /// **'Resume Practice'**
  String get resumePractice;

  /// No description provided for @startPractice.
  ///
  /// In en, this message translates to:
  /// **'Start Practice'**
  String get startPractice;

  /// No description provided for @previewQuestions.
  ///
  /// In en, this message translates to:
  /// **'Preview Questions'**
  String get previewQuestions;

  /// No description provided for @previewQuestionsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View answers without changing your progress'**
  String get previewQuestionsSubtitle;

  /// No description provided for @questionsChaptersInline.
  ///
  /// In en, this message translates to:
  /// **'{questions, plural, =1{1 question} other{{questions} questions}} · {chapters, plural, =1{1 chapter} other{{chapters} chapters}}'**
  String questionsChaptersInline(int questions, int chapters);

  /// No description provided for @learningOverview.
  ///
  /// In en, this message translates to:
  /// **'Bank and chapter progress'**
  String get learningOverview;

  /// No description provided for @answered.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get answered;

  /// No description provided for @accuracy.
  ///
  /// In en, this message translates to:
  /// **'Accuracy'**
  String get accuracy;

  /// No description provided for @chaptersSections.
  ///
  /// In en, this message translates to:
  /// **'Chapters & Sections'**
  String get chaptersSections;

  /// No description provided for @noChapters.
  ///
  /// In en, this message translates to:
  /// **'No chapters available.'**
  String get noChapters;

  /// No description provided for @questionCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 question} other{{count} questions}}'**
  String questionCount(int count);

  /// No description provided for @practiceAllChapter.
  ///
  /// In en, this message translates to:
  /// **'Practice All Chapter Questions'**
  String get practiceAllChapter;

  /// No description provided for @clearStudyRecords.
  ///
  /// In en, this message translates to:
  /// **'Clear Study Records'**
  String get clearStudyRecords;

  /// No description provided for @clearRecordsMessage.
  ///
  /// In en, this message translates to:
  /// **'Clear all practice rounds, answers, drafts, test history and AI chats for this question bank? Starred questions are kept. This cannot be undone.'**
  String get clearRecordsMessage;

  /// No description provided for @clearRecords.
  ///
  /// In en, this message translates to:
  /// **'Clear Records'**
  String get clearRecords;

  /// No description provided for @confirmDeletion.
  ///
  /// In en, this message translates to:
  /// **'Confirm Deletion'**
  String get confirmDeletion;

  /// No description provided for @deleteQuestionBankMessage.
  ///
  /// In en, this message translates to:
  /// **'Deleting “{name}” removes its practice records, starred questions, AI chats and unfinished tests. Submitted tests and their resources are kept. This cannot be undone.'**
  String deleteQuestionBankMessage(String name);

  /// No description provided for @answerLabel.
  ///
  /// In en, this message translates to:
  /// **'Answer: {answer}'**
  String answerLabel(String answer);

  /// No description provided for @quiz.
  ///
  /// In en, this message translates to:
  /// **'Quiz'**
  String get quiz;

  /// No description provided for @noQuestionsSection.
  ///
  /// In en, this message translates to:
  /// **'No questions in this section'**
  String get noQuestionsSection;

  /// No description provided for @noQuestionsMessage.
  ///
  /// In en, this message translates to:
  /// **'Try selecting a different chapter or mode.'**
  String get noQuestionsMessage;

  /// No description provided for @chapters.
  ///
  /// In en, this message translates to:
  /// **'Chapters'**
  String get chapters;

  /// No description provided for @overview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// No description provided for @resetThisQuestion.
  ///
  /// In en, this message translates to:
  /// **'Reset this question'**
  String get resetThisQuestion;

  /// No description provided for @showExplanationAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Show Explanation & Analysis'**
  String get showExplanationAnalysis;

  /// No description provided for @aiTutor.
  ///
  /// In en, this message translates to:
  /// **'AI Tutor'**
  String get aiTutor;

  /// No description provided for @aiConsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Share with a third-party AI?'**
  String get aiConsentTitle;

  /// No description provided for @aiConsentMessage.
  ///
  /// In en, this message translates to:
  /// **'{provider}\n{origin}\n\nTo answer you, this service receives your message, this chat’s history, tutor instructions, the question details enabled in Settings, and your answer and result when available. Your API key authenticates each request. The provider’s privacy policy applies.\n\nPermission lasts until you leave practice or test review. Tap the lock to withdraw it sooner.'**
  String aiConsentMessage(String provider, String origin);

  /// No description provided for @aiConsentSend.
  ///
  /// In en, this message translates to:
  /// **'Allow and send'**
  String get aiConsentSend;

  /// No description provided for @aiConsentRevoke.
  ///
  /// In en, this message translates to:
  /// **'Withdraw AI sharing permission'**
  String get aiConsentRevoke;

  /// No description provided for @aiConsentRevoked.
  ///
  /// In en, this message translates to:
  /// **'Permission withdrawn. You’ll be asked again before sending.'**
  String get aiConsentRevoked;

  /// No description provided for @aiConsentInvalidTarget.
  ///
  /// In en, this message translates to:
  /// **'Check the AI service address in Settings before sending.'**
  String get aiConsentInvalidTarget;

  /// No description provided for @aiConsentChanged.
  ///
  /// In en, this message translates to:
  /// **'Sharing settings changed. Nothing was sent. Retry to review the recipient.'**
  String get aiConsentChanged;

  /// No description provided for @overviewProgress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get overviewProgress;

  /// No description provided for @questionRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from 1 to {total}'**
  String questionRange(int total);

  /// No description provided for @questionOverview.
  ///
  /// In en, this message translates to:
  /// **'Question Overview ({total})'**
  String questionOverview(int total);

  /// No description provided for @correctCount.
  ///
  /// In en, this message translates to:
  /// **'Correct ({count})'**
  String correctCount(int count);

  /// No description provided for @wrongCount.
  ///
  /// In en, this message translates to:
  /// **'Wrong ({count})'**
  String wrongCount(int count);

  /// No description provided for @pendingCount.
  ///
  /// In en, this message translates to:
  /// **'Pending ({count})'**
  String pendingCount(int count);

  /// No description provided for @answerBack.
  ///
  /// In en, this message translates to:
  /// **'ANSWER / BACK'**
  String get answerBack;

  /// No description provided for @questionFront.
  ///
  /// In en, this message translates to:
  /// **'QUESTION / FRONT'**
  String get questionFront;

  /// No description provided for @tapToFlip.
  ///
  /// In en, this message translates to:
  /// **'Tap to flip and reveal answer'**
  String get tapToFlip;

  /// No description provided for @tapToFlipBack.
  ///
  /// In en, this message translates to:
  /// **'Tap to flip back'**
  String get tapToFlipBack;

  /// No description provided for @selectionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectionCount(int count);

  /// No description provided for @missedChoices.
  ///
  /// In en, this message translates to:
  /// **'Missed {keys}'**
  String missedChoices(String keys);

  /// No description provided for @wrongChoices.
  ///
  /// In en, this message translates to:
  /// **'Incorrect {keys}'**
  String wrongChoices(String keys);

  /// No description provided for @nextWithoutChecking.
  ///
  /// In en, this message translates to:
  /// **'Next question, keep selection'**
  String get nextWithoutChecking;

  /// No description provided for @practiceUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this change. Try again.'**
  String get practiceUpdateFailed;

  /// No description provided for @singleChoice.
  ///
  /// In en, this message translates to:
  /// **'Single choice'**
  String get singleChoice;

  /// No description provided for @multiSelect.
  ///
  /// In en, this message translates to:
  /// **'Multi-select'**
  String get multiSelect;

  /// No description provided for @choiceCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct'**
  String get choiceCorrect;

  /// No description provided for @choiceIncorrect.
  ///
  /// In en, this message translates to:
  /// **'Incorrect'**
  String get choiceIncorrect;

  /// No description provided for @choiceMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get choiceMissed;

  /// No description provided for @choiceAnswer.
  ///
  /// In en, this message translates to:
  /// **'Correct answer'**
  String get choiceAnswer;

  /// No description provided for @checkAnswer.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get checkAnswer;

  /// No description provided for @typeAnswerHint.
  ///
  /// In en, this message translates to:
  /// **'Type your answer here...'**
  String get typeAnswerHint;

  /// No description provided for @answerForBlankHint.
  ///
  /// In en, this message translates to:
  /// **'Answer for blank {index}...'**
  String answerForBlankHint(int index);

  /// No description provided for @blank.
  ///
  /// In en, this message translates to:
  /// **'Blank {index}'**
  String blank(int index);

  /// No description provided for @yourAnswer.
  ///
  /// In en, this message translates to:
  /// **'Your Answer'**
  String get yourAnswer;

  /// No description provided for @noAnswer.
  ///
  /// In en, this message translates to:
  /// **'(No answer)'**
  String get noAnswer;

  /// No description provided for @correctAnswer.
  ///
  /// In en, this message translates to:
  /// **'Correct: {expected}'**
  String correctAnswer(String expected);

  /// No description provided for @askAboutQuestion.
  ///
  /// In en, this message translates to:
  /// **'Ask about this question...'**
  String get askAboutQuestion;

  /// No description provided for @newSession.
  ///
  /// In en, this message translates to:
  /// **'New Session'**
  String get newSession;

  /// No description provided for @deleteSessionMessage.
  ///
  /// In en, this message translates to:
  /// **'All messages in this chat will be permanently deleted.'**
  String get deleteSessionMessage;

  /// No description provided for @deleteCurrentSession.
  ///
  /// In en, this message translates to:
  /// **'Delete Current Session'**
  String get deleteCurrentSession;

  /// No description provided for @session.
  ///
  /// In en, this message translates to:
  /// **'Session {index}'**
  String session(int index);

  /// No description provided for @questionExplanation.
  ///
  /// In en, this message translates to:
  /// **'Question Explanation'**
  String get questionExplanation;

  /// No description provided for @chat.
  ///
  /// In en, this message translates to:
  /// **'Chat {index}'**
  String chat(int index);

  /// No description provided for @aiError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String aiError(String error);

  /// No description provided for @stoppedSuffix.
  ///
  /// In en, this message translates to:
  /// **'{text} (Stopped)'**
  String stoppedSuffix(String text);

  /// No description provided for @submitAnswers.
  ///
  /// In en, this message translates to:
  /// **'Submit Answers'**
  String get submitAnswers;

  /// No description provided for @testResults.
  ///
  /// In en, this message translates to:
  /// **'Test Results'**
  String get testResults;

  /// No description provided for @notEnoughQuestions.
  ///
  /// In en, this message translates to:
  /// **'Not enough questions to generate test'**
  String get notEnoughQuestions;

  /// No description provided for @submitTest.
  ///
  /// In en, this message translates to:
  /// **'Submit Test'**
  String get submitTest;

  /// No description provided for @submitTestMessage.
  ///
  /// In en, this message translates to:
  /// **'Are you ready to submit your test? You have answered {answered} of {total} questions.'**
  String submitTestMessage(int answered, int total);

  /// No description provided for @answerSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Answer could not be saved. Please retry.'**
  String get answerSaveFailed;

  /// No description provided for @resultsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Test results could not be saved. Please retry.'**
  String get resultsSaveFailed;

  /// No description provided for @questionAnsweredCount.
  ///
  /// In en, this message translates to:
  /// **'{count} answered'**
  String questionAnsweredCount(int count);

  /// No description provided for @excellentWork.
  ///
  /// In en, this message translates to:
  /// **'Excellent work!'**
  String get excellentWork;

  /// No description provided for @passed.
  ///
  /// In en, this message translates to:
  /// **'Passed!'**
  String get passed;

  /// No description provided for @needsMorePractice.
  ///
  /// In en, this message translates to:
  /// **'Needs more practice'**
  String get needsMorePractice;

  /// No description provided for @timeSpent.
  ///
  /// In en, this message translates to:
  /// **'Time spent: {time}'**
  String timeSpent(String time);

  /// No description provided for @questionReview.
  ///
  /// In en, this message translates to:
  /// **'Question Review'**
  String get questionReview;

  /// No description provided for @notAnsweredAnswer.
  ///
  /// In en, this message translates to:
  /// **'Not answered • Answer: {answer}'**
  String notAnsweredAnswer(String answer);

  /// No description provided for @yourAnswerCorrect.
  ///
  /// In en, this message translates to:
  /// **'Your answer: {your} • Correct: {correct}'**
  String yourAnswerCorrect(String your, String correct);

  /// No description provided for @testTitle.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get testTitle;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @preferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @practiceFeedback.
  ///
  /// In en, this message translates to:
  /// **'Practice & Feedback'**
  String get practiceFeedback;

  /// No description provided for @dataStorage.
  ///
  /// In en, this message translates to:
  /// **'Data & Storage'**
  String get dataStorage;

  /// No description provided for @privacyTitle.
  ///
  /// In en, this message translates to:
  /// **'Privacy & Data'**
  String get privacyTitle;

  /// No description provided for @privacyDeviceTitle.
  ///
  /// In en, this message translates to:
  /// **'On this device'**
  String get privacyDeviceTitle;

  /// No description provided for @privacyDeviceBody.
  ///
  /// In en, this message translates to:
  /// **'GotIt stores question banks, practice rounds, drafts, answers, stars, tests and AI chats on this device. Displaying an online image in a question or chat can contact the image host.'**
  String get privacyDeviceBody;

  /// No description provided for @privacyBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup files'**
  String get privacyBackupTitle;

  /// No description provided for @privacyBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Backups of one bank or the full library include study records, local images and AI chats. GotIt does not encrypt these files. Keep them private. App settings and saved API keys are excluded.'**
  String get privacyBackupBody;

  /// No description provided for @privacyAiTitle.
  ///
  /// In en, this message translates to:
  /// **'Sharing with AI Tutor'**
  String get privacyAiTitle;

  /// No description provided for @privacyAiProvider.
  ///
  /// In en, this message translates to:
  /// **'Your current provider is {provider}. Before your first message in practice or test review, check the service address and confirm sharing. Permission expires when you leave. Tap the lock to withdraw it sooner.'**
  String privacyAiProvider(String provider);

  /// No description provided for @privacyAiBody.
  ///
  /// In en, this message translates to:
  /// **'The service receives your message, chat history, tutor instructions, the question details enabled in AI Tutor settings and, when available, your answer and result. The provider’s privacy policy applies.'**
  String get privacyAiBody;

  /// No description provided for @privacyKeysTitle.
  ///
  /// In en, this message translates to:
  /// **'API keys'**
  String get privacyKeysTitle;

  /// No description provided for @privacyKeysBody.
  ///
  /// In en, this message translates to:
  /// **'GotIt keeps each provider’s key in secure device storage. Chats and connection tests use the key to authenticate with the configured service. To remove a key, select the provider in Settings → AI Tutor and clear the API Key field.'**
  String get privacyKeysBody;

  /// No description provided for @privacyDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get privacyDiagnosticsTitle;

  /// No description provided for @privacyDiagnosticsBody.
  ///
  /// In en, this message translates to:
  /// **'GotIt saves error details, stack traces, app version and platform in local logs. You can export a log from Settings → Data & Storage.'**
  String get privacyDiagnosticsBody;

  /// No description provided for @privacyDiagnosticsLocal.
  ///
  /// In en, this message translates to:
  /// **'GotIt saves logs on this device and never uploads crash reports automatically. You choose whether to share a log.'**
  String get privacyDiagnosticsLocal;

  /// No description provided for @privacyDiagnosticsRemote.
  ///
  /// In en, this message translates to:
  /// **'This version can also send crash reports to Sentry automatically to help diagnose errors. Screenshots are disabled.'**
  String get privacyDiagnosticsRemote;

  /// No description provided for @privacyDeletionTitle.
  ///
  /// In en, this message translates to:
  /// **'Deleting records'**
  String get privacyDeletionTitle;

  /// No description provided for @privacyDeletionBody.
  ///
  /// In en, this message translates to:
  /// **'Deleting a bank keeps submitted tests. Delete them separately in Test History. To remove all banks, study records and chats, go to Settings → Data & Storage → Reset All Data.'**
  String get privacyDeletionBody;

  /// No description provided for @privacyDeletionLimits.
  ///
  /// In en, this message translates to:
  /// **'This reset leaves preferences, API keys, diagnostic logs, exported files and copies held by AI providers in place.'**
  String get privacyDeletionLimits;

  /// No description provided for @data.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get data;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'GotIt · Version {version}'**
  String versionLabel(String version);

  /// No description provided for @versionLabelDev.
  ///
  /// In en, this message translates to:
  /// **'GotIt Dev · Version {version}'**
  String versionLabelDev(String version);

  /// No description provided for @craftedFor.
  ///
  /// In en, this message translates to:
  /// **'Crafted for focused, deliberate, and delightful learning'**
  String get craftedFor;

  /// No description provided for @bankCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 question bank} other{{count} question banks}}'**
  String bankCount(int count);

  /// No description provided for @testQuestionCountQs.
  ///
  /// In en, this message translates to:
  /// **'{count} Qs'**
  String testQuestionCountQs(int count);

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose between Light, Dark, or automatically match your system appearance.'**
  String get themeDescription;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageDescription.
  ///
  /// In en, this message translates to:
  /// **'Choose your preferred display language for navigation, controls, and prompts.'**
  String get languageDescription;

  /// No description provided for @studyQuizExperience.
  ///
  /// In en, this message translates to:
  /// **'Study & Quiz Experience'**
  String get studyQuizExperience;

  /// No description provided for @studyQuizDescription.
  ///
  /// In en, this message translates to:
  /// **'Auto Advance moves on after a correct answer unless you have multiple selections or an explanation to read. Scrolling pauses it. Ascending Pitch raises the chime during a correct streak.'**
  String get studyQuizDescription;

  /// No description provided for @autoAdvance.
  ///
  /// In en, this message translates to:
  /// **'Auto Advance'**
  String get autoAdvance;

  /// No description provided for @showExplanations.
  ///
  /// In en, this message translates to:
  /// **'Show Explanations'**
  String get showExplanations;

  /// No description provided for @progressBar.
  ///
  /// In en, this message translates to:
  /// **'Progress Bar'**
  String get progressBar;

  /// No description provided for @soundEffects.
  ///
  /// In en, this message translates to:
  /// **'Sound Effects'**
  String get soundEffects;

  /// No description provided for @ascendingPitch.
  ///
  /// In en, this message translates to:
  /// **'Ascending Pitch Streak'**
  String get ascendingPitch;

  /// No description provided for @hapticOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get hapticOff;

  /// No description provided for @hapticGentle.
  ///
  /// In en, this message translates to:
  /// **'Gentle'**
  String get hapticGentle;

  /// No description provided for @hapticStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get hapticStandard;

  /// No description provided for @hapticGentleHint.
  ///
  /// In en, this message translates to:
  /// **'Only when you check an answer'**
  String get hapticGentleHint;

  /// No description provided for @hapticStandardHint.
  ///
  /// In en, this message translates to:
  /// **'Selections, answers and streaks'**
  String get hapticStandardHint;

  /// No description provided for @hapticFeedback.
  ///
  /// In en, this message translates to:
  /// **'Haptic Feedback'**
  String get hapticFeedback;

  /// No description provided for @confettiCelebration.
  ///
  /// In en, this message translates to:
  /// **'Confetti Celebration'**
  String get confettiCelebration;

  /// No description provided for @testQuestionCount.
  ///
  /// In en, this message translates to:
  /// **'Test Question Count'**
  String get testQuestionCount;

  /// No description provided for @customModel.
  ///
  /// In en, this message translates to:
  /// **'Custom Model...'**
  String get customModel;

  /// No description provided for @customModelHint.
  ///
  /// In en, this message translates to:
  /// **'Enter model ID (e.g. deepseek-flash, gpt-6-luna)'**
  String get customModelHint;

  /// No description provided for @customBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Custom Base URL'**
  String get customBaseUrl;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get apiKey;

  /// No description provided for @apiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Enter provider API key'**
  String get apiKeyHint;

  /// No description provided for @systemPersona.
  ///
  /// In en, this message translates to:
  /// **'System Persona'**
  String get systemPersona;

  /// No description provided for @systemPersonaDescription.
  ///
  /// In en, this message translates to:
  /// **'Defines the AI tutor pedagogical tone, explanation style, and reasoning depth.'**
  String get systemPersonaDescription;

  /// No description provided for @systemPersonaHint.
  ///
  /// In en, this message translates to:
  /// **'Instructions guiding tutor tone and explanation depth...'**
  String get systemPersonaHint;

  /// No description provided for @tutorPromptContext.
  ///
  /// In en, this message translates to:
  /// **'Tutor Prompt Context Inclusions'**
  String get tutorPromptContext;

  /// No description provided for @tutorPromptContextDescription.
  ///
  /// In en, this message translates to:
  /// **'Specifies which question components from the active bank are injected into the prompt context when asking the AI tutor for an explanation.'**
  String get tutorPromptContextDescription;

  /// No description provided for @questionStem.
  ///
  /// In en, this message translates to:
  /// **'Question Stem'**
  String get questionStem;

  /// No description provided for @answerChoices.
  ///
  /// In en, this message translates to:
  /// **'Answer Choices'**
  String get answerChoices;

  /// No description provided for @correctAnswerLabel.
  ///
  /// In en, this message translates to:
  /// **'Correct Answer'**
  String get correctAnswerLabel;

  /// No description provided for @officialExplanation.
  ///
  /// In en, this message translates to:
  /// **'Official Explanation'**
  String get officialExplanation;

  /// No description provided for @testAiGateway.
  ///
  /// In en, this message translates to:
  /// **'Test AI Gateway Connection'**
  String get testAiGateway;

  /// No description provided for @testingConnection.
  ///
  /// In en, this message translates to:
  /// **'Testing Connection...'**
  String get testingConnection;

  /// No description provided for @connectedIn.
  ///
  /// In en, this message translates to:
  /// **'Connected in {latency}'**
  String connectedIn(String latency);

  /// No description provided for @systemPromptRestored.
  ///
  /// In en, this message translates to:
  /// **'System prompt restored to default.'**
  String get systemPromptRestored;

  /// No description provided for @effortLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get effortLow;

  /// No description provided for @effortMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get effortMedium;

  /// No description provided for @effortHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get effortHigh;

  /// No description provided for @aiConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get aiConnection;

  /// No description provided for @aiConnectionDescription.
  ///
  /// In en, this message translates to:
  /// **'API keys are kept in the platform secure store (Android KeyStore / iOS Keychain) and are never written to preferences or backups.'**
  String get aiConnectionDescription;

  /// No description provided for @aiProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get aiProviderLabel;

  /// No description provided for @aiProtocolLabel.
  ///
  /// In en, this message translates to:
  /// **'Protocol'**
  String get aiProtocolLabel;

  /// No description provided for @aiModelLabel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get aiModelLabel;

  /// No description provided for @aiModelReasoning.
  ///
  /// In en, this message translates to:
  /// **'Model & Reasoning'**
  String get aiModelReasoning;

  /// No description provided for @aiModelReasoningDescription.
  ///
  /// In en, this message translates to:
  /// **'Auto lets the model decide how much to reason. Reasoning models always reason; a level only bounds it. Higher levels are slower and use more tokens.'**
  String get aiModelReasoningDescription;

  /// No description provided for @sampleDataQa.
  ///
  /// In en, this message translates to:
  /// **'Sample Data & QA'**
  String get sampleDataQa;

  /// No description provided for @sampleDataDescription.
  ///
  /// In en, this message translates to:
  /// **'Seeds 7 verified question banks covering Multiple Choice, True/False, Fill in Blank, Cloze, Flashcards, and Reading Passage.'**
  String get sampleDataDescription;

  /// No description provided for @builtInDemoBanks.
  ///
  /// In en, this message translates to:
  /// **'Built-in Demo Banks'**
  String get builtInDemoBanks;

  /// No description provided for @backupRestore.
  ///
  /// In en, this message translates to:
  /// **'Backup & Restore'**
  String get backupRestore;

  /// No description provided for @backupDescription.
  ///
  /// In en, this message translates to:
  /// **'Export all banks here, or choose Export bank and progress from a bank’s quick actions. Restore either type of .gotitbackup file here. Backups include personal answers and AI chats.'**
  String get backupDescription;

  /// No description provided for @exportBackup.
  ///
  /// In en, this message translates to:
  /// **'Export Library Backup'**
  String get exportBackup;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore from Backup'**
  String get restoreBackup;

  /// No description provided for @storageMetrics.
  ///
  /// In en, this message translates to:
  /// **'Storage Metrics'**
  String get storageMetrics;

  /// No description provided for @storageMetricsDescription.
  ///
  /// In en, this message translates to:
  /// **'Relational entity counts recorded in local SQLite database (quiz.db).'**
  String get storageMetricsDescription;

  /// No description provided for @dataManagement.
  ///
  /// In en, this message translates to:
  /// **'Data Management'**
  String get dataManagement;

  /// No description provided for @dataManagementDescription.
  ///
  /// In en, this message translates to:
  /// **'Permanently wipes all imported question banks, sessions, and answer history. This action cannot be undone.'**
  String get dataManagementDescription;

  /// No description provided for @clearAllDatabaseData.
  ///
  /// In en, this message translates to:
  /// **'Clear All Database Data'**
  String get clearAllDatabaseData;

  /// No description provided for @resetAllData.
  ///
  /// In en, this message translates to:
  /// **'Reset All Data'**
  String get resetAllData;

  /// No description provided for @resetAllDataMessage.
  ///
  /// In en, this message translates to:
  /// **'This will permanently erase all question banks, study sessions, answer history, and starred questions. This action cannot be undone.'**
  String get resetAllDataMessage;

  /// No description provided for @allDataReset.
  ///
  /// In en, this message translates to:
  /// **'All database records have been reset.'**
  String get allDataReset;

  /// No description provided for @backupCreated.
  ///
  /// In en, this message translates to:
  /// **'Backup created: {banks} banks, {questions} questions.'**
  String backupCreated(int banks, int questions);

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'Backup failed: {error}'**
  String backupFailed(String error);

  /// No description provided for @selectBackup.
  ///
  /// In en, this message translates to:
  /// **'Select a GotIt backup'**
  String get selectBackup;

  /// No description provided for @restoreLibraryBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore Library Backup'**
  String get restoreLibraryBackup;

  /// No description provided for @restoreMessage.
  ///
  /// In en, this message translates to:
  /// **'This replaces every question bank, answer record, starred question, and AI conversation with the contents of the backup. The current data is kept as a rollback file only until the restore finishes. This cannot be undone afterwards.'**
  String get restoreMessage;

  /// No description provided for @restoreBackupConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore Backup'**
  String get restoreBackupConfirm;

  /// No description provided for @validatingBackup.
  ///
  /// In en, this message translates to:
  /// **'Validating backup...'**
  String get validatingBackup;

  /// No description provided for @restoreComplete.
  ///
  /// In en, this message translates to:
  /// **'Restore complete'**
  String get restoreComplete;

  /// No description provided for @restoredSummary.
  ///
  /// In en, this message translates to:
  /// **'Restored {banks} banks and {questions} questions. The application will reload the restored library.'**
  String restoredSummary(int banks, int questions);

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed: {error}'**
  String restoreFailed(String error);

  /// No description provided for @preparingBackup.
  ///
  /// In en, this message translates to:
  /// **'Preparing backup...'**
  String get preparingBackup;

  /// No description provided for @preparingDemo.
  ///
  /// In en, this message translates to:
  /// **'Preparing built-in demo packages...'**
  String get preparingDemo;

  /// No description provided for @banks.
  ///
  /// In en, this message translates to:
  /// **'Banks'**
  String get banks;

  /// No description provided for @questions.
  ///
  /// In en, this message translates to:
  /// **'Questions'**
  String get questions;

  /// No description provided for @sessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessions;

  /// No description provided for @records.
  ///
  /// In en, this message translates to:
  /// **'Records'**
  String get records;

  /// No description provided for @startupTitle.
  ///
  /// In en, this message translates to:
  /// **'GotIt could not start safely'**
  String get startupTitle;

  /// No description provided for @startupMessage.
  ///
  /// In en, this message translates to:
  /// **'GotIt couldn’t open the library or secure storage. Keep the app and its data on this device and try again later.'**
  String get startupMessage;

  /// No description provided for @startupStorageFull.
  ///
  /// In en, this message translates to:
  /// **'There isn’t enough space on this device. Free up space elsewhere and try again. Keep GotIt installed and its data intact.'**
  String get startupStorageFull;

  /// No description provided for @startupUpdateRequired.
  ///
  /// In en, this message translates to:
  /// **'A newer version of GotIt saved this library. Update GotIt in place without uninstalling it or clearing app data.'**
  String get startupUpdateRequired;

  /// No description provided for @startupRecoveryRequired.
  ///
  /// In en, this message translates to:
  /// **'GotIt paused startup because it couldn’t verify your library. Keep the app installed and preserve its data and your backups. Email me@hihusky.com for help. Do not send backups or API keys.'**
  String get startupRecoveryRequired;

  /// No description provided for @creatingSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Creating database snapshot...'**
  String get creatingSnapshot;

  /// No description provided for @hashingSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Hashing database snapshot...'**
  String get hashingSnapshot;

  /// No description provided for @packingArchive.
  ///
  /// In en, this message translates to:
  /// **'Packing archive...'**
  String get packingArchive;

  /// No description provided for @packingAssets.
  ///
  /// In en, this message translates to:
  /// **'Packing assets...'**
  String get packingAssets;

  /// No description provided for @backupComplete.
  ///
  /// In en, this message translates to:
  /// **'Backup complete.'**
  String get backupComplete;

  /// No description provided for @readingArchive.
  ///
  /// In en, this message translates to:
  /// **'Reading backup archive...'**
  String get readingArchive;

  /// No description provided for @validatingDatabase.
  ///
  /// In en, this message translates to:
  /// **'Validating database...'**
  String get validatingDatabase;

  /// No description provided for @installingBackup.
  ///
  /// In en, this message translates to:
  /// **'Installing backup...'**
  String get installingBackup;

  /// No description provided for @backupShareText.
  ///
  /// In en, this message translates to:
  /// **'GotIt library backup ({banks} banks, {questions} questions)'**
  String backupShareText(int banks, int questions);

  /// No description provided for @importDemoBanks.
  ///
  /// In en, this message translates to:
  /// **'Import 7 Built-in Demo Banks'**
  String get importDemoBanks;

  /// No description provided for @readingPackage.
  ///
  /// In en, this message translates to:
  /// **'Reading package...'**
  String get readingPackage;

  /// No description provided for @verifyingPackage.
  ///
  /// In en, this message translates to:
  /// **'Verifying and parsing package...'**
  String get verifyingPackage;

  /// No description provided for @savingQuestions.
  ///
  /// In en, this message translates to:
  /// **'Saving questions...'**
  String get savingQuestions;

  /// No description provided for @importComplete.
  ///
  /// In en, this message translates to:
  /// **'Import complete.'**
  String get importComplete;

  /// No description provided for @loadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this content.'**
  String get loadFailed;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgain;

  /// No description provided for @aiKeyMissing.
  ///
  /// In en, this message translates to:
  /// **'AI API key is not configured. Add it in Settings → AI Tutor.'**
  String get aiKeyMissing;

  /// No description provided for @aiTimeout.
  ///
  /// In en, this message translates to:
  /// **'The AI provider did not respond in time. Reasoning models can take a while to start; try again or choose a lower reasoning level.'**
  String get aiTimeout;

  /// No description provided for @exportDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Export Diagnostics'**
  String get exportDiagnostics;

  /// No description provided for @diagnosticsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No local diagnostics are available yet.'**
  String get diagnosticsUnavailable;

  /// No description provided for @diagnosticsExport.
  ///
  /// In en, this message translates to:
  /// **'GotIt diagnostics'**
  String get diagnosticsExport;

  /// No description provided for @continueWithoutAi.
  ///
  /// In en, this message translates to:
  /// **'Continue without AI'**
  String get continueWithoutAi;

  /// No description provided for @secureStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Secure storage is unavailable. Your API key was not saved.'**
  String get secureStorageUnavailable;

  /// No description provided for @navTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get navTest;

  /// No description provided for @star.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get star;

  /// No description provided for @unstar.
  ///
  /// In en, this message translates to:
  /// **'Remove star'**
  String get unstar;

  /// No description provided for @reviewMistakes.
  ///
  /// In en, this message translates to:
  /// **'Mistakes'**
  String get reviewMistakes;

  /// No description provided for @reviewStarred.
  ///
  /// In en, this message translates to:
  /// **'Starred'**
  String get reviewStarred;

  /// No description provided for @starredCount.
  ///
  /// In en, this message translates to:
  /// **'Starred ({count})'**
  String starredCount(int count);

  /// No description provided for @newTest.
  ///
  /// In en, this message translates to:
  /// **'New Test'**
  String get newTest;

  /// No description provided for @questionBank.
  ///
  /// In en, this message translates to:
  /// **'Question Bank'**
  String get questionBank;

  /// No description provided for @testScope.
  ///
  /// In en, this message translates to:
  /// **'Scope'**
  String get testScope;

  /// No description provided for @wholeBook.
  ///
  /// In en, this message translates to:
  /// **'Entire Question Bank'**
  String get wholeBook;

  /// No description provided for @startTest.
  ///
  /// In en, this message translates to:
  /// **'Start Test'**
  String get startTest;

  /// No description provided for @questionMap.
  ///
  /// In en, this message translates to:
  /// **'Question Map'**
  String get questionMap;

  /// No description provided for @testHistory.
  ///
  /// In en, this message translates to:
  /// **'Test History'**
  String get testHistory;

  /// No description provided for @noTestsYet.
  ///
  /// In en, this message translates to:
  /// **'No tests yet'**
  String get noTestsYet;

  /// No description provided for @noTestsYetMessage.
  ///
  /// In en, this message translates to:
  /// **'Configure a test above to evaluate yourself.'**
  String get noTestsYetMessage;

  /// No description provided for @noBanksForTest.
  ///
  /// In en, this message translates to:
  /// **'No question banks'**
  String get noBanksForTest;

  /// No description provided for @noBanksForTestMessage.
  ///
  /// In en, this message translates to:
  /// **'Import a question bank in Library to start testing.'**
  String get noBanksForTestMessage;

  /// No description provided for @archivedQuestionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The original question is no longer available.'**
  String get archivedQuestionUnavailable;

  /// No description provided for @deleteTestRecord.
  ///
  /// In en, this message translates to:
  /// **'Delete Test Record?'**
  String get deleteTestRecord;

  /// No description provided for @deleteTestRecordMessage.
  ///
  /// In en, this message translates to:
  /// **'This test result will be permanently removed.'**
  String get deleteTestRecordMessage;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @practiceTestMistakes.
  ///
  /// In en, this message translates to:
  /// **'Practice Test Mistakes'**
  String get practiceTestMistakes;

  /// No description provided for @relativeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get relativeJustNow;

  /// No description provided for @relativeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count}m ago'**
  String relativeMinutes(int count);

  /// No description provided for @relativeHours.
  ///
  /// In en, this message translates to:
  /// **'{count}h ago'**
  String relativeHours(int count);

  /// No description provided for @relativeDays.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String relativeDays(int count);

  /// No description provided for @chapterCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 chapter} other{{count} chapters}}'**
  String chapterCount(int count);

  /// No description provided for @answeredAccuracy.
  ///
  /// In en, this message translates to:
  /// **'{answered}/{total} answered · {accuracy}% correct'**
  String answeredAccuracy(int answered, int total, int accuracy);

  /// No description provided for @notStarted.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get notStarted;

  /// No description provided for @continuePractice.
  ///
  /// In en, this message translates to:
  /// **'Continue Practice'**
  String get continuePractice;

  /// No description provided for @testHistorySummary.
  ///
  /// In en, this message translates to:
  /// **'{correct}/{total} correct · {time}'**
  String testHistorySummary(int correct, int total, String time);

  /// No description provided for @aiTutorEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'How can I help with this question?'**
  String get aiTutorEmptyTitle;

  /// No description provided for @aiQuickPrompts.
  ///
  /// In en, this message translates to:
  /// **'Quick prompts'**
  String get aiQuickPrompts;

  /// No description provided for @aiQuickPromptsHelp.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder. Tap a prompt to edit it. The first available prompt is highlighted. Some prompts depend on the question or your answer.'**
  String get aiQuickPromptsHelp;

  /// No description provided for @aiQuickPromptAdd.
  ///
  /// In en, this message translates to:
  /// **'Add prompt'**
  String get aiQuickPromptAdd;

  /// No description provided for @aiQuickPromptEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit prompt'**
  String get aiQuickPromptEdit;

  /// No description provided for @aiQuickPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'Button label'**
  String get aiQuickPromptLabel;

  /// No description provided for @aiQuickPromptMessage.
  ///
  /// In en, this message translates to:
  /// **'Message to send'**
  String get aiQuickPromptMessage;

  /// No description provided for @aiQuickPromptSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get aiQuickPromptSave;

  /// No description provided for @aiQuickPromptResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset quick prompts?'**
  String get aiQuickPromptResetTitle;

  /// No description provided for @aiQuickPromptResetMessage.
  ///
  /// In en, this message translates to:
  /// **'This restores the original prompts and their order. Your edits and custom prompts will be removed.'**
  String get aiQuickPromptResetMessage;

  /// No description provided for @aiQuickPromptDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes the custom prompt from AI Tutor.'**
  String get aiQuickPromptDeleteMessage;

  /// No description provided for @aiQuickPromptResponseHint.
  ///
  /// In en, this message translates to:
  /// **'Use {token} to include your submitted answer.'**
  String aiQuickPromptResponseHint(String token);

  /// No description provided for @aiActionHint.
  ///
  /// In en, this message translates to:
  /// **'Give me a hint'**
  String get aiActionHint;

  /// No description provided for @aiActionSimpler.
  ///
  /// In en, this message translates to:
  /// **'Simpler method'**
  String get aiActionSimpler;

  /// No description provided for @aiActionMistake.
  ///
  /// In en, this message translates to:
  /// **'Where did I go wrong?'**
  String get aiActionMistake;

  /// No description provided for @aiActionMissed.
  ///
  /// In en, this message translates to:
  /// **'What did I miss?'**
  String get aiActionMissed;

  /// No description provided for @aiActionEvidence.
  ///
  /// In en, this message translates to:
  /// **'Find evidence'**
  String get aiActionEvidence;

  /// No description provided for @aiActionExplain.
  ///
  /// In en, this message translates to:
  /// **'Explain it'**
  String get aiActionExplain;

  /// No description provided for @aiActionWhyAnswer.
  ///
  /// In en, this message translates to:
  /// **'Why this answer?'**
  String get aiActionWhyAnswer;

  /// No description provided for @aiActionWrongOptions.
  ///
  /// In en, this message translates to:
  /// **'Other options'**
  String get aiActionWrongOptions;

  /// No description provided for @aiActionSteps.
  ///
  /// In en, this message translates to:
  /// **'Step by step'**
  String get aiActionSteps;

  /// No description provided for @aiActionConcept.
  ///
  /// In en, this message translates to:
  /// **'Key concept'**
  String get aiActionConcept;

  /// No description provided for @aiPromptExplain.
  ///
  /// In en, this message translates to:
  /// **'Explain this question'**
  String get aiPromptExplain;

  /// No description provided for @aiPromptWhyAnswer.
  ///
  /// In en, this message translates to:
  /// **'Why is this the correct answer?'**
  String get aiPromptWhyAnswer;

  /// No description provided for @aiPromptWrongOptions.
  ///
  /// In en, this message translates to:
  /// **'Why are the other options wrong?'**
  String get aiPromptWrongOptions;

  /// No description provided for @aiPromptStepByStep.
  ///
  /// In en, this message translates to:
  /// **'Walk me through it step by step'**
  String get aiPromptStepByStep;

  /// No description provided for @aiPromptKeyConcept.
  ///
  /// In en, this message translates to:
  /// **'What concept is this testing?'**
  String get aiPromptKeyConcept;

  /// No description provided for @aiJumpToLatest.
  ///
  /// In en, this message translates to:
  /// **'Jump to latest'**
  String get aiJumpToLatest;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @stopGenerating.
  ///
  /// In en, this message translates to:
  /// **'Stop generating'**
  String get stopGenerating;

  /// No description provided for @reasoning.
  ///
  /// In en, this message translates to:
  /// **'Reasoning'**
  String get reasoning;

  /// No description provided for @reasoningAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get reasoningAuto;

  /// No description provided for @aiConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get aiConnecting;

  /// No description provided for @aiReasoningInProgress.
  ///
  /// In en, this message translates to:
  /// **'Reasoning…'**
  String get aiReasoningInProgress;

  /// No description provided for @aiWriting.
  ///
  /// In en, this message translates to:
  /// **'Writing…'**
  String get aiWriting;

  /// No description provided for @aiRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get aiRetry;

  /// No description provided for @aiEmptyResponse.
  ///
  /// In en, this message translates to:
  /// **'The model finished without an answer. Try again, or pick a different model or reasoning level.'**
  String get aiEmptyResponse;

  /// No description provided for @aiRequestFailedDetail.
  ///
  /// In en, this message translates to:
  /// **'The AI request failed: {detail}'**
  String aiRequestFailedDetail(String detail);

  /// No description provided for @aiSetUpMessage.
  ///
  /// In en, this message translates to:
  /// **'Connect your AI provider for hints and step-by-step explanations.'**
  String get aiSetUpMessage;

  /// No description provided for @aiOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Add API key'**
  String get aiOpenSettings;

  /// No description provided for @activeTests.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get activeTests;

  /// No description provided for @resumeTest.
  ///
  /// In en, this message translates to:
  /// **'Resume test'**
  String get resumeTest;

  /// No description provided for @discardTest.
  ///
  /// In en, this message translates to:
  /// **'Discard test'**
  String get discardTest;

  /// No description provided for @discardTestMessage.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes the unfinished paper and all its answers.'**
  String get discardTestMessage;

  /// No description provided for @discardTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not discard this test. Please try again.'**
  String get discardTestFailed;

  /// No description provided for @testAlreadyActive.
  ///
  /// In en, this message translates to:
  /// **'Finish or discard the test above to start another one for this scope.'**
  String get testAlreadyActive;

  /// No description provided for @pauseTestTitle.
  ///
  /// In en, this message translates to:
  /// **'Save and exit?'**
  String get pauseTestTitle;

  /// No description provided for @pauseTestMessage.
  ///
  /// In en, this message translates to:
  /// **'The timer will pause. Resume this paper from the Test tab.'**
  String get pauseTestMessage;

  /// No description provided for @saveAndExitTest.
  ///
  /// In en, this message translates to:
  /// **'Save and exit'**
  String get saveAndExitTest;

  /// No description provided for @testDraftProgress.
  ///
  /// In en, this message translates to:
  /// **'{answered}/{total} answered · {time}'**
  String testDraftProgress(int answered, int total, String time);

  /// No description provided for @studied.
  ///
  /// In en, this message translates to:
  /// **'Studied'**
  String get studied;

  /// No description provided for @viewed.
  ///
  /// In en, this message translates to:
  /// **'Cards viewed'**
  String get viewed;

  /// No description provided for @viewedCard.
  ///
  /// In en, this message translates to:
  /// **'Viewed'**
  String get viewedCard;

  /// No description provided for @viewedCount.
  ///
  /// In en, this message translates to:
  /// **'Viewed ({count})'**
  String viewedCount(int count);

  /// No description provided for @studiedProgress.
  ///
  /// In en, this message translates to:
  /// **'{studied}/{total} studied'**
  String studiedProgress(int studied, int total);

  /// No description provided for @gradedAccuracy.
  ///
  /// In en, this message translates to:
  /// **'{correct}/{graded} correct ({accuracy}%)'**
  String gradedAccuracy(int correct, int graded, int accuracy);

  /// No description provided for @practiceComplete.
  ///
  /// In en, this message translates to:
  /// **'Practice complete'**
  String get practiceComplete;

  /// No description provided for @roundStudied.
  ///
  /// In en, this message translates to:
  /// **'This round · {count} studied'**
  String roundStudied(int count);

  /// No description provided for @retryRoundMistakes.
  ///
  /// In en, this message translates to:
  /// **'Retry mistakes from this round ({count})'**
  String retryRoundMistakes(int count);

  /// No description provided for @finishPractice.
  ///
  /// In en, this message translates to:
  /// **'Finish practice'**
  String get finishPractice;

  /// No description provided for @summary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summary;

  /// No description provided for @homeHelpTitle.
  ///
  /// In en, this message translates to:
  /// **'Where do I get a question bank?'**
  String get homeHelpTitle;

  /// No description provided for @homeHelpBody.
  ///
  /// In en, this message translates to:
  /// **'Ask your teacher or the author for a .ezp file. Save it to Files or Downloads, then choose Import from File.\n\nTo make your own on a computer, prepare data.json and any images in a folder. From the GotIt project, run dart run ezp pack my-bank/ -o my-bank.ezp using your folder name.\n\nAlready have a .gotitbackup file? Choose Restore from Backup to bring back your library and progress.'**
  String get homeHelpBody;

  /// No description provided for @packageTypeError.
  ///
  /// In en, this message translates to:
  /// **'Select a .ezp question bank. For a .gotitbackup file, use Restore from Backup.'**
  String get packageTypeError;

  /// No description provided for @packageSizeError.
  ///
  /// In en, this message translates to:
  /// **'This file exceeds the size limit. Ask the author to split the bank.'**
  String get packageSizeError;

  /// No description provided for @packageReadError.
  ///
  /// In en, this message translates to:
  /// **'Check that the file is on this device and can be opened, then try again.'**
  String get packageReadError;

  /// No description provided for @packageArchiveError.
  ///
  /// In en, this message translates to:
  /// **'This package could not be opened. Download it again or ask the author to validate it with ezp.'**
  String get packageArchiveError;

  /// No description provided for @packageAnswerError.
  ///
  /// In en, this message translates to:
  /// **'Check the answer at {field} and repack the bank.'**
  String packageAnswerError(String field);

  /// No description provided for @packageFieldError.
  ///
  /// In en, this message translates to:
  /// **'Check {field} in data.json, then validate and repack the bank.'**
  String packageFieldError(String field);

  /// No description provided for @packageEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Add an answerable question and repack the bank.'**
  String get packageEmptyError;

  /// No description provided for @libraryWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not update your library. Check available storage and try again.'**
  String get libraryWriteError;

  /// No description provided for @libraryCleanupError.
  ///
  /// In en, this message translates to:
  /// **'Records cleared. Some images could not be removed. Restart the app to retry cleanup.'**
  String get libraryCleanupError;

  /// No description provided for @backupShared.
  ///
  /// In en, this message translates to:
  /// **'Backup sent to the selected app. Check the destination before deleting any data.'**
  String get backupShared;

  /// No description provided for @backupDismissed.
  ///
  /// In en, this message translates to:
  /// **'Sharing cancelled. The backup is only in temporary storage.'**
  String get backupDismissed;

  /// No description provided for @backupUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm sharing. Check the destination before deleting any data.'**
  String get backupUnconfirmed;

  /// No description provided for @backupInvalid.
  ///
  /// In en, this message translates to:
  /// **'Select a complete, undamaged .gotitbackup file.'**
  String get backupInvalid;

  /// No description provided for @exportMissingAssets.
  ///
  /// In en, this message translates to:
  /// **'A question bank or saved test has missing or damaged images. Keep your local data and recover the images from a complete backup before trying again.'**
  String get exportMissingAssets;

  /// No description provided for @restoreMissingAssets.
  ///
  /// In en, this message translates to:
  /// **'This backup has missing or damaged images. Choose a complete backup. Your local library is unchanged.'**
  String get restoreMissingAssets;

  /// No description provided for @backupInconsistentLibrary.
  ///
  /// In en, this message translates to:
  /// **'A question bank or learning record is incomplete. Keep your data and earlier backups and contact support for help.'**
  String get backupInconsistentLibrary;

  /// No description provided for @backupUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This backup version is unsupported. Update GotIt or choose another backup.'**
  String get backupUnsupported;

  /// No description provided for @backupSizeError.
  ///
  /// In en, this message translates to:
  /// **'This backup exceeds the size or file count limit.'**
  String get backupSizeError;

  /// No description provided for @backupRecoveryRequired.
  ///
  /// In en, this message translates to:
  /// **'Restart GotIt to recover the library. Keep the backup file until recovery completes.'**
  String get backupRecoveryRequired;

  /// No description provided for @backupStorageError.
  ///
  /// In en, this message translates to:
  /// **'Check file access and available storage, then try again.'**
  String get backupStorageError;

  /// No description provided for @cancellingOperation.
  ///
  /// In en, this message translates to:
  /// **'Cancelling…'**
  String get cancellingOperation;

  /// No description provided for @aiPromptHint.
  ///
  /// In en, this message translates to:
  /// **'Give me a hint without revealing the answer.'**
  String get aiPromptHint;

  /// No description provided for @aiPromptSimpler.
  ///
  /// In en, this message translates to:
  /// **'I got this right. Is there a simpler way?'**
  String get aiPromptSimpler;

  /// No description provided for @aiPromptMistake.
  ///
  /// In en, this message translates to:
  /// **'I answered {response}. Where did I go wrong?'**
  String aiPromptMistake(String response);

  /// No description provided for @aiPromptMissed.
  ///
  /// In en, this message translates to:
  /// **'I selected {response}. Explain the options I missed.'**
  String aiPromptMissed(String response);

  /// No description provided for @aiPromptEvidence.
  ///
  /// In en, this message translates to:
  /// **'Where in the passage can I find evidence?'**
  String get aiPromptEvidence;

  /// No description provided for @aiRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'The AI request failed. Check your connection and try again.'**
  String get aiRequestFailed;

  /// No description provided for @practiceSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search or jump to #'**
  String get practiceSearchHint;

  /// No description provided for @searchQuestionsHint.
  ///
  /// In en, this message translates to:
  /// **'Search questions...'**
  String get searchQuestionsHint;

  /// No description provided for @searchQuestionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Search stems, choices, or explanations.'**
  String get searchQuestionsEmpty;

  /// No description provided for @searchScopeStem.
  ///
  /// In en, this message translates to:
  /// **'Stem'**
  String get searchScopeStem;

  /// No description provided for @searchScopeChoices.
  ///
  /// In en, this message translates to:
  /// **'Choices'**
  String get searchScopeChoices;

  /// No description provided for @searchScopeExplanation.
  ///
  /// In en, this message translates to:
  /// **'Explanation'**
  String get searchScopeExplanation;

  /// No description provided for @searchMatchedIn.
  ///
  /// In en, this message translates to:
  /// **'Matched in {fields}'**
  String searchMatchedIn(String fields);

  /// No description provided for @searchAlsoIncludeExplanation.
  ///
  /// In en, this message translates to:
  /// **'Also search explanations'**
  String get searchAlsoIncludeExplanation;

  /// No description provided for @searchResultsTruncated.
  ///
  /// In en, this message translates to:
  /// **'{count}+ questions'**
  String searchResultsTruncated(int count);

  /// No description provided for @searchQuestionPreview.
  ///
  /// In en, this message translates to:
  /// **'Question preview'**
  String get searchQuestionPreview;

  /// No description provided for @searchBackToResults.
  ///
  /// In en, this message translates to:
  /// **'Back to results'**
  String get searchBackToResults;

  /// No description provided for @searchShowAnswer.
  ///
  /// In en, this message translates to:
  /// **'Show answer'**
  String get searchShowAnswer;

  /// No description provided for @searchHideAnswer.
  ///
  /// In en, this message translates to:
  /// **'Hide answer'**
  String get searchHideAnswer;

  /// No description provided for @searchJumpToQuestionNumber.
  ///
  /// In en, this message translates to:
  /// **'Jump to #{number}'**
  String searchJumpToQuestionNumber(int number);

  /// No description provided for @searchCurrentQuestion.
  ///
  /// In en, this message translates to:
  /// **'Current question'**
  String get searchCurrentQuestion;

  /// No description provided for @searchOutsideCurrentSet.
  ///
  /// In en, this message translates to:
  /// **'Outside current practice set'**
  String get searchOutsideCurrentSet;

  /// No description provided for @moreOptionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptionsTooltip;

  /// No description provided for @practiceMatchingQuestions.
  ///
  /// In en, this message translates to:
  /// **'Practice matching ({count})'**
  String practiceMatchingQuestions(int count);

  /// No description provided for @viewFullImage.
  ///
  /// In en, this message translates to:
  /// **'View full image'**
  String get viewFullImage;

  /// No description provided for @roundNumber.
  ///
  /// In en, this message translates to:
  /// **'Round {number}'**
  String roundNumber(int number);

  /// No description provided for @savedAnswer.
  ///
  /// In en, this message translates to:
  /// **'Saved answer'**
  String get savedAnswer;

  /// No description provided for @startRoundNumber.
  ///
  /// In en, this message translates to:
  /// **'Start round {number}'**
  String startRoundNumber(int number);

  /// No description provided for @exportBank.
  ///
  /// In en, this message translates to:
  /// **'Export bank and progress'**
  String get exportBank;

  /// No description provided for @exportBankAction.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportBankAction;

  /// No description provided for @exportBankMessage.
  ///
  /// In en, this message translates to:
  /// **'Save “{name}” as a .gotitbackup file with its images, practice rounds, drafts, stars, tests and AI chats. Keep the file private. On another device, open Settings → Data & Storage → Restore from Backup.'**
  String exportBankMessage(String name);

  /// No description provided for @bankBackupShare.
  ///
  /// In en, this message translates to:
  /// **'GotIt question bank and progress'**
  String get bankBackupShare;

  /// No description provided for @bankBackupCreated.
  ///
  /// In en, this message translates to:
  /// **'Saved the question bank and its progress.'**
  String get bankBackupCreated;

  /// No description provided for @restoreBankTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore question bank'**
  String get restoreBankTitle;

  /// No description provided for @restoreBankMessage.
  ///
  /// In en, this message translates to:
  /// **'Add “{name}” and its progress to your library? Your existing question banks will stay unchanged.'**
  String restoreBankMessage(String name);

  /// No description provided for @replaceBankTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace this question bank?'**
  String get replaceBankTitle;

  /// No description provided for @replaceBankMessage.
  ///
  /// In en, this message translates to:
  /// **'This replaces “{name}” and its local progress, drafts, stars, tests and AI chats with the backup. Other question banks stay unchanged. This cannot be undone.'**
  String replaceBankMessage(String name);

  /// No description provided for @replaceBankConfirm.
  ///
  /// In en, this message translates to:
  /// **'Replace this bank'**
  String get replaceBankConfirm;

  /// No description provided for @bankRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored the question bank and its progress. Other question banks are unchanged.'**
  String get bankRestored;

  /// No description provided for @roundSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected questions'**
  String get roundSelected;

  /// No description provided for @roundRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry mistakes'**
  String get roundRetry;

  /// No description provided for @roundHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get roundHistory;

  /// No description provided for @roundActive.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get roundActive;

  /// No description provided for @roundNew.
  ///
  /// In en, this message translates to:
  /// **'Start new round'**
  String get roundNew;

  /// No description provided for @roundContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get roundContinue;

  /// No description provided for @roundEnded.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get roundEnded;

  /// No description provided for @roundCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get roundCompleted;

  /// No description provided for @roundEnd.
  ///
  /// In en, this message translates to:
  /// **'End round'**
  String get roundEnd;

  /// No description provided for @roundRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat same questions'**
  String get roundRepeat;

  /// No description provided for @roundLatest.
  ///
  /// In en, this message translates to:
  /// **'Most recent'**
  String get roundLatest;

  /// No description provided for @roundOthers.
  ///
  /// In en, this message translates to:
  /// **'Other rounds'**
  String get roundOthers;

  /// No description provided for @roundAllMistakes.
  ///
  /// In en, this message translates to:
  /// **'All past mistakes'**
  String get roundAllMistakes;

  /// No description provided for @roundNoHistory.
  ///
  /// In en, this message translates to:
  /// **'Completed and ended rounds will appear here.'**
  String get roundNoHistory;

  /// No description provided for @roundEndMessage.
  ///
  /// In en, this message translates to:
  /// **'This round will move to History. You can still review your answers and score. You won’t be able to continue this round.'**
  String get roundEndMessage;

  /// No description provided for @roundReplaceMessage.
  ///
  /// In en, this message translates to:
  /// **'“{name}” will move to History. You’ll keep all submitted answers and scores. The new round starts at zero.'**
  String roundReplaceMessage(String name);

  /// No description provided for @roundNewAll.
  ///
  /// In en, this message translates to:
  /// **'New round for entire bank'**
  String get roundNewAll;

  /// No description provided for @roundCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare with {name}'**
  String roundCompare(String name);

  /// No description provided for @roundBothCorrect.
  ///
  /// In en, this message translates to:
  /// **'Correct both times'**
  String get roundBothCorrect;

  /// No description provided for @roundRecovered.
  ///
  /// In en, this message translates to:
  /// **'Corrected'**
  String get roundRecovered;

  /// No description provided for @roundRegressed.
  ///
  /// In en, this message translates to:
  /// **'New mistakes'**
  String get roundRegressed;

  /// No description provided for @roundBothWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong both times'**
  String get roundBothWrong;

  /// No description provided for @roundPrevious.
  ///
  /// In en, this message translates to:
  /// **'Cumulative practice'**
  String get roundPrevious;

  /// No description provided for @roundFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update the round. Please try again.'**
  String get roundFailed;

  /// No description provided for @roundReview.
  ///
  /// In en, this message translates to:
  /// **'Review answers'**
  String get roundReview;

  /// No description provided for @roundOptions.
  ///
  /// In en, this message translates to:
  /// **'Round options'**
  String get roundOptions;

  /// No description provided for @roundPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview this round'**
  String get roundPreview;

  /// No description provided for @roundNewMessage.
  ///
  /// In en, this message translates to:
  /// **'Start a new round for “{name}”? Earlier answers, scores and stars will be kept.'**
  String roundNewMessage(String name);

  /// No description provided for @homeRoundStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get homeRoundStart;

  /// No description provided for @homePending.
  ///
  /// In en, this message translates to:
  /// **'{count} to correct'**
  String homePending(int count);

  /// No description provided for @homeStarred.
  ///
  /// In en, this message translates to:
  /// **'{count} starred'**
  String homeStarred(int count);

  /// No description provided for @roundCompletedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} / {total} completed'**
  String roundCompletedCount(int count, int total);

  /// No description provided for @roundAccuracy.
  ///
  /// In en, this message translates to:
  /// **'{accuracy}% correct'**
  String roundAccuracy(int accuracy);

  /// No description provided for @roundPreviewScope.
  ///
  /// In en, this message translates to:
  /// **'Preview {scope}'**
  String roundPreviewScope(String scope);

  /// No description provided for @practicePreviewNote.
  ///
  /// In en, this message translates to:
  /// **'Preview · Does not affect progress'**
  String get practicePreviewNote;

  /// No description provided for @practiceThisAnswer.
  ///
  /// In en, this message translates to:
  /// **'This time'**
  String get practiceThisAnswer;

  /// No description provided for @practiceLastAnswer.
  ///
  /// In en, this message translates to:
  /// **'Previous answer'**
  String get practiceLastAnswer;

  /// No description provided for @practiceNoAttempts.
  ///
  /// In en, this message translates to:
  /// **'No previous answers'**
  String get practiceNoAttempts;

  /// No description provided for @practiceAnswers.
  ///
  /// In en, this message translates to:
  /// **'Answer history'**
  String get practiceAnswers;

  /// No description provided for @practiceDraftFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t save this draft. Check it before leaving.'**
  String get practiceDraftFailed;

  /// No description provided for @practiceChanges.
  ///
  /// In en, this message translates to:
  /// **'{corrected} corrected · {regressed} newly wrong'**
  String practiceChanges(int corrected, int regressed);

  /// No description provided for @practiceScoreChange.
  ///
  /// In en, this message translates to:
  /// **'Same questions · {before}% → {after}%'**
  String practiceScoreChange(int before, int after);

  /// No description provided for @roundSearchSource.
  ///
  /// In en, this message translates to:
  /// **'Search results'**
  String get roundSearchSource;

  /// No description provided for @roundTestSource.
  ///
  /// In en, this message translates to:
  /// **'Test mistakes'**
  String get roundTestSource;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
