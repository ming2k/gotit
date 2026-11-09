import 'package:flutter/widgets.dart';

/// Centralized semantic keys for critical UI nodes across the GotIt application.
///
/// Ensures deterministic widget tree reconciliation, automated testing
/// (`WidgetTester.find.byKey`, integration tests), and reliable DevTools inspection.
abstract final class AppKeys {
  // ── Navigation & Main Shell ──────────────────────────────────────────────
  static const mainNavigationBar = Key('main_navigation_bar');
  static const navLibrary = Key('nav_destination_library');
  static const navRecords = Key('nav_destination_records');
  static const navCollections = Key('nav_destination_collections');
  static const navSettings = Key('nav_destination_settings');

  // ── Library / Home Screen ────────────────────────────────────────────────
  static const homeSearchField = Key('home_search_field');
  static const homeSearchButton = Key('home_search_button');
  static const homeClearSearchButton = Key('home_clear_search_button');
  static const homeCloseSearchButton = Key('home_close_search_button');
  static const homeImportButton = Key('home_import_button');
  static const homeSeedDemoButton = Key('home_seed_demo_button');
  static const homeImportFromFileButton = Key('home_import_from_file_button');
  static const homeHeroCard = Key('home_hero_card');
  static const homeHeroResumeButton = Key('home_hero_resume_button');

  static ValueKey<String> bookCard(int bookId) => ValueKey('book_card_$bookId');
  static ValueKey<String> bookQuickActions(int bookId) =>
      ValueKey('book_quick_actions_$bookId');

  // ── Book Actions Modal Sheet ─────────────────────────────────────────────
  static const sheetStartPractice = Key('sheet_start_practice');
  static const sheetSimulatedTest = Key('sheet_simulated_test');
  static const sheetPreviewFlashcards = Key('sheet_preview_flashcards');
  static const sheetViewDetails = Key('sheet_view_details');
  static const sheetDeleteBook = Key('sheet_delete_book');

  // ── Book Detail Screen ───────────────────────────────────────────────────
  static const bookDetailPracticeButton = Key('book_detail_practice_button');
  static const bookDetailTestButton = Key('book_detail_test_button');
  static const bookDetailPreviewButton = Key('book_detail_preview_button');
  static const bookDetailResumeButton = Key('book_detail_resume_button');
  static const bookDetailMoreMenu = Key('book_detail_more_menu');
  static const bookDetailChaptersTree = Key('book_detail_chapters_tree');
  static const bookDetailChaptersColumn = Key('book_detail_chapters_column');
  static ValueKey<String> bookDetailNodeTile(String nodeId) =>
      ValueKey('book_detail_node_$nodeId');
  static ValueKey<String> bookDetailNodeSubtree(String nodeId) =>
      ValueKey('book_detail_node_subtree_$nodeId');
  static ValueKey<String> bookDetailNodePracticeAll(String nodeId) =>
      ValueKey('book_detail_node_practice_all_$nodeId');
  static ValueKey<String> bookDetailNodePracticeButton(String nodeId) =>
      bookDetailNodePracticeAll(nodeId);
  static ValueKey<String> bookDetailNodeExpandIcon(String nodeId) =>
      ValueKey('book_detail_node_expand_icon_$nodeId');

  // ── Practice Screen ──────────────────────────────────────────────────────
  static const practiceBookmarkButton = Key('practice_bookmark_button');
  static const practiceChaptersButton = Key('practice_chapters_button');
  static const practiceOverviewButton = Key('practice_overview_button');
  static const practiceMoreMenu = Key('practice_more_menu');
  static const practicePrevButton = Key('practice_prev_button');
  static const practiceNextButton = Key('practice_next_button');
  static const practiceCollectionsButton = Key('practice_collections_button');
  static const practiceAskAiButton = Key('practice_ask_ai_button');
  static const practiceShowExplanationButton = Key(
    'practice_show_explanation_button',
  );

  static ValueKey<String> quizChoiceCard(String choiceKey) =>
      ValueKey('quiz_choice_$choiceKey');
  static const flashcardCard = Key('flashcard_card');
  static const flashcardRevealButton = Key('flashcard_reveal_button');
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

