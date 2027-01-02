import 'package:flutter/widgets.dart';

/// Centralized semantic keys for critical UI nodes across the GotIt application.
///
/// Ensures deterministic widget tree reconciliation, automated testing
/// (`WidgetTester.find.byKey`, integration tests), and reliable DevTools inspection.
abstract final class AppKeys {
  static const bookDetailActiveTab = Key('book_detail_active_tab');
  static const bookDetailChaptersTab = Key('book_detail_chapters_tab');
  static const bookDetailHistoryTab = Key('book_detail_history_tab');
  static const roundAllMistakes = Key('round_all_mistakes');
  static const roundNew = Key('round_new');
  static const roundEnd = Key('round_end');
  static const roundRepeat = Key('round_repeat');
  static const roundRetry = Key('round_retry');
  static const roundReview = Key('round_review');
  static ValueKey<String> roundTile(int id) => ValueKey('round_tile_$id');
  static ValueKey<String> roundPreview(int id) => ValueKey('round_preview_$id');
  static ValueKey<String> roundActions(int id) => ValueKey('round_actions_$id');

  static const practiceComparison = Key('practice_comparison');
  static const practiceHistory = Key('practice_history');
  static ValueKey<String> practiceAttempt(String id) =>
      ValueKey('practice_attempt_$id');
  static const practiceHistoryRetry = Key('practice_history_retry');

  static const sheetClose = Key('sheet_close');
  static const sheetExportBank = Key('sheet_export_bank');
  static const sheetStartMistakes = Key('sheet_start_mistakes');
  static const sheetStartStarred = Key('sheet_start_starred');
  static const sheetPreviewMistakes = Key('sheet_preview_mistakes');
  static const sheetPreviewStarred = Key('sheet_preview_starred');

  // ── Navigation & Main Shell ──────────────────────────────────────────────
  static const mainNavigationBar = Key('main_navigation_bar');
  static const navLibrary = Key('nav_destination_library');
  static const navTest = Key('nav_destination_test');
  static const navSettings = Key('nav_destination_settings');

  // ── Library / Home Screen ────────────────────────────────────────────────
  static const homeBankCount = Key('home_bank_count');
  static const homeSearchField = Key('home_search_field');
  static const homeSearchButton = Key('home_search_button');
  static const homeClearSearchButton = Key('home_clear_search_button');
  static const homeCloseSearchButton = Key('home_close_search_button');
  static const homeCloseImportResults = Key('home_close_import_results');
  static const homeImportButton = Key('home_import_button');
  static const homeSeedDemoButton = Key('home_seed_demo_button');
  static const homeImportFromFileButton = Key('home_import_from_file_button');
  static const homeImportHelp = Key('home_import_help');
  static const homeRestoreBackup = Key('home_restore_backup');
  static const libraryProgress = Key('library_progress');
  static const libraryCancel = Key('library_cancel');
  static const libraryResultClose = Key('library_result_close');
  static const backupRetry = Key('backup_retry');

  static ValueKey<String> bookCard(int bookId) => ValueKey('book_card_$bookId');
  static ValueKey<String> bookQuickActions(int bookId) =>
      ValueKey('book_quick_actions_$bookId');

  // ── Book Actions Modal Sheet ─────────────────────────────────────────────
  static const sheetStartPractice = Key('sheet_start_practice');
  static const sheetPreviewFlashcards = Key('sheet_preview_flashcards');
  static const sheetViewDetails = Key('sheet_view_details');

