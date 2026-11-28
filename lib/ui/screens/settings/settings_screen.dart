import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../data/database/app_database.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import 'ai_tutor_settings_screen.dart';
import 'appearance_settings_screen.dart';
import 'components/settings_widgets.dart';
import 'data_settings_screen.dart';
import 'practice_settings_screen.dart';

/// Root settings hub adhering to Apple HIG & M3 rhythmic navigation.
///
/// Features clean, single-line rows with a unified ~52 dp height, right-aligned
/// live values, and zero in-tile subtitle wrapping.
class SettingsScreen extends StatefulWidget {
  final PackageService packageService;
  final ValueListenable<int>? refreshSignal;
  final AppEnvironment environment;
  final DemoSeedPort? demoSeeder;

  const SettingsScreen({
    super.key,
    required this.packageService,
    this.refreshSignal,
    this.environment = const AppEnvironment.prod(),
    this.demoSeeder,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _bankCount = 0;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadStats();
    _loadVersion();
    widget.refreshSignal?.addListener(_loadStats);
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_loadStats);
    super.dispose();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // Platform metadata is unavailable in widget tests and some desktop
      // sandboxes; the footer falls back to the pubspec version string.
    }
  }

  Future<void> _loadStats() async {
    try {
      final stats = await context.read<AppDatabase>().getDatabaseStats();
      if (mounted) {
        setState(() => _bankCount = stats['books'] ?? 0);
      }
    } catch (_) {}
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page))
        .then((_) => _loadStats());
  }

  String _themeModeLabel(BuildContext context, String mode) {
    switch (mode) {
      case 'light':
        return context.l10n.light;
      case 'dark':
        return context.l10n.dark;
      default:
        return context.l10n.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();

    final aiProvider = AiProviderCatalog.resolve(settings.aiProvider);
    final isKeyConfigured = settings.aiApiKey.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.settings),
        scrolledUnderElevation: 0.5,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              _buildHeroHeader(theme),
              const SizedBox(height: 20),

              // ── Preferences ──────────────────────────────────────────
              SettingsSection(
                title: context.l10n.preferences,
                child: SettingsCard(
                  child: Column(
                    children: [
                      SettingsNavTile(
                        key: AppKeys.settingsTileAppearance,
                        leading: const SettingsIconBadge(
                          icon: Icons.palette_rounded,
                          color: Color(0xFF5856D6),
                        ),
                        title: context.l10n.appearance,
                        value: _themeModeLabel(context, settings.themeMode),
                        onTap: () =>
                            _open(context, const AppearanceSettingsScreen()),
                      ),
                      const SettingsDivider(),
                      SettingsNavTile(
                        key: AppKeys.settingsTilePractice,
                        leading: const SettingsIconBadge(
                          icon: Icons.edit_note_rounded,
                          color: Color(0xFFFF9500),
                        ),
                        title: context.l10n.practiceFeedback,
                        value: context.l10n.testQuestionCountQs(
                          settings.testQuestionCount,
                        ),
                        onTap: () =>
                            _open(context, const PracticeSettingsScreen()),
                      ),
                    ],
                  ),
                ),
              ),

              // ── AI Tutor ─────────────────────────────────────────────
              SettingsSection(
                title: context.l10n.aiTutor,
                child: SettingsCard(
                  child: SettingsNavTile(
                    key: AppKeys.settingsTileAiTutor,
                    leading: SettingsIconBadge(
                      icon: Icons.auto_awesome_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: aiProvider.name,
                    value: settings.aiModel,
                    trailing: SettingsStatusPill(
                      label: isKeyConfigured
                          ? context.l10n.ready
                          : context.l10n.noKey,
                      isPositive: isKeyConfigured,
                    ),
                    onTap: () => _open(context, const AiTutorSettingsScreen()),
                  ),
                ),
              ),

              // ── Data ─────────────────────────────────────────────────
              SettingsSection(
                title: context.l10n.data,
                child: SettingsCard(
                  child: SettingsNavTile(
                    key: AppKeys.settingsTileData,
                    leading: const SettingsIconBadge(
                      icon: Icons.folder_zip_rounded,
                      color: Color(0xFF0D9488),
                    ),
                    title: context.l10n.dataStorage,
                    value: _bankCount > 0
                        ? context.l10n.bankCount(_bankCount)
                        : context.l10n.manage,
                    onTap: () => _open(
                      context,
                      DataSettingsScreen(
                        packageService: widget.packageService,
                        demoSeeder: widget.demoSeeder,
                      ),
                    ),
                  ),
                ),
              ),

              // ── App Footer ───────────────────────────────────────────
              const SizedBox(height: 12),
              _buildFooter(theme),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  theme.colorScheme.primary,
                  theme.colorScheme.primary.withValues(alpha: 0.8),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: theme.colorScheme.primary.withValues(alpha: 0.22),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.tune_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.preferencesAi,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.customizePractice,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(ThemeData theme) {
    return Center(
      child: Column(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.school_rounded,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.environment.isDev
                ? context.l10n.versionLabelDev(
                    _version.isEmpty ? '1.0.0' : _version,
                  )
                : context.l10n.versionLabel(
                    _version.isEmpty ? '1.0.0' : _version,
                  ),
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.craftedFor,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
