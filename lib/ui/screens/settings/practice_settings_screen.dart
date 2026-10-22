import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/repositories/settings_repository.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: interaction toggles, feedback effects, and exam volume.
class PracticeSettingsScreen extends StatelessWidget {
  const PracticeSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();

    return SettingsPageScaffold(
      title: 'Practice & Feedback',
      children: [
        // ── Interaction & Tactile Behaviors ──────────────────────────
        SettingsSection(
          title: 'Study & Quiz Experience',
          footerText:
              'Auto Advance proceeds immediately on correct answers. Ascending Pitch elevates chime frequency during consecutive streaks. Explanations reveal author notes upon submission.',
          child: SettingsCard(
            child: Column(
              children: [
                SettingsSwitchTile(
                  key: AppKeys.switchAutoAdvance,
                  leading: const SettingsIconBadge(
                    icon: Icons.skip_next_rounded,
                    color: Color(0xFFFF9500),
                  ),
                  title: 'Auto Advance',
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
                  title: 'Show Explanations',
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
                  title: 'Progress Bar',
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
                  title: 'Sound Effects',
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
                  title: 'Ascending Pitch Streak',
                  value: settings.continuousFeedback,
                  enabled: settings.soundEffects,
                  onChanged: (val) => settings.setContinuousFeedback(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchHapticFeedback,
                  leading: const SettingsIconBadge(
                    icon: Icons.vibration_rounded,
                    color: Color(0xFFFF2D55),
                  ),
                  title: 'Haptic Feedback',
                  value: settings.hapticFeedback,
                  onChanged: (val) => settings.setHapticFeedback(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchConfettiEffect,
                  leading: const SettingsIconBadge(
                    icon: Icons.celebration_rounded,
                    color: Color(0xFF34C759),
                  ),
                  title: 'Confetti Celebration',
                  value: settings.confettiEffect,
                  onChanged: (val) => settings.setConfettiEffect(val),
                ),
              ],
            ),
          ),
        ),

        // ── Exam volume defaults ─────────────────────────────────────
        SettingsSection(
          title: 'Exam & Test Mode',
          footerText:
              'Default number of questions sampled from the active bank when starting a mock examination.',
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
                        'Test Question Count',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                              fontSize: 15,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${settings.testQuestionCount} items',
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
                        : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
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
