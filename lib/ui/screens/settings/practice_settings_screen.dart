import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_capabilities.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: interaction toggles, feedback effects, and exam volume.
class PracticeSettingsScreen extends StatelessWidget {
  const PracticeSettingsScreen({super.key});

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
                    color: Color(0xFFFF9500),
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
                    color: Color(0xFF0D9488),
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
                    color: Color(0xFF007AFF),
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
                    color: Color(0xFF5856D6),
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
                    color: Color(0xFFAF52DE),
                  ),
                  title: context.l10n.ascendingPitch,
                  value: settings.continuousFeedback,
                  enabled: settings.soundEffects,
                  onChanged: (val) => settings.setContinuousFeedback(val),
                ),
                if (capabilities.haptics) ...[
                  const SettingsDivider(),
                  SettingsSwitchTile(
                    key: AppKeys.switchHapticFeedback,
                    leading: const SettingsIconBadge(
                      icon: Icons.vibration_rounded,
                      color: Color(0xFFFF2D55),
                    ),
                    title: context.l10n.hapticFeedback,
                    value: settings.hapticFeedback,
                    onChanged: (val) => settings.setHapticFeedback(val),
                  ),
                ],
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchConfettiEffect,
                  leading: const SettingsIconBadge(
                    icon: Icons.celebration_rounded,
                    color: Color(0xFF34C759),
                  ),
                  title: context.l10n.confettiCelebration,
                  value: settings.confettiEffect,
                  onChanged: (val) => settings.setConfettiEffect(val),
                ),
              ],
            ),
          ),
        ),

        // ── Exam volume defaults ─────────────────────────────────────
        SettingsSection(
          title: context.l10n.examTestMode,
          footerText: context.l10n.examDescription,
          child: SettingsCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const SettingsIconBadge(
                      icon: Icons.timer_rounded,
                      color: Color(0xFF10B981),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        context.l10n.testQuestionCount,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.items(settings.testQuestionCount),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _QuestionCountSegmentedPicker(settings: settings),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A compact, rhythmic segmented question-count picker (10 / 20 / 50 / 100).
class _QuestionCountSegmentedPicker extends StatelessWidget {
  final SettingsRepository settings;

  const _QuestionCountSegmentedPicker({required this.settings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const counts = [10, 20, 50, 100];

    return Row(
      children: counts.map((count) {
        final isSelected = settings.testQuestionCount == count;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3.0),
            child: InkWell(
              key: AppKeys.questionCountButton(count),
              onTap: () => settings.setTestQuestionCount(count),
              borderRadius: BorderRadius.circular(10),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.5,
                          ),
                    width: isSelected ? 1.6 : 0.8,
                  ),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? theme.colorScheme.onPrimaryContainer
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
