import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/constants/app_keys.dart';
import '../../../core/errors/crash_reporter.dart';
import '../../../core/state/app_data_revision.dart';
import '../../../data/database/app_database.dart';
import '../../../domain/services/backup_service.dart';
import '../../../domain/services/package_service.dart';
import '../../../l10n/l10n.dart';
import '../../../platform/app_services.dart';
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
  bool _isSeeding = false;
  String _seedStatus = '';
  double _seedProgress = 0.0;

  bool _isBackingUp = false;
  bool _isRestoring = false;
  String _backupStatus = '';
  double? _backupProgress;
  Future<BackupService>? _backupServiceFuture;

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

    setState(() {
      _isSeeding = true;
      _seedStatus = context.l10n.preparingDemo;
      _seedProgress = 0.0;
    });

    final successCount = await seeder.seedDemoPackages(
      onProgress: (phase, p) {
        if (mounted) {
          setState(() {
            _seedStatus = _importPhaseLabel(phase);
            _seedProgress = p ?? 0.5;
          });
        }
      },
    );

    if (!mounted) return;
    setState(() {
      _isSeeding = false;
      _seedProgress = 1.0;
    });

    await _loadDatabaseStats();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(context.l10n.demoLoaded(successCount)),
      ),
    );
  }

  String _backupPhaseLabel(BackupPhase phase) {
    switch (phase) {
      case BackupPhase.creatingSnapshot:
        return context.l10n.creatingSnapshot;
      case BackupPhase.hashingSnapshot:
        return context.l10n.hashingSnapshot;
      case BackupPhase.packingArchive:
        return context.l10n.packingArchive;
      case BackupPhase.packingAssets:
        return context.l10n.packingAssets;
      case BackupPhase.complete:
        return context.l10n.backupComplete;
      case BackupPhase.readingArchive:
        return context.l10n.readingArchive;
      case BackupPhase.validatingDatabase:
        return context.l10n.validatingDatabase;
      case BackupPhase.installingBackup:
        return context.l10n.installingBackup;
      case BackupPhase.restoreComplete:
        return context.l10n.restoreComplete;
    }
  }

  String _importPhaseLabel(ImportPhase phase) {
    switch (phase) {
      case ImportPhase.readingFile:
        return context.l10n.readingPackage;
      case ImportPhase.verifying:
        return context.l10n.verifyingPackage;
      case ImportPhase.saving:
        return context.l10n.savingQuestions;
      case ImportPhase.complete:
        return context.l10n.importComplete;
    }
  }

  Future<void> _exportDiagnostics() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final reporter = context.read<CrashReporter>();
    final services = context.read<AppServices>();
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

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/jsonl')],
        subject: l10n.diagnosticsExport,
        text: l10n.diagnosticsExport,
      ),
    );
  }

  Future<BackupService> _backupService() {
    return _backupServiceFuture ??= BackupService.create(
      paths: context.read<AppServices>().paths,
      database: context.read<AppDatabase>(),
      packageService: widget.packageService,
    );
  }

  Future<void> _exportBackup() async {
    if (_isBackingUp || _isRestoring) return;
    final l10n = context.l10n;
    final services = context.read<AppServices>();
    setState(() {
      _isBackingUp = true;
      _backupStatus = l10n.preparingBackup;
      _backupProgress = 0;
    });

    try {
      final service = await _backupService();
      final stamp = DateTime.now()
          .toUtc()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      final suggestedName = 'GotIt-$stamp.gotitbackup';

      final File destination;
      if (services.capabilities.saveFileDialog) {
        final chosen = await services.fileDialog.saveFile(
          suggestedName: suggestedName,
          extensions: const ['gotitbackup'],
          title: l10n.exportBackup,
        );
        if (chosen == null) {
          if (mounted) {
            setState(() {
              _isBackingUp = false;
              _backupStatus = '';
              _backupProgress = null;
            });
          }
          return;
        }
        destination = chosen;
      } else {
        final directory = await getTemporaryDirectory();
        destination = File(p.join(directory.path, suggestedName));
      }

      final result = await service.exportTo(
        destination,
        onProgress: (phase, progress) {
          if (mounted) {
            setState(() {
              _backupStatus = _backupPhaseLabel(phase);
              _backupProgress = progress;
            });
          }
        },
      );

      if (!mounted) return;
      if (services.capabilities.shareSheet) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(result.file.path, mimeType: 'application/zip')],
            subject: l10n.exportBackup,
            text: l10n.backupShareText(
              result.manifest.bookCount,
              result.manifest.questionCount,
            ),
          ),
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              l10n.backupCreated(
                result.manifest.bookCount,
                result.manifest.questionCount,
              ),
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              l10n.backupFailed(
                error is BackupException ? error.message : '$error',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBackingUp = false;
          _backupStatus = '';
          _backupProgress = null;
        });
      }
    }
  }

  Future<void> _restoreBackup() async {
    if (_isBackingUp || _isRestoring) return;

    final picked = await context.read<AppServices>().fileDialog.pickFile(
      extensions: const ['gotitbackup'],
      title: context.l10n.selectBackup,
    );
    final path = picked?.path;
    if (path == null || !mounted) return;

    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: context.l10n.restoreLibraryBackup,
      message: context.l10n.restoreMessage,
      confirmText: context.l10n.restoreBackupConfirm,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _isRestoring = true;
      _backupStatus = context.l10n.validatingBackup;
      _backupProgress = 0;
    });

    try {
      final service = await _backupService();
      final result = await service.restoreFrom(
        File(path),
        onProgress: (phase, progress) {
          if (mounted) {
            setState(() {
              _backupStatus = _backupPhaseLabel(phase);
              _backupProgress = progress;
            });
          }
        },
      );

      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: Text(context.l10n.restoreComplete),
          content: Text(
            context.l10n.restoredSummary(
              result.manifest.bookCount,
              result.manifest.questionCount,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(context.l10n.reload),
            ),
          ],
        ),
      );
      if (mounted) {
        context.read<AppDataRevision>().markDataReplaced();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              context.l10n.restoreFailed(
                error is BackupException ? error.message : '$error',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRestoring = false;
          _backupStatus = '';
          _backupProgress = null;
        });
      }
    }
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

    await context.read<AppDatabase>().clearAll();
    await widget.packageService.purgeAllPackages();
    await _loadDatabaseStats();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          content: Text(context.l10n.allDataReset),
        ),
      );
    }
  }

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
                      const SettingsIconBadge(
                        icon: Icons.folder_zip_rounded,
                        color: Color(0xFF0D9488),
                      ),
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
                  if (_isSeeding) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _seedStatus,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: _seedProgress > 0 ? _seedProgress : null,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        key: AppKeys.dataSeedDemoButton,
                        onPressed: _seedDemoPackages,
                        icon: const Icon(Icons.file_download_rounded, size: 18),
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
                    onPressed: _isBackingUp || _isRestoring
                        ? null
                        : _exportBackup,
                    icon: const Icon(Icons.archive_outlined, size: 18),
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
                    onPressed: _isBackingUp || _isRestoring
                        ? null
                        : _exportDiagnostics,
                    icon: const Icon(Icons.bug_report_outlined, size: 18),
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
                    onPressed: _isBackingUp || _isRestoring
                        ? null
                        : _restoreBackup,
                    icon: const Icon(Icons.unarchive_outlined, size: 18),
                    label: Text(context.l10n.restoreBackup),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                if (_isBackingUp || _isRestoring) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _backupStatus,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: _backupProgress,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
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
            child: _buildStorageStatsChips(theme),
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
                      icon: Icons.delete_forever_rounded,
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
                      Icons.delete_outline_rounded,
                      size: 18,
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
        icon: Icons.auto_stories_rounded,
      ),
      (
        label: context.l10n.questions,
        count: _dbStats['questions'] ?? 0,
        icon: Icons.quiz_rounded,
      ),
      (
        label: context.l10n.sessions,
        count: _dbStats['sessions'] ?? 0,
        icon: Icons.history_rounded,
      ),
      (
        label: context.l10n.records,
        count: _dbStats['answers'] ?? 0,
        icon: Icons.assignment_turned_in_rounded,
      ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: statsItems.map((item) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                item.icon,
                size: 14,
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
