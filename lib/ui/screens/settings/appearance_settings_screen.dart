import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../l10n/l10n.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: visual atmosphere, themes, and interface language.
class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsRepository>();

    return SettingsPageScaffold(
      title: context.l10n.appearance,
      children: [
        // ── Theme Palette (Apple Display & Brightness style) ────────
        SettingsSection(
          title: context.l10n.theme,
          footerText: context.l10n.themeDescription,
          child: SettingsCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [_ThemeModePreviewGroup(settings: settings)],
            ),
          ),
        ),

        // ── Interface Language ──────────────────────────────────────
        SettingsSection(
          title: context.l10n.language,
          footerText: context.l10n.languageDescription,
          child: SettingsCard(
            child: Column(
              children: [
                _LanguageRow(
                  key: AppKeys.langSystem,
                  label: context.l10n.system,
                  code: 'system',
                  currentCode: settings.locale,
                  onSelected: () => settings.setLocale('system'),
                ),
                const SettingsDivider(indent: 16),
                _LanguageRow(
                  key: AppKeys.langEn,
                  label: context.l10n.english,
                  code: 'en',
                  currentCode: settings.locale,
                  onSelected: () => settings.setLocale('en'),
                ),
                const SettingsDivider(indent: 16),
                _LanguageRow(
                  key: AppKeys.langZh,
                  label: context.l10n.chinese,
                  code: 'zh',
                  currentCode: settings.locale,
                  onSelected: () => settings.setLocale('zh'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Miniature UI preview cards inspired by Apple HIG Display & Brightness settings.
class _ThemeModePreviewGroup extends StatelessWidget {
  final SettingsRepository settings;

  const _ThemeModePreviewGroup({required this.settings});

  @override
  Widget build(BuildContext context) {
    final modes = [
      (mode: 'system', label: context.l10n.system),
      (mode: 'light', label: context.l10n.light),
      (mode: 'dark', label: context.l10n.dark),
    ];

    return Row(
      children: modes.map((item) {
        final isSelected = settings.themeMode == item.mode;
        Key themeKey;
        if (item.mode == 'system') {
          themeKey = AppKeys.themeModeSystem;
        } else if (item.mode == 'light') {
          themeKey = AppKeys.themeModeLight;
        } else {
          themeKey = AppKeys.themeModeDark;
        }

        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: InkWell(
              key: themeKey,
              onTap: () => settings.setThemeMode(item.mode),
              borderRadius: BorderRadius.circular(12),
              child: Column(
                children: [
                  _ThemeMockupCard(mode: item.mode, isSelected: isSelected),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 14,
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: isSelected
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Stylized miniature phone interface preview illustrating light/dark palettes.
class _ThemeMockupCard extends StatelessWidget {
  final String mode;
  final bool isSelected;

  const _ThemeMockupCard({required this.mode, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 78,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: primary.withValues(alpha: 0.22),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: _buildMockupContent(primary),
    );
  }

  Widget _buildMockupContent(Color primary) {
    if (mode == 'system') {
      return Row(
        children: [
          Expanded(child: _singleMockup(isDark: false, primary: primary)),
          Container(width: 1, color: Colors.grey.withValues(alpha: 0.25)),
          Expanded(child: _singleMockup(isDark: true, primary: primary)),
        ],
      );
    }
    return _singleMockup(isDark: mode == 'dark', primary: primary);
  }

  Widget _singleMockup({required bool isDark, required Color primary}) {
    final bg = isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final cardBg = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final textMuted = isDark
        ? const Color(0xFF636366)
        : const Color(0xFFC7C7CC);

    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Simulated top navigation bar
          Row(
            children: [
              Container(
                width: 10,
                height: 3,
                decoration: BoxDecoration(
                  color: primary,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const Spacer(),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: textMuted,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),

          // Simulated content card
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: textMuted.withValues(alpha: 0.25),
                  width: 0.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 18,
                    height: 2.5,
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const SizedBox(height: 2.5),
                  Container(
                    width: 26,
                    height: 2,
                    decoration: BoxDecoration(
                      color: textMuted,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: double.infinity,
                    height: 6,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A clean single-line language row with a right-aligned checkmark.
class _LanguageRow extends StatelessWidget {
  final String label;
  final String code;
  final String currentCode;
  final VoidCallback onSelected;

  const _LanguageRow({
    super.key,
    required this.label,
    required this.code,
    required this.currentCode,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSelected = currentCode == code;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onSelected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 15,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