  // ── Book Detail Screen ───────────────────────────────────────────────────
  static const bookDetailPracticeButton = Key('book_detail_practice_button');
  static const bookDetailPreviewButton = Key('book_detail_preview_button');
  static const bookDetailSearchButton = Key('book_detail_search_button');
  static const bookDetailSearchField = Key('book_detail_search_field');
  static const bookDetailClearSearchButton = Key(
    'book_detail_clear_search_button',
  );
  static const bookDetailCloseSearchButton = Key(
    'book_detail_close_search_button',
  );
  static const bookDetailPracticeSearchResults = Key(
    'book_detail_practice_search_results',
  );
  static ValueKey<String> bookDetailSearchResult(int questionId) =>
      ValueKey('book_detail_search_result_$questionId');
  static ValueKey<String> questionSearchScope(String field) =>
      ValueKey('question_search_scope_$field');
  static const questionSearchIncludeExplanation = Key(
    'question_search_include_explanation',
  );
  static const bookDetailMoreMenu = Key('book_detail_more_menu');
  static const bookDetailNewRound = Key('book_detail_new_round');
  static const bookDetailExportBank = Key('book_detail_export_bank');
  static const bookDetailClearRecords = Key('book_detail_clear_records');
  static const bookDetailDeleteBook = Key('book_detail_delete_book');
  static const bookDetailChaptersTree = Key('book_detail_chapters_tree');
  static ValueKey<String> bookDetailNodeTile(String nodeId) =>
      ValueKey('book_detail_node_tile_$nodeId');
  static ValueKey<String> bookDetailNodeSubtree(String nodeId) =>
      ValueKey('book_detail_node_subtree_$nodeId');
  static ValueKey<String> bookDetailNodePracticeAll(String nodeId) =>
      ValueKey('book_detail_node_practice_all_$nodeId');
  static ValueKey<String> bookDetailNodeExpandIcon(String nodeId) =>
      ValueKey('book_detail_node_expand_icon_$nodeId');

  // ── Practice Screen ──────────────────────────────────────────────────────
  static const practiceSearchButton = Key('practice_search_button');
  static const practiceMoreMenu = Key('practice_more_menu');
  static const practiceChaptersButton = Key('practice_chapters_button');
  static const practiceOverviewButton = Key('practice_overview_button');
  static const practiceSummary = Key('practice_summary');
  static const practiceRetryMistakes = Key('practice_retry_mistakes');
  static const practiceFinish = Key('practice_finish');
  static const practiceResetButton = Key('practice_reset_button');
  static ValueKey<String> practiceRound(int sequence) =>
      ValueKey('practice_round_$sequence');
  static ValueKey<String> practicePage(String id) =>
      ValueKey('practice_page_$id');
  static const practicePrevButton = Key('practice_prev_button');
  static const practiceNextButton = Key('practice_next_button');
  static ValueKey<String> practiceConfettiBurst(int sequence) =>
      ValueKey('practice_confetti_burst_$sequence');
  static const practiceConfetti = Key('practice_confetti');
  static const practiceStarButton = Key('practice_star_button');
  static const practiceAskAiButton = Key('practice_ask_ai_button');
  static const practiceShowExplanationButton = Key(
    'practice_show_explanation_button',
  );

  static ValueKey<String> quizChoiceCard(String choiceKey) =>
      ValueKey('quiz_choice_$choiceKey');
  static const choiceSubmitButton = Key('choice_submit_button');
  static const flashcardCard = Key('flashcard_card');
  static ValueKey<String> clozeInputField(int blankIndex) =>
      ValueKey('cloze_input_$blankIndex');
  static const clozeSubmitButton = Key('cloze_submit_button');

  // ── AI Chat Drawer ───────────────────────────────────────────────────────
  static const aiChatDrawer = Key('ai_chat_drawer');
  static const aiChatInputField = Key('ai_chat_input_field');
  static const aiChatSendButton = Key('ai_chat_send_button');
  static const aiChatCancelButton = Key('ai_chat_cancel_button');
  static const aiChatCloseButton = Key('ai_chat_close_button');
  static const aiChatClearButton = Key('ai_chat_clear_button');
  static const aiChatScrollToBottomButton = Key(
    'ai_chat_scroll_to_bottom_button',
  );
  static const aiChatNewSessionButton = Key('ai_chat_new_session_button');
  static ValueKey<String> aiChatMessage(int messageId) =>
      ValueKey('ai_chat_message_$messageId');
  static const aiChatModelLabel = Key('ai_chat_model_label');
  static const aiChatEmptyState = Key('ai_chat_empty_state');
  static const aiChatLiveReply = Key('ai_chat_live_reply');
  static const aiChatTurnStatus = Key('ai_chat_turn_status');
  static const aiChatRetryButton = Key('ai_chat_retry_button');
  static const aiConsentRevoke = Key('ai_consent_revoke');
  static const aiChatOpenSettingsButton = Key('ai_chat_open_settings_button');
  static ValueKey<String> aiChatSuggestion(String id) =>
      ValueKey('ai_chat_suggestion_$id');
  static ValueKey<String> aiChatSessionTab(int sessionId) =>
      ValueKey('ai_chat_session_tab_$sessionId');

