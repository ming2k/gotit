import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/errors/crash_reporter.dart';
import '../../../core/state/library_state.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/database/app_database.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_services.dart';
import '../../common/backup_actions.dart';
import '../../common/library_task.dart';
import '../../common/confirmation_dialog.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: backup/restore, storage metrics, and full database reset.
class DataSettingsScreen extends StatefulWidget {
  final PackageService packageService;
  final DemoSeedPort? demoSeeder;

  const DataSettingsScreen({
    super.key,
    required this.packageService,
    this.demoSeeder,
  });

  @override
  State<DataSettingsScreen> createState() => _DataSettingsScreenState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      FlagProperty(
        'demoSeeding',
        value: demoSeeder != null,
        ifTrue: 'demo seeding',
      ),
    );
  }
}

class _DataSettingsScreenState extends State<DataSettingsScreen> {
  Map<String, int> _dbStats = {
    'books': 0,
    'questions': 0,
    'sessions': 0,
    'answers': 0,
  };

  @override
  void initState() {
    super.initState();
    _loadDatabaseStats();
  }

  Future<void> _loadDatabaseStats() async {
    try {
      final stats = await context.read<AppDatabase>().getDatabaseStats();
      if (mounted) {
        setState(() => _dbStats = stats);
      }
    } catch (_) {}
  }

  Future<void> _seedDemoPackages() async {
    final seeder = widget.demoSeeder;
    if (seeder == null) return;
    await loadDemoBanks(context, seeder);
    if (mounted) await _loadDatabaseStats();
  }

  Future<void> _exportDiagnostics() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final reporter = context.read<CrashReporter>();
    final services = context.read<AppServices>();
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    final file = await reporter.diagnosticsFile();
    if (!mounted) return;
    if (file == null || !await file.exists()) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.diagnosticsUnavailable),
        ),
      );
      return;
    }

    if (services.capabilities.saveFileDialog) {
      final target = await services.fileDialog.saveFile(
        suggestedName: p.basename(file.path),
        extensions: const ['jsonl'],
        title: l10n.diagnosticsExport,
      );
      if (target == null) return;
      await file.copy(target.path);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.diagnosticsExport),
        ),
      );
      return;
    }

    await services.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/jsonl')],
        subject: l10n.diagnosticsExport,
        sharePositionOrigin: origin,
        text: l10n.diagnosticsExport,
      ),
    );
  }

  Future<void> _clearAllData() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.resetAllData,
      message: context.l10n.resetAllDataMessage,
      confirmText: context.l10n.resetAllData,
      isDestructive: true,
    );

    if (!confirmed || !mounted) return;

    final database = context.read<AppDatabase>();
    final library = context.read<LibraryState>();
    final strings = context.l10n;
    final packages = widget.packageService;
    var cleared = false;
    try {
      await runLibraryTask(context, strings.resetAllData, (_) async {
        await database.clearAll();
        cleared = true;
        await packages.purgeAllPackages();
      });
      if (!cleared || !mounted) return;
      await _showResetResult(strings.allDataReset);
    } catch (_) {
      if (mounted) {
        await _showResetResult(
          cleared ? strings.libraryCleanupError : strings.libraryWriteError,
        );
      }
    } finally {
      if (cleared) library.markDataReplaced();
    }
  }

  Future<void> _showResetResult(String message) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      content: Text(message),
      actions: [
        TextButton(
          key: AppKeys.libraryResultClose,
          onPressed: () => Navigator.pop(dialog),
          child: Text(dialog.l10n.close),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SettingsPageScaffold(
      title: context.l10n.dataStorage,
      children: [
        if (widget.demoSeeder != null)
          // ── Built-in Demo Packages (Dev Only) ───────────────────────
          SettingsSection(
            title: context.l10n.sampleDataQa,
            footerText: context.l10n.sampleDataDescription,
            child: SettingsCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SettingsIconBadge(icon: AppIcons.data),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          context.l10n.builtInDemoBanks,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      key: AppKeys.dataSeedDemoButton,
                      onPressed: _seedDemoPackages,
                      icon: const Icon(
                        AppIcons.demoBanks,
                        size: AppIconSize.inline,
                      ),
                      label: Text(context.l10n.importDemoBanks),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // ── Backup & Restore ─────────────────────────────────────────
        SettingsSection(
          title: context.l10n.backupRestore,
          footerText: context.l10n.backupDescription,
          child: SettingsCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    key: AppKeys.dataExportBackupButton,
                    onPressed: () => exportLibrary(context),
                    icon: const Icon(
                      AppIcons.exportFile,
                      size: AppIconSize.inline,
                    ),
                    label: Text(context.l10n.exportBackup),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: AppKeys.dataExportDiagnosticsButton,
                    onPressed: _exportDiagnostics,
                    icon: const Icon(
                      AppIcons.exportFile,
                      size: AppIconSize.inline,
                    ),
                    label: Text(context.l10n.exportDiagnostics),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: AppKeys.dataRestoreBackupButton,
                    onPressed: () => restoreLibrary(context),
                    icon: const Icon(
                      AppIcons.importFile,
                      size: AppIconSize.inline,
                    ),
                    label: Text(context.l10n.restoreBackup),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Local Relational Storage ─────────────────────────────────
        SettingsSection(
          title: context.l10n.storageMetrics,
          footerText: context.l10n.storageMetricsDescription,
          child: SettingsCard(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: _buildStorageStatsChips(theme),
            ),
          ),
        ),

        // ── Destructive Reset ────────────────────────────────────────
        SettingsSection(
          title: context.l10n.dataManagement,
          footerText: context.l10n.dataManagementDescription,
          child: SettingsCard(
            backgroundColor: theme.colorScheme.errorContainer.withValues(
              alpha: 0.1,
            ),
            borderSide: BorderSide(
              color: theme.colorScheme.error.withValues(alpha: 0.3),
              width: 0.8,
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SettingsIconBadge(
                      icon: AppIcons.eraseData,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        context.l10n.clearAllDatabaseData,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.error,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: AppKeys.dataClearAllButton,
                    onPressed: _clearAllData,
                    icon: Icon(
                      AppIcons.delete,
                      size: AppIconSize.inline,
                      color: theme.colorScheme.error,
                    ),
                    label: Text(
                      context.l10n.resetAllData,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: theme.colorScheme.error.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStorageStatsChips(ThemeData theme) {
    final statsItems = [
      (
        label: context.l10n.banks,
        count: _dbStats['books'] ?? 0,
        icon: AppIcons.bank,
      ),
      (
        label: context.l10n.questions,
        count: _dbStats['questions'] ?? 0,
        icon: AppIcons.questions,
      ),
      (
        label: context.l10n.sessions,
        count: _dbStats['sessions'] ?? 0,
        icon: AppIcons.history,
      ),
      (
        label: context.l10n.records,
        count: _dbStats['answers'] ?? 0,
        icon: AppIcons.submittedTests,
      ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: statsItems.map((item) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: theme.colorScheme.inset,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                item.icon,
                size: AppIconSize.caption,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                '${item.count} ${item.label}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