  // ── Test Screen ──────────────────────────────────────────────────────────
  static const testSubmitTopButton = Key('test_submit_top_button');
  static const testPrevButton = Key('test_prev_button');
  static const testNextButton = Key('test_next_button');
  static const testSubmitDialogConfirm = Key('test_submit_dialog_confirm');
  static const testRetakeButton = Key('test_retake_button');
  static const testReviewMistakesButton = Key('test_review_mistakes_button');
  static const testFinishButton = Key('test_finish_button');

  // ── Records Screen ───────────────────────────────────────────────────────
  static ValueKey<String> recordItem(int sessionId) =>
      ValueKey('record_item_$sessionId');
  static ValueKey<String> recordResumeButton(int sessionId) =>
      ValueKey('record_resume_$sessionId');

  // ── Collections Screens ──────────────────────────────────────────────────
  static ValueKey<String> collectionItem(int collectionId) =>
      ValueKey('collection_item_$collectionId');
  static ValueKey<String> collectionDeleteButton(int collectionId) =>
      ValueKey('collection_delete_$collectionId');
  static const collectionDetailPracticeButton = Key(
    'collection_detail_practice_button',
  );
  static ValueKey<String> collectionQuestionItem(int questionId) =>
      ValueKey('collection_question_$questionId');
  static ValueKey<String> collectionQuestionRemove(int questionId) =>
      ValueKey('collection_question_remove_$questionId');

  // ── Practice Modal Sheets (Node Picker, Overview, Collection Picker) ─────
  static const nodePickerCloseButton = Key('node_picker_close_button');
  static const nodePickerAllTile = Key('node_picker_all_tile');
  static ValueKey<String> nodePickerItem(String nodeId) =>
      ValueKey('node_picker_node_$nodeId');

  static const overviewCloseButton = Key('overview_close_button');
  static ValueKey<String> overviewItem(int index) =>
      ValueKey('overview_item_$index');

  static const collectionPickerToggleCreate = Key(
    'collection_picker_toggle_create',
  );
  static const collectionPickerNameField = Key('collection_picker_name_field');
  static const collectionPickerCreateButton = Key(
    'collection_picker_create_button',
  );
  static ValueKey<String> collectionPickerItem(int collectionId) =>
      ValueKey('collection_picker_item_$collectionId');

  // ── Settings Hub ─────────────────────────────────────────────────────────
  static const settingsTileAppearance = Key('settings_tile_appearance');
  static const settingsTilePractice = Key('settings_tile_practice');
  static const settingsTileAiTutor = Key('settings_tile_ai_tutor');
  static const settingsTileData = Key('settings_tile_data');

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
  static const switchHapticFeedback = Key('switch_haptic_feedback');
  static const switchConfettiEffect = Key('switch_confetti_effect');
  static ValueKey<String> questionCountButton(int count) =>
      ValueKey('test_q_count_$count');

  // ── Settings: AI Tutor ───────────────────────────────────────────────────
  static const aiProviderDropdown = Key('ai_provider_dropdown');
  static const aiProtocolDropdown = Key('ai_protocol_dropdown');
  static const aiModelDropdown = Key('ai_model_dropdown');
  static const aiCustomModelField = Key('ai_custom_model_field');
  static const aiApiKeyField = Key('ai_api_key_field');
  static const aiBaseUrlField = Key('ai_base_url_field');
  static const aiTestConnectionButton = Key('ai_test_connection_button');
  static const aiSystemPromptField = Key('ai_system_prompt_field');
  static const aiResetPromptButton = Key('ai_reset_prompt_button');
  static const switchAiIncludeStem = Key('switch_ai_include_stem');
  static const switchAiIncludeOptions = Key('switch_ai_include_options');
  static const switchAiIncludeAnswer = Key('switch_ai_include_answer');
  static const switchAiIncludeExplanation = Key(
    'switch_ai_include_explanation',
  );
  static const switchAiIncludeUserAnswer = Key('switch_ai_include_user_answer');
  static const aiReasoningEffortDropdown = Key('ai_reasoning_effort_dropdown');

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
}