  // ── Test Hub & Test Screen ───────────────────────────────────────────────
  static ValueKey<String> testBookOption(int id) =>
      ValueKey('test_book_option_$id');
  static ValueKey<String> testScopeOption(String id) =>
      ValueKey('test_scope_option_$id');
  static const testWholeBookOption = Key('test_whole_book_option');
  static const testScoreCard = Key('test_score_card');
  static ValueKey<String> testReviewItem(int id) =>
      ValueKey('test_review_item_$id');
  static ValueKey<String> testReviewStarButton(int id) =>
      ValueKey('test_review_star_$id');
  static ValueKey<String> testReviewAskAiButton(int id) =>
      ValueKey('test_review_ai_$id');
  static ValueKey<String> testQuestionBody(int id) =>
      ValueKey('test_question_body_$id');
  static const testHubBookPicker = Key('test_hub_book_picker');
  static const testHubScopePicker = Key('test_hub_scope_picker');
  static const testHubStartButton = Key('test_hub_start_button');
  static ValueKey<String> testDraftCard(int id) => ValueKey('test_draft_$id');
  static ValueKey<String> testResumeButton(int id) =>
      ValueKey('test_resume_$id');
  static ValueKey<String> testDiscardButton(int id) =>
      ValueKey('test_discard_$id');
  static const testExitButton = Key('test_exit_button');
  static ValueKey<String> questionCountButton(int count) =>
      ValueKey('test_q_count_$count');
  static ValueKey<String> testHistoryItem(int sessionId) =>
      ValueKey('test_history_$sessionId');
  static const testSubmitTopButton = Key('test_submit_top_button');
  static const testPrevButton = Key('test_prev_button');
  static const testNextButton = Key('test_next_button');
  static const testQuestionMapButton = Key('test_question_map_button');
  static ValueKey<String> testQuestionMapItem(int index) =>
      ValueKey('test_question_map_item_$index');
  static const testResultDeleteButton = Key('test_result_delete_button');
  static const testPracticeMistakesButton = Key(
    'test_practice_mistakes_button',
  );
  static const testFinishButton = Key('test_finish_button');

  // ── Practice Modal Sheets (Node Picker, Overview) ────────────────────────
  static const nodePickerCloseButton = Key('node_picker_close_button');
  static ValueKey<String> nodePickerItem(String nodeId) =>
      ValueKey('node_picker_node_$nodeId');

  static const overviewCloseButton = Key('overview_close_button');
  static ValueKey<String> overviewItem(int index) =>
      ValueKey('overview_item_$index');

  static const practiceSearchSheet = Key('practice_search_sheet');
  static const practiceSearchJumpButton = Key('practice_search_jump_button');
  static const practiceSearchField = Key('practice_search_field');
  static const practiceClearSearchButton = Key('practice_clear_search_button');
  static const practiceSearchCloseButton = Key('practice_search_close_button');
  static ValueKey<String> practiceSearchResult(int questionId) =>
      ValueKey('practice_search_result_$questionId');
  static const practiceSearchPeekBackButton = Key(
    'practice_search_peek_back_button',
  );
  static const practiceSearchPeekRevealButton = Key(
    'practice_search_peek_reveal_button',
  );
  static const practiceSearchPeekJumpButton = Key(
    'practice_search_peek_jump_button',
  );

  // ── Settings Hub ─────────────────────────────────────────────────────────
  static const settingsTileAppearance = Key('settings_tile_appearance');
  static const settingsTilePractice = Key('settings_tile_practice');
  static const settingsTileAiTutor = Key('settings_tile_ai_tutor');
  static const settingsTileData = Key('settings_tile_data');
  static const settingsTilePrivacy = Key('settings_tile_privacy');
  static const privacyScreen = Key('privacy_screen');
  static const privacyDevice = Key('privacy_device');
  static const privacyBackup = Key('privacy_backup');
  static const privacyAi = Key('privacy_ai');
  static const privacyKeys = Key('privacy_keys');
  static const privacyDiagnostics = Key('privacy_diagnostics');
  static const privacyDeletion = Key('privacy_deletion');

