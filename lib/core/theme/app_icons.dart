import 'package:material_ui/material_ui.dart' show Icons;

/// Shared action and state glyphs. Keep the same symbol for a given action
/// across toolbars, sheets, empty states and settings.
abstract final class AppIcons {
  // Navigation uses outlined destinations and filled selections.
  static const library = Icons.book_outlined;
  static const librarySelected = Icons.book_rounded;
  static const review = Icons.bookmark_outline_rounded;
  static const reviewSelected = Icons.bookmark_rounded;
  static const test = Icons.timer_outlined;
  static const testSelected = Icons.timer_rounded;
  static const settings = Icons.settings_outlined;
  static const settingsSelected = Icons.settings_rounded;

  static const back = Icons.arrow_back_rounded;
  static const close = Icons.close_rounded;
  static const more = Icons.more_vert_rounded;
  static const previous = Icons.chevron_left_rounded;
  static const next = Icons.chevron_right_rounded;
  static const expand = Icons.expand_more_rounded;
  static const forward = Icons.arrow_forward_rounded;
  static const search = Icons.search_rounded;
  static const noResults = Icons.search_off_rounded;
  static const details = Icons.info_outline_rounded;
  static const retry = Icons.refresh_rounded;
  static const delete = Icons.delete_outline_rounded;
  static const eraseData = Icons.delete_forever_rounded;

  // Files move down into the app and up out of it.
  static const importFile = Icons.file_download_rounded;
  static const exportFile = Icons.file_upload_rounded;
  static const demoBanks = Icons.auto_stories_rounded;
  static const data = Icons.folder_zip_rounded;
  static const bank = Icons.menu_book_rounded;
  static const questions = Icons.quiz_rounded;
  static const chapter = Icons.account_tree_rounded;
  static const history = Icons.history_rounded;
  static const clearHistory = Icons.history_toggle_off_rounded;
  static const submittedTests = Icons.assignment_turned_in_rounded;

  // Practice and tests
  static const start = Icons.play_arrow_rounded;
  static const preview = Icons.visibility_rounded;
  static const star = Icons.star_outline_rounded;
  static const starred = Icons.star_rounded;
  static const chapters = Icons.format_list_bulleted_rounded;
  static const overview = Icons.grid_view_outlined;
  static const reset = Icons.restart_alt_rounded;
  static const explanation = Icons.lightbulb_rounded;
  static const flip = Icons.flip_rounded;
  static const reviewMistakes = Icons.replay_rounded;
  static const check = Icons.check_rounded;
  static const correct = Icons.check_circle_rounded;
  static const incorrect = Icons.cancel_rounded;
  static const missed = Icons.remove_circle_outline_rounded;
  static const complete = Icons.check_circle_outline_rounded;

  // Tutor and input
  static const tutor = Icons.auto_awesome_rounded;
  static const newChat = Icons.add_comment_rounded;
  static const send = Icons.arrow_upward_rounded;
  static const stop = Icons.stop_rounded;
  static const scrollToEnd = Icons.arrow_downward_rounded;
  static const useSuggestion = Icons.north_east_rounded;
  static const choices = Icons.format_list_bulleted_rounded;
  static const help = Icons.help_outline_rounded;
  static const compareAnswers = Icons.rule_rounded;
  static const steps = Icons.format_list_numbered_rounded;
  static const keyConcept = Icons.school_rounded;
  static const reasoning = Icons.psychology_rounded;
  static const endpoint = Icons.settings_ethernet_rounded;
  static const provider = Icons.lan_rounded;
  static const testConnection = Icons.speed_rounded;
  static const showSecret = preview;
  static const hideSecret = Icons.visibility_off_rounded;

  // Preferences and app states
  static const appearance = Icons.palette_rounded;
  static const practiceSettings = Icons.edit_note_rounded;
  static const autoAdvance = Icons.skip_next_rounded;
  static const progress = Icons.linear_scale_rounded;
  static const sound = Icons.volume_up_rounded;
  static const streak = Icons.music_note_rounded;
  static const haptics = Icons.vibration_rounded;
  static const celebration = Icons.celebration_rounded;
  static const selected = Icons.radio_button_checked_rounded;
  static const unselected = Icons.radio_button_unchecked_rounded;
  static const about = Icons.school_rounded;
  static const error = Icons.error_outline_rounded;
  static const offline = Icons.cloud_off_rounded;
  static const missingImage = Icons.broken_image_rounded;
  static const locked = Icons.lock_outline_rounded;
}

/// Glyph sizes in logical pixels. Hit areas belong to the surrounding controls.
abstract final class AppIconSize {
  static const caption = 16.0;
  static const inline = 18.0;
  static const list = 20.0;
  static const feedback = 22.0;
  static const action = 24.0;
  static const emptyState = 36.0;
  static const failure = 48.0;
}
