import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../data/database/app_database.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../domain/services/package_service.dart';
import '../../common/confirmation_dialog.dart';

class SettingsScreen extends StatefulWidget {
  final PackageService packageService;

  const SettingsScreen({
    super.key,
    required this.packageService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _obscureApiKey = true;
  bool _isSeeding = false;
  String _seedStatus = '';

  late TextEditingController _apiKeyController;
  late TextEditingController _baseUrlController;
  late TextEditingController _systemPromptController;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsRepository>();
    _apiKeyController = TextEditingController(text: settings.aiApiKey);
    _baseUrlController = TextEditingController(text: settings.aiBaseUrl);
    _systemPromptController = TextEditingController(text: settings.aiSystemPrompt);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _systemPromptController.dispose();
    super.dispose();
  }

  Future<void> _seedDemoPackages() async {
    setState(() {
      _isSeeding = true;
      _seedStatus = 'Seeding built-in demo packages...';
    });

    final demoPackages = [
      'assets/demo_packages/demo-multiple-choice.zip',
      'assets/demo_packages/demo-true-false.zip',
      'assets/demo_packages/demo-fill-blank.zip',
      'assets/demo_packages/demo-cloze.zip',
      'assets/demo_packages/demo-flashcard.zip',
      'assets/demo_packages/demo-passage.zip',
      'assets/demo_packages/demo-comprehensive.zip',
    ];

    int successCount = 0;
    for (final assetPath in demoPackages) {
      final res = await widget.packageService.importFromAssets(
        assetPath,
        onProgress: (status, p) {
          if (mounted) {
            setState(() => _seedStatus = status);
          }
        },
      );
      if (res.isSuccess) successCount++;
    }

    if (!mounted) return;
    setState(() => _isSeeding = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Seeded $successCount demo question banks!')),
    );
  }

  Future<void> _clearAllData() async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Reset All Data',
      message: 'This will erase all question banks, study sessions, answers, and collections permanently.',
      confirmText: 'Reset All',
      isDestructive: true,
    );