  // ── Settings: Appearance ─────────────────────────────────────────────────
  static const themeModeSystem = Key('theme_mode_system');
  static const themeModeLight = Key('theme_mode_light');
  static const themeModeDark = Key('theme_mode_dark');
  static const langSystem = Key('lang_system');
  static const langEn = Key('lang_en');
  static const langZh = Key('lang_zh');

  // ── Settings: Practice & Feedback ────────────────────────────────────────
  static const switchAutoAdvance = Key('switch_auto_advance');
  static const switchShowAnalysis = Key('switch_show_analysis');
  static const switchShowProgress = Key('switch_show_progress');
  static const switchSoundEffects = Key('switch_sound_effects');
  static const switchContinuousFeedback = Key('switch_continuous_feedback');
  static ValueKey<String> hapticOption(String mode) =>
      ValueKey('haptic_option_$mode');
  static const hapticModeTile = Key('haptic_mode_tile');
  static const switchConfettiEffect = Key('switch_confetti_effect');

  // ── Settings: AI Tutor ───────────────────────────────────────────────────
  static const aiProviderDropdown = Key('ai_provider_dropdown');
  static const aiProtocolDropdown = Key('ai_protocol_dropdown');
  static const aiModelDropdown = Key('ai_model_dropdown');
  static const aiCustomModelField = Key('ai_custom_model_field');
  static const aiApiKeyField = Key('ai_api_key_field');
  static const aiBaseUrlField = Key('ai_base_url_field');
  static const aiTestConnectionButton = Key('ai_test_connection_button');
  static const aiQuickPromptsTile = Key('ai_quick_prompts_tile');
  static const aiQuickPromptAdd = Key('ai_quick_prompt_add');
  static const aiQuickPromptReset = Key('ai_quick_prompt_reset');
  static const aiQuickPromptLabel = Key('ai_quick_prompt_label');
  static const aiQuickPromptMessage = Key('ai_quick_prompt_message');
  static const aiQuickPromptSave = Key('ai_quick_prompt_save');
  static const aiQuickPromptCancel = Key('ai_quick_prompt_cancel');
  static const aiQuickPromptDelete = Key('ai_quick_prompt_delete');
  static ValueKey<String> aiQuickPromptItem(String id) =>
      ValueKey('ai_quick_prompt_item_$id');
  static ValueKey<String> aiQuickPromptToggle(String id) =>
      ValueKey('ai_quick_prompt_toggle_$id');
  static ValueKey<String> aiQuickPromptDrag(String id) =>
      ValueKey('ai_quick_prompt_drag_$id');
  static const aiSystemPromptField = Key('ai_system_prompt_field');
  static const aiResetPromptButton = Key('ai_reset_prompt_button');
  static const switchAiIncludeStem = Key('switch_ai_include_stem');
  static const switchAiIncludeOptions = Key('switch_ai_include_options');
  static const switchAiIncludeAnswer = Key('switch_ai_include_answer');
  static const switchAiIncludeExplanation = Key(
    'switch_ai_include_explanation',
  );
  static const aiReasoningSelector = Key('ai_reasoning_selector');
  static const aiApiKeyVisibilityToggle = Key('ai_api_key_visibility_toggle');
  static ValueKey<String> aiPickerOption(String id) =>
      ValueKey('ai_picker_option_$id');

  // ── Settings: Data & Storage ─────────────────────────────────────────────
  static const dataSeedDemoButton = Key('data_seed_demo_button');
  static const dataClearAllButton = Key('data_clear_all_button');
  static const dataExportBackupButton = Key('data_export_backup_button');
  static const dataRestoreBackupButton = Key('data_restore_backup_button');
  static const dataExportDiagnosticsButton = Key(
    'data_export_diagnostics_button',
  );
  static const errorRetryButton = Key('error_retry_button');
  static const startupRetryButton = Key('startup_retry_button');
  static const startupContinueWithoutAiButton = Key(
    'startup_continue_without_ai_button',
  );

  // ── Common Dialogs ───────────────────────────────────────────────────────
  static const confirmationDialog = Key('confirmation_dialog');
  static const dialogConfirmButton = Key('dialog_confirm_button');
  static const dialogCancelButton = Key('dialog_cancel_button');
  static const imageLightbox = Key('image_lightbox');
  static const imageLightboxCloseButton = Key('image_lightbox_close_button');
}
