import '../../data/models/ai_quick_prompt.dart';
import '../../l10n/l10n.dart';

/// Translate defaults at display time. An edited label and an edited message
/// are independent, so changing one keeps the other in the app language.
extension AiQuickPromptText on AiQuickPrompt {
  static const responseToken = '{response}';
  bool get supportsResponse => id == 'mistake' || id == 'missed';

  String messageFor(AppLocalizations strings, String? response) {
    final message = promptText(strings);
    return supportsResponse && response != null
        ? message.replaceAll(responseToken, response)
        : message;
  }

  String labelText(AppLocalizations strings) =>
      label ??
      switch (id) {
        'explain' => strings.aiActionExplain,
        'hint' => strings.aiActionHint,
        'simpler' => strings.aiActionSimpler,
        'mistake' => strings.aiActionMistake,
        'missed' => strings.aiActionMissed,
        'evidence' => strings.aiActionEvidence,
        'why_answer' => strings.aiActionWhyAnswer,
        'wrong_options' => strings.aiActionWrongOptions,
        'step_by_step' => strings.aiActionSteps,
        'key_concept' => strings.aiActionConcept,
        _ => throw StateError('Missing quick prompt label'),
      };

  String promptText(AppLocalizations strings) =>
      prompt ??
      switch (id) {
        'explain' => strings.aiPromptExplain,
        'hint' => strings.aiPromptHint,
        'simpler' => strings.aiPromptSimpler,
        'mistake' => strings.aiPromptMistake(responseToken),
        'missed' => strings.aiPromptMissed(responseToken),
        'evidence' => strings.aiPromptEvidence,
        'why_answer' => strings.aiPromptWhyAnswer,
        'wrong_options' => strings.aiPromptWrongOptions,
        'step_by_step' => strings.aiPromptStepByStep,
        'key_concept' => strings.aiPromptKeyConcept,
        _ => throw StateError('Missing quick prompt message'),
      };

  AiQuickPrompt edited(
    AppLocalizations strings, {
    required String label,
    required String prompt,
  }) {
    final original = AiQuickPrompt(id: id);
    return AiQuickPrompt(
      id: id,
      enabled: enabled,
      label: isCustom || label.trim() != original.labelText(strings)
          ? label.trim()
          : null,
      prompt: isCustom || prompt.trim() != original.promptText(strings)
          ? prompt.trim()
          : null,
    );
  }
}