    if (confirmed) {
      await AppDatabase.instance.clearAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All data has been cleared.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();

    final currentScheme = AiProviderCatalog.resolve(settings.aiProvider);
    final availableModels = currentScheme.models;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              // ── Appearance ──────────────────────────────────────────
              _sectionHeader(context, 'Appearance'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.brightness_6_rounded),
                      title: const Text('Theme Mode'),
                      trailing: DropdownButton<String>(
                        value: settings.themeMode,
                        underline: const SizedBox.shrink(),
                        onChanged: (val) {
                          if (val != null) settings.setThemeMode(val);
                        },
                        items: const [
                          DropdownMenuItem(value: 'system', child: Text('System')),
                          DropdownMenuItem(value: 'light', child: Text('Light')),
                          DropdownMenuItem(value: 'dark', child: Text('Dark')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              // ── Quiz & Feedback Experience ──────────────────────────
              _sectionHeader(context, 'Study & Quiz Experience'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.flash_on_rounded),
                      title: const Text('Auto Advance'),
                      subtitle: const Text('Automatically proceed on correct answer'),
                      value: settings.autoAdvance,
                      onChanged: (val) => settings.setAutoAdvance(val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.linear_scale_rounded),
                      title: const Text('Progress Bar'),
                      subtitle: const Text('Show visual progress track during quiz'),
                      value: settings.showPracticeProgress,
                      onChanged: (val) => settings.setShowPracticeProgress(val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.volume_up_rounded),
                      title: const Text('Sound Effects'),
                      subtitle: const Text('Play streak audio feedback on answers'),
                      value: settings.soundEffects,
                      onChanged: (val) => settings.setSoundEffects(val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.music_note_rounded),
                      title: const Text('Continuous Streak Sound'),
                      subtitle: const Text('Ascending pitch on consecutive correct answers'),
                      value: settings.continuousFeedback,
                      onChanged: settings.soundEffects
                          ? (val) => settings.setContinuousFeedback(val)
                          : null,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.vibration_rounded),
                      title: const Text('Haptic Feedback'),
                      subtitle: const Text('Vibrate on option clicks and submissions'),
                      value: settings.hapticFeedback,
                      onChanged: (val) => settings.setHapticFeedback(val),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.celebration_rounded),
                      title: const Text('Confetti Celebration'),
                      subtitle: const Text('Particle animation on correct answers'),
                      value: settings.confettiEffect,
                      onChanged: (val) => settings.setConfettiEffect(val),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              // ── Test Mode ──────────────────────────────────────────
              _sectionHeader(context, 'Test Mode'),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Test Question Count'),
                  trailing: DropdownButton<int>(
                    value: settings.testQuestionCount,
                    underline: const SizedBox.shrink(),
                    onChanged: (val) {
                      if (val != null) settings.setTestQuestionCount(val);
                    },
                    items: const [
                      DropdownMenuItem(value: 10, child: Text('10 questions')),
                      DropdownMenuItem(value: 20, child: Text('20 questions')),
                      DropdownMenuItem(value: 50, child: Text('50 questions')),
                      DropdownMenuItem(value: 100, child: Text('100 questions')),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              // ── AI Tutor Configuration ──────────────────────────────
              _sectionHeader(context, 'AI Tutor Configuration'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Provider selector
                      Text(
                        'Provider Scheme',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: currentScheme.id,
                        decoration: const InputDecoration(border: OutlineInputBorder()),
                        items: AiProviderCatalog.schemes.map((s) {
                          return DropdownMenuItem(value: s.id, child: Text(s.display));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            settings.setAiProvider(val);
                            final nextScheme = AiProviderCatalog.resolve(val);
                            settings.setAiModel(nextScheme.models.first.id);
                          }
                        },
                      ),
                      const SizedBox(height: 16),

                      // Model selector
                      Text(
                        'Model',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: availableModels.any((m) => m.id == settings.aiModel)
                            ? settings.aiModel
                            : availableModels.first.id,
                        decoration: const InputDecoration(border: OutlineInputBorder()),
                        items: availableModels.map((m) {
                          return DropdownMenuItem(value: m.id, child: Text(m.display));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) settings.setAiModel(val);
                        },
                      ),
                      const SizedBox(height: 16),

                      // Base URL (if custom)
                      if (currentScheme.usesCustomHost) ...[
                        Text(
                          'Base URL',
                          style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _baseUrlController,
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            hintText: 'https://api.example.com',
                            helperText: currentScheme.baseUrlHint,
                            helperMaxLines: 3,
                          ),
                          onChanged: (val) => settings.setAiBaseUrl(val),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // API Key
                      Text(
                        'API Key',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _apiKeyController,
                        obscureText: _obscureApiKey,
                        decoration: InputDecoration(
                          border: const OutlineInputBorder(),
                          hintText: 'Enter API Key',
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () {
                              setState(() => _obscureApiKey = !_obscureApiKey);
                            },
                          ),
                        ),
                        onChanged: (val) => settings.setAiApiKey(val),
                      ),
                      const SizedBox(height: 16),

                      // System Prompt
                      Text(
                        'System Prompt',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _systemPromptController,
                        maxLines: 3,
                        decoration: const InputDecoration(border: OutlineInputBorder()),
                        onChanged: (val) => settings.setAiSystemPrompt(val),
                      ),
                      const SizedBox(height: 16),

                      // Context Switches
                      Text(
                        'Context Included in Tutor Prompts',
                        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Question Stem'),
                        value: settings.aiContextIncludeStem,
                        onChanged: (val) => settings.setAiContextIncludeStem(val),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Options / Choices'),
                        value: settings.aiContextIncludeOptions,
                        onChanged: (val) => settings.setAiContextIncludeOptions(val),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Correct Answer'),
                        value: settings.aiContextIncludeAnswer,
                        onChanged: (val) => settings.setAiContextIncludeAnswer(val),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Official Explanation'),
                        value: settings.aiContextIncludeExplanation,
                        onChanged: (val) => settings.setAiContextIncludeExplanation(val),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),
              // ── Built-in Demo Packages ──────────────────────────────
              _sectionHeader(context, 'Sample Data & QA'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.dataset_rounded),
                      title: const Text('Load Built-in Demo Packages'),
                      subtitle: const Text('Seeds 7 sample question banks covering all question types'),
                      trailing: const Icon(Icons.file_download_outlined),
                      onTap: _seedDemoPackages,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              // ── Data Management ─────────────────────────────────────
              _sectionHeader(context, 'Data Management'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.delete_forever_rounded, color: Colors.red),
                      title: const Text('Clear All Database Data', style: TextStyle(color: Colors.red)),
                      subtitle: const Text('Wipes all local question banks, sessions, and records'),
                      onTap: _clearAllData,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
              Center(
                child: Text(
                  'GotIt v1.0.0',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
          if (_isSeeding)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(_seedStatus),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
