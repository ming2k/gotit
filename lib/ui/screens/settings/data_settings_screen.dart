import 'package:flutter/material.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/database/app_database.dart';
import '../../../domain/services/package_service.dart';
import '../../common/confirmation_dialog.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: sample data seeding, storage metrics, and full database reset.
class DataSettingsScreen extends StatefulWidget {
  final PackageService packageService;

  const DataSettingsScreen({
    super.key,
    required this.packageService,
  });

  @override
  State<DataSettingsScreen> createState() => _DataSettingsScreenState();
}

class _DataSettingsScreenState extends State<DataSettingsScreen> {
  bool _isSeeding = false;
  String _seedStatus = '';
  double _seedProgress = 0.0;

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
      final stats = await AppDatabase.instance.getDatabaseStats();
      if (mounted) {
        setState(() => _dbStats = stats);
      }
    } catch (_) {}
  }

  Future<void> _seedDemoPackages() async {
    setState(() {
      _isSeeding = true;
      _seedStatus = 'Preparing built-in demo packages...';
      _seedProgress = 0.0;
    });

    final successCount = await widget.packageService.seedDemoPackages(
      onProgress: (status, p) {
        if (mounted) {
          setState(() {
            _seedStatus = status;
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
        content: Text('Successfully loaded $successCount demo question banks!'),
      ),
    );
  }

  Future<void> _clearAllData() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Reset All Data',
      message:
          'This will permanently erase all question banks, study sessions, answer history, and collections. This action cannot be undone.',
      confirmText: 'Reset All Data',
      isDestructive: true,
    );

    if (confirmed) {
      await AppDatabase.instance.clearAll();
      await widget.packageService.purgeAllPackages();
      await _loadDatabaseStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            content: const Text('All database records have been reset.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SettingsPageScaffold(
      title: 'Data & Storage',
      children: [
        // ── Built-in Demo Packages ───────────────────────────────────
        SettingsSection(
          title: 'Sample Data & QA',
          footerText:
              'Seeds 7 verified question banks covering Multiple Choice, True/False, Fill in Blank, Cloze, Flashcards, and Reading Passage.',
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
                        'Built-in Demo Banks',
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
                      color: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.5),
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
                              child: CircularProgressIndicator(strokeWidth: 2),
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
                      label: const Text('Import 7 Built-in Demo Banks'),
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

        // ── Local Relational Storage ─────────────────────────────────
        SettingsSection(
          title: 'Storage Metrics',
          footerText:
              'Relational entity counts recorded in local SQLite database (quiz.db).',
          child: SettingsCard(
            padding: const EdgeInsets.all(16),
            child: _buildStorageStatsChips(theme),
          ),
        ),

        // ── Destructive Reset ────────────────────────────────────────
        SettingsSection(
          title: 'Data Management',
          footerText:
              'Permanently wipes all imported question banks, sessions, and answer history. This action cannot be undone.',
          child: SettingsCard(
            backgroundColor: theme.colorScheme.errorContainer.withValues(alpha: 0.1),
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
                        'Clear All Database Data',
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
                    icon: Icon(Icons.delete_outline_rounded, size: 18, color: theme.colorScheme.error),
                    label: Text(
                      'Reset All Data',
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.5)),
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
      (label: 'Banks', count: _dbStats['books'] ?? 0, icon: Icons.auto_stories_rounded),
      (label: 'Questions', count: _dbStats['questions'] ?? 0, icon: Icons.quiz_rounded),
      (label: 'Sessions', count: _dbStats['sessions'] ?? 0, icon: Icons.history_rounded),
      (label: 'Records', count: _dbStats['answers'] ?? 0, icon: Icons.assignment_turned_in_rounded),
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
              Icon(item.icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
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
