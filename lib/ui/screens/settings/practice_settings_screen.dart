import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/models/haptic_mode.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_capabilities.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: interaction toggles and feedback effects.
class PracticeSettingsScreen extends StatelessWidget {
  const PracticeSettingsScreen({super.key});

  String _label(AppLocalizations strings, HapticMode mode) => switch (mode) {
    HapticMode.off => strings.hapticOff,
    HapticMode.gentle => strings.hapticGentle,
    HapticMode.standard => strings.hapticStandard,
  };

  Future<void> _chooseHaptics(BuildContext context) async {
    final settings = context.read<SettingsRepository>();
    final strings = context.l10n;
    final mode = await showDialog<HapticMode>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(strings.hapticFeedback),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        children: [
          for (final option in HapticMode.values)
            Semantics(
              selected: option == settings.hapticMode,
              child: SimpleDialogOption(
                key: AppKeys.hapticOption(option.name),
                onPressed: () => Navigator.pop(context, option),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Icon(
                        option == settings.hapticMode
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_label(strings, option)),
                            if (option != HapticMode.off)
                              Text(
                                option == HapticMode.gentle
                                    ? strings.hapticGentleHint
                                    : strings.hapticStandardHint,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (mode != null && context.mounted) await settings.setHapticMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();
    final capabilities = context.watch<AppCapabilities>();

    return SettingsPageScaffold(
      title: context.l10n.practiceFeedback,
      children: [
        // ── Interaction & Tactile Behaviors ──────────────────────────
        SettingsSection(
          title: context.l10n.studyQuizExperience,
          footerText: context.l10n.studyQuizDescription,
          child: SettingsCard(
            child: Column(
              children: [
                SettingsSwitchTile(
                  key: AppKeys.switchAutoAdvance,
                  leading: const SettingsIconBadge(
                    icon: Icons.skip_next_rounded,
                  ),
                  title: context.l10n.autoAdvance,
                  value: settings.autoAdvance,
                  onChanged: (val) => settings.setAutoAdvance(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchShowAnalysis,
                  leading: const SettingsIconBadge(
                    icon: Icons.lightbulb_rounded,
                  ),
                  title: context.l10n.showExplanations,
                  value: settings.showAnalysis,
                  onChanged: (val) => settings.setShowAnalysis(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchShowProgress,
                  leading: const SettingsIconBadge(
                    icon: Icons.linear_scale_rounded,
                  ),
                  title: context.l10n.progressBar,
                  value: settings.showPracticeProgress,
                  onChanged: (val) => settings.setShowPracticeProgress(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchSoundEffects,
                  leading: const SettingsIconBadge(
                    icon: Icons.volume_up_rounded,
                  ),
                  title: context.l10n.soundEffects,
                  value: settings.soundEffects,
                  onChanged: (val) => settings.setSoundEffects(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchContinuousFeedback,
                  leading: const SettingsIconBadge(
                    icon: Icons.music_note_rounded,
                  ),
                  title: context.l10n.ascendingPitch,
                  value: settings.continuousFeedback,
                  enabled: settings.soundEffects,
                  onChanged: (val) => settings.setContinuousFeedback(val),
                ),
                if (capabilities.haptics) ...[
                  const SettingsDivider(),
                  SettingsTile(
                    key: AppKeys.hapticModeTile,
                    leading: const SettingsIconBadge(
                      icon: Icons.vibration_rounded,
                    ),
                    title: context.l10n.hapticFeedback,
                    value: _label(context.l10n, settings.hapticMode),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _chooseHaptics(context),
                  ),
                ],
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchConfettiEffect,
                  leading: const SettingsIconBadge(
                    icon: Icons.celebration_rounded,
                  ),
                  title: context.l10n.confettiCelebration,
                  value: settings.confettiEffect,
                  onChanged: (val) => settings.setConfettiEffect(val),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
