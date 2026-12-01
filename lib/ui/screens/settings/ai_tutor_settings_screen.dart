import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../domain/services/ai_service.dart';
import '../../../l10n/l10n.dart';
import 'components/provider_logo.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: AI tutor connection, model, persona, and
/// prompt context.
///
/// Every choice is a single-line grouped row whose current value is shown on
/// the right; tapping it opens a bottom-sheet picker. Free-text inputs sit in
/// labelled rows with a filled field that contrasts with the card surface.
class AiTutorSettingsScreen extends StatefulWidget {
  const AiTutorSettingsScreen({super.key});

  @override
  State<AiTutorSettingsScreen> createState() => _AiTutorSettingsScreenState();
}

const String _customModelId = '__custom__';
const List<String> _reasoningEfforts = ['low', 'medium', 'high'];

class _AiTutorSettingsScreenState extends State<AiTutorSettingsScreen> {
  bool _obscureApiKey = true;
  bool _editingCustomModel = false;
  Timer? _apiKeyDebounce;
  String? _pendingApiKey;
  SettingsRepository? _apiKeySettings;
  bool _isTestingConnection = false;
  ({bool success, String message})? _connectionTestResult;

  late TextEditingController _apiKeyController;
  late TextEditingController _baseUrlController;
  late TextEditingController _systemPromptController;
  late TextEditingController _customModelController;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsRepository>();
    _apiKeyController = TextEditingController(text: settings.aiApiKey);
    _baseUrlController = TextEditingController(text: settings.aiBaseUrl);
    _systemPromptController = TextEditingController(
      text: settings.aiSystemPrompt,
    );
    _customModelController = TextEditingController(text: settings.aiModel);
  }

  @override
  void dispose() {
    _apiKeyDebounce?.cancel();
    final pending = _pendingApiKey;
    final settings = _apiKeySettings;
    if (pending != null && settings != null) {
      unawaited(settings.setAiApiKey(pending).catchError((_) {}));
    }
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _systemPromptController.dispose();
    _customModelController.dispose();
    super.dispose();
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _testAiConnection(SettingsRepository settings) async {
    setState(() {
      _isTestingConnection = true;
      _connectionTestResult = null;
    });

    final aiService = AiService(settings);
    try {
      final latency = await aiService.testConnection(
        apiKey: _apiKeyController.text,
        baseUrl: _baseUrlController.text,
        providerId: settings.aiProvider,
        protocol: settings.aiProtocol,
        model: settings.aiModel,
      );
      if (mounted) {
        setState(() {
          _isTestingConnection = false;
          _connectionTestResult = (
            success: true,
            message: context.l10n.connectedIn(latency),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        final cleanMsg = e.toString().replaceFirst('Exception: ', '');
        setState(() {
          _isTestingConnection = false;
          _connectionTestResult = (success: false, message: cleanMsg);
        });
      }
    }
  }

  void _resetSystemPrompt(SettingsRepository settings) {
    _systemPromptController.text = SettingsRepository.defaultSystemPrompt;
    settings.setAiSystemPrompt(SettingsRepository.defaultSystemPrompt);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        content: Text(context.l10n.systemPromptRestored),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _scheduleApiKeySave(String value, SettingsRepository settings) {
    _pendingApiKey = value;
    _apiKeySettings = settings;
    _apiKeyDebounce?.cancel();
    _apiKeyDebounce = Timer(const Duration(milliseconds: 400), () {
      final pending = _pendingApiKey;
      _pendingApiKey = null;
      if (pending != null) unawaited(_saveApiKey(pending, settings));
    });
  }

  void _flushApiKey(SettingsRepository settings) {
    _apiKeyDebounce?.cancel();
    final pending = _pendingApiKey;
    _pendingApiKey = null;
    if (pending != null) unawaited(_saveApiKey(pending, settings));
  }

  Future<void> _saveApiKey(String value, SettingsRepository settings) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await settings.setAiApiKey(value);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.secureStorageUnavailable),
        ),
      );
    }
  }

  Future<void> _onProviderChanged(
    String? val,
    SettingsRepository settings,
  ) async {
    if (val == null || val == settings.aiProvider) return;
    _apiKeyDebounce?.cancel();
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final pendingKey = _pendingApiKey;
    _pendingApiKey = null;
    if (pendingKey != null) {
      await _saveApiKey(pendingKey, settings);
    }
    try {
      await settings.switchProvider(val);
      if (!mounted) return;
      _apiKeyController.text = settings.aiApiKey;
      _baseUrlController.text = settings.aiBaseUrl;
      _customModelController.text = settings.aiModel;
      setState(() {
        _editingCustomModel = false;
        _connectionTestResult = null;
      });
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.secureStorageUnavailable),
        ),
      );
    }
  }

  void _onProtocolChanged(AiProtocol? val, SettingsRepository settings) {
    if (val == null || val == settings.aiProtocol) return;
    settings.setAiProtocol(val);
    setState(() => _connectionTestResult = null);
  }

  void _onModelChanged(String? val, SettingsRepository settings) {
    if (val == null) return;
    if (val == _customModelId) {
      setState(() => _editingCustomModel = true);
      return;
    }
    settings.setAiModel(val);
    _customModelController.text = val;
    setState(() {
      _editingCustomModel = false;
      _connectionTestResult = null;
    });
  }

  bool _isReasoningModel(AiProviderDef provider, String modelId) {
    // Preset metadata is authoritative: a channel can serve a reasoning model
    // whose id carries no `reasoner`/version marker (e.g. `deepseek-v4.1-flash`).
    for (final model in provider.presetModels) {
      if (model.id == modelId) return model.isReasoning;
    }
    // Arbitrary custom model ids fall back to a structural heuristic.
    final m = modelId.toLowerCase();
    return m.contains('reasoner') ||
        m.contains('o1') ||
        m.contains('o3') ||
        m.contains('3.7') ||
        m.contains('3.8') ||
        m.contains('2.5') ||
        m.contains('gemini-4') ||
        m.contains('gpt-5') ||
        m.contains('gpt-6');
  }

  String _effortLabel(String effort) {
    switch (effort) {
      case 'low':
        return context.l10n.effortLow;
      case 'high':
        return context.l10n.effortHigh;
      default:
        return context.l10n.effortMedium;
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();
    _apiKeySettings = settings;

    final provider = AiProviderCatalog.resolve(settings.aiProvider);
    final isKeyConfigured = settings.aiApiKey.trim().isNotEmpty;
    final supportsReasoning = _isReasoningModel(provider, settings.aiModel);
    final isPresetModel = provider.presetModels.any(
      (m) => m.id == settings.aiModel,
    );
    final showCustomModelField = _editingCustomModel || !isPresetModel;
    final modelLabel = showCustomModelField
        ? context.l10n.customModel
        : AiProviderCatalog.modelDisplayFor(provider.id, settings.aiModel);

    return SettingsPageScaffold(
      title: context.l10n.aiTutor,
      children: [
        _SummaryHeader(
          providerName: provider.name,
          modelName: AiProviderCatalog.modelDisplayFor(
            provider.id,
            settings.aiModel,
          ),
          isKeyConfigured: isKeyConfigured,
        ),
        const SizedBox(height: 24),

        // ── Connection ───────────────────────────────────────────────
        SettingsSection(
          title: context.l10n.aiConnection,
          footerText: context.l10n.aiConnectionDescription,
          child: SettingsCard(
            child: Column(
              children: [
                SettingsNavTile(
                  key: AppKeys.aiProviderDropdown,
                  leading: ProviderLogo(providerId: provider.id),
                  title: context.l10n.aiProviderLabel,
                  value: provider.name,
                  valueMaxWidth: 200,
                  onTap: () => _pickProvider(settings),
                ),
                if (provider.supportsMultipleProtocols) ...[
                  const SettingsDivider(),
                  SettingsNavTile(
                    key: AppKeys.aiProtocolDropdown,
                    leading: const SettingsIconBadge(
                      icon: Icons.settings_ethernet_rounded,
                      color: Color(0xFF5856D6),
                    ),
                    title: context.l10n.aiProtocolLabel,
                    value: settings.aiProtocol.shortName,
                    valueMaxWidth: 200,
                    onTap: () => _pickProtocol(settings, provider),
                  ),
                ],
                if (provider.usesCustomHost) ...[
                  const SettingsDivider(indent: 16),
                  _FieldRow(
                    label: context.l10n.customBaseUrl,
                    helper: provider.baseUrlHint,
                    child: TextField(
                      key: AppKeys.aiBaseUrlField,
                      controller: _baseUrlController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: _fieldDecoration(
                        theme,
                        hintText: provider.defaultBaseUrl.isNotEmpty
                            ? provider.defaultBaseUrl
                            : 'https://api.example.com',
                      ),
                      onChanged: (val) => settings.setAiBaseUrl(val),
                    ),
                  ),
                ],
                const SettingsDivider(indent: 16),
                _FieldRow(
                  label: context.l10n.apiKey,
                  child: TextField(
                    key: AppKeys.aiApiKeyField,
                    controller: _apiKeyController,
                    obscureText: _obscureApiKey,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: _fieldDecoration(
                      theme,
                      hintText: context.l10n.apiKeyHint,
                      suffixIcon: IconButton(
                        key: AppKeys.aiApiKeyVisibilityToggle,
                        icon: Icon(
                          _obscureApiKey
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        onPressed: () {
                          setState(() => _obscureApiKey = !_obscureApiKey);
                        },
                      ),
                    ),
                    onChanged: (val) => _scheduleApiKeySave(val, settings),
                    onEditingComplete: () => _flushApiKey(settings),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: _buildConnectionTest(theme, settings),
                ),
              ],
            ),
          ),
        ),

        // ── Model & Reasoning ────────────────────────────────────────
        SettingsSection(
          title: context.l10n.aiModelReasoning,
          footerText: supportsReasoning
              ? context.l10n.aiModelReasoningDescription
              : null,
          child: SettingsCard(
            child: Column(
              children: [
                SettingsNavTile(
                  key: AppKeys.aiModelDropdown,
                  leading: const SettingsIconBadge(
                    icon: Icons.auto_awesome_rounded,
                    color: Color(0xFFFF9500),
                  ),
                  title: context.l10n.aiModelLabel,
                  value: modelLabel,
                  valueMaxWidth: 220,
                  onTap: () => _pickModel(
                    settings,
                    provider,
                    showCustomModelField ? _customModelId : settings.aiModel,
                  ),
                ),
                if (showCustomModelField) ...[
                  const SettingsDivider(indent: 16),
                  _FieldRow(
                    label: context.l10n.customModel,
                    child: TextField(
                      key: AppKeys.aiCustomModelField,
                      controller: _customModelController,
                      autocorrect: false,
                      decoration: _fieldDecoration(
                        theme,
                        hintText: context.l10n.customModelHint,
                      ),
                      onChanged: (val) {
                        if (val.trim().isNotEmpty) {
                          settings.setAiModel(val.trim());
                        }
                      },
                    ),
                  ),
                ],
                if (supportsReasoning) ...[
                  const SettingsDivider(),
                  SettingsSwitchTile(
                    key: AppKeys.switchAiThinkingMode,
                    leading: const SettingsIconBadge(
                      icon: Icons.psychology_rounded,
                      color: Color(0xFF8B5CF6),
                    ),
                    title: context.l10n.reasoningThinkingMode,
                    value: settings.aiThinkingMode == 'enabled',
                    onChanged: (val) => settings.setAiThinkingMode(
                      val ? 'enabled' : 'disabled',
                    ),
                  ),
                  if (settings.aiThinkingMode == 'enabled') ...[
                    const SettingsDivider(),
                    _buildEffortRow(theme, settings),
                  ],
                ],
              ],
            ),
          ),
        ),

        // ── Tutor System Persona ─────────────────────────────────────
        SettingsSection(
          title: context.l10n.systemPersona,
          footerText: context.l10n.systemPersonaDescription,
          trailing: TextButton.icon(
            key: AppKeys.aiResetPromptButton,
            onPressed: () => _resetSystemPrompt(settings),
            icon: const Icon(Icons.restart_alt_rounded, size: 14),
            label: Text(
              context.l10n.reset,
              style: const TextStyle(fontSize: 12),
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
          ),
          child: SettingsCard(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: AppKeys.aiSystemPromptField,
              controller: _systemPromptController,
              minLines: 4,
              maxLines: 8,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
              decoration: _fieldDecoration(
                theme,
                hintText: context.l10n.systemPersonaHint,
              ),
              onChanged: (val) => settings.setAiSystemPrompt(val),
            ),
          ),
        ),

        // ── Context Inclusions ───────────────────────────────────────
        SettingsSection(
          title: context.l10n.tutorPromptContext,
          footerText: context.l10n.tutorPromptContextDescription,
          child: SettingsCard(
            child: Column(
              children: [
                SettingsSwitchTile(
                  key: AppKeys.switchAiIncludeStem,
                  leading: const SettingsIconBadge(
                    icon: Icons.help_outline_rounded,
                    color: Color(0xFF007AFF),
                  ),
                  title: context.l10n.questionStem,
                  value: settings.aiContextIncludeStem,
                  onChanged: (val) => settings.setAiContextIncludeStem(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchAiIncludeOptions,
                  leading: const SettingsIconBadge(
                    icon: Icons.format_list_bulleted_rounded,
                    color: Color(0xFF30B0C7),
                  ),
                  title: context.l10n.answerChoices,
                  value: settings.aiContextIncludeOptions,
                  onChanged: (val) => settings.setAiContextIncludeOptions(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchAiIncludeAnswer,
                  leading: const SettingsIconBadge(
                    icon: Icons.check_circle_outline_rounded,
                    color: Color(0xFF34C759),
                  ),
                  title: context.l10n.correctAnswerLabel,
                  value: settings.aiContextIncludeAnswer,
                  onChanged: (val) => settings.setAiContextIncludeAnswer(val),
                ),
                const SettingsDivider(),
                SettingsSwitchTile(
                  key: AppKeys.switchAiIncludeExplanation,
                  leading: const SettingsIconBadge(
                    icon: Icons.menu_book_rounded,
                    color: Color(0xFFAF52DE),
                  ),
                  title: context.l10n.officialExplanation,
                  value: settings.aiContextIncludeExplanation,
                  onChanged: (val) =>
                      settings.setAiContextIncludeExplanation(val),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Pickers ──────────────────────────────────────────────────────────────

  Future<void> _pickProvider(SettingsRepository settings) async {
    final picked = await _showOptionSheet<String>(
      title: context.l10n.aiProviderLabel,
      selected: settings.aiProvider,
      options: [
        for (final p in AiProviderCatalog.providers)
          _SheetOption(
            value: p.id,
            id: p.id,
            label: p.name,
            leading: ProviderLogo(providerId: p.id, size: 28),
          ),
      ],
    );
    if (!mounted) return;
    await _onProviderChanged(picked, settings);
  }

  Future<void> _pickProtocol(
    SettingsRepository settings,
    AiProviderDef provider,
  ) async {
    final picked = await _showOptionSheet<AiProtocol>(
      title: context.l10n.aiProtocolLabel,
      selected: settings.aiProtocol,
      options: [
        for (final proto in provider.supportedProtocols)
          _SheetOption(
            value: proto,
            id: proto.id,
            label: proto.display,
            subtitle: proto.endpointHint,
          ),
      ],
    );
    if (!mounted) return;
    _onProtocolChanged(picked, settings);
  }

  Future<void> _pickModel(
    SettingsRepository settings,
    AiProviderDef provider,
    String selected,
  ) async {
    final picked = await _showOptionSheet<String>(
      title: context.l10n.aiModelLabel,
      selected: selected,
      options: [
        for (final m in provider.presetModels)
          _SheetOption(value: m.id, id: m.id, label: m.display, subtitle: m.id),
        _SheetOption(
          value: _customModelId,
          id: _customModelId,
          label: context.l10n.customModel,
        ),
      ],
    );
    if (!mounted) return;
    _onModelChanged(picked, settings);
  }

  Future<T?> _showOptionSheet<T>({
    required String title,
    required T selected,
    required List<_SheetOption<T>> options,
  }) {
    final theme = Theme.of(context);
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: theme.colorScheme.surface,
      constraints: const BoxConstraints(maxWidth: 680),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.7;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    itemCount: options.length,
                    itemBuilder: (_, index) {
                      final option = options[index];
                      return _SheetOptionTile(
                        key: AppKeys.aiPickerOption(option.id),
                        label: option.label,
                        subtitle: option.subtitle,
                        leading: option.leading,
                        isSelected: option.value == selected,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(option.value),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Row builders ─────────────────────────────────────────────────────────

  Widget _buildEffortRow(ThemeData theme, SettingsRepository settings) {
    final current = _reasoningEfforts.contains(settings.aiReasoningEffort)
        ? settings.aiReasoningEffort
        : 'medium';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.effort,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                fontSize: 15,
              ),
            ),
          ),
          KeyedSubtree(
            key: AppKeys.aiReasoningEffortDropdown,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              segments: [
                for (final effort in _reasoningEfforts)
                  ButtonSegment(
                    value: effort,
                    label: Text(_effortLabel(effort)),
                  ),
              ],
              selected: {current},
              onSelectionChanged: (values) =>
                  settings.setAiReasoningEffort(values.first),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionTest(ThemeData theme, SettingsRepository settings) {
    final result = _connectionTestResult;
    final resultColor = result == null
        ? null
        : (result.success ? const Color(0xFF34C759) : theme.colorScheme.error);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          key: AppKeys.aiTestConnectionButton,
          onPressed: _isTestingConnection
              ? null
              : () => _testAiConnection(settings),
          icon: _isTestingConnection
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.speed_rounded, size: 18),
          label: Text(
            _isTestingConnection
                ? context.l10n.testingConnection
                : context.l10n.testAiGateway,
          ),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        if (result != null && resultColor != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: resultColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  result.success
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  size: 16,
                  color: resultColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    result.message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Filled input that stays distinguishable from the card in both themes:
  /// light cards are white, so the field takes the grouped-background grey;
  /// dark cards are `surface`, so the field steps up to `surfaceContainerHigh`.
  InputDecoration _fieldDecoration(
    ThemeData theme, {
    String? hintText,
    Widget? suffixIcon,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(10);
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
        fontSize: 14,
      ),
      isDense: true,
      filled: true,
      fillColor: isDark
          ? theme.colorScheme.surfaceContainerHigh
          : theme.colorScheme.surfaceContainer,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
      ),
      suffixIcon: suffixIcon,
    );
  }
}

/// Compact identity card: which provider and model the tutor uses, and
/// whether a key is stored for it.
class _SummaryHeader extends StatelessWidget {
  final String providerName;
  final String modelName;
  final bool isKeyConfigured;

  const _SummaryHeader({
    required this.providerName,
    required this.modelName,
    required this.isKeyConfigured,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return SettingsCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [primary, primary.withValues(alpha: 0.75)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  providerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  modelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SettingsStatusPill(
            label: isKeyConfigured ? context.l10n.ready : context.l10n.noKey,
            isPositive: isKeyConfigured,
          ),
        ],
      ),
    );
  }
}

/// A labelled text-input row inside a grouped settings card.
class _FieldRow extends StatelessWidget {
  final String label;
  final String? helper;
  final Widget child;

  const _FieldRow({required this.label, required this.child, this.helper});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final helperText = helper;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 8),
          child,
          if (helperText != null && helperText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              helperText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SheetOption<T> {
  final T value;
  final String id;
  final String label;
  final String? subtitle;
  final Widget? leading;

  const _SheetOption({
    required this.value,
    required this.id,
    required this.label,
    this.subtitle,
    this.leading,
  });
}

class _SheetOptionTile extends StatelessWidget {
  final String label;
  final String? subtitle;
  final Widget? leading;
  final bool isSelected;
  final VoidCallback onTap;

  const _SheetOptionTile({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.subtitle,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final subtitleText = subtitle;
    final leadingWidget = leading;

    return Semantics(
      selected: isSelected,
      child: Material(
        color: isSelected
            ? primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                if (leadingWidget != null) ...[
                  leadingWidget,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected
                              ? primary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (subtitleText != null &&
                          subtitleText.isNotEmpty &&
                          subtitleText != label) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitleText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 20,
                  child: isSelected
                      ? Icon(Icons.check_rounded, size: 20, color: primary)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
