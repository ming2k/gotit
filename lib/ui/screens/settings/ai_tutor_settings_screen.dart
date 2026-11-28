import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../l10n/l10n.dart';
import '../../../domain/services/ai_service.dart';
import 'components/settings_page_scaffold.dart';
import 'components/settings_widgets.dart';

/// Second-level settings screen: AI tutor gateway, model, persona, and prompt context.
class AiTutorSettingsScreen extends StatefulWidget {
  const AiTutorSettingsScreen({super.key});

  @override
  State<AiTutorSettingsScreen> createState() => _AiTutorSettingsScreenState();
}

class _AiTutorSettingsScreenState extends State<AiTutorSettingsScreen> {
  bool _obscureApiKey = true;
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
    if (val == null) return;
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
      setState(() => _connectionTestResult = null);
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
    if (val != null) {
      settings.setAiProtocol(val);
      setState(() => _connectionTestResult = null);
    }
  }

  void _onModelChanged(String? val, SettingsRepository settings) {
    if (val != null) {
      if (val == '__custom__') {
        setState(() {});
      } else {
        settings.setAiModel(val);
        _customModelController.text = val;
        setState(() => _connectionTestResult = null);
      }
    }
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
        m.contains('2.5');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();
    _apiKeySettings = settings;

    final currentProvider = AiProviderCatalog.resolve(settings.aiProvider);
    final availableModels = currentProvider.presetModels;
    final isKeyConfigured = settings.aiApiKey.trim().isNotEmpty;
    final supportsReasoning = _isReasoningModel(
      currentProvider,
      settings.aiModel,
    );
    final isModelInPresets = availableModels.any(
      (m) => m.id == settings.aiModel,
    );
    final selectedDropdownValue = isModelInPresets
        ? settings.aiModel
        : '__custom__';

    return SettingsPageScaffold(
      title: context.l10n.aiTutor,
      children: [
        _buildAiStatusBanner(theme, currentProvider, settings, isKeyConfigured),
        const SizedBox(height: 16),

        // ── Gateway & Model Selection ────────────────────────────────
        SettingsSection(
          title: context.l10n.gatewayModel,
          footerText: context.l10n.aiTutorDescription,
          child: SettingsCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFieldLabel(
                  theme,
                  Icons.hub_rounded,
                  context.l10n.providerGateway,
                ),
                const SizedBox(height: 8),
                KeyedSubtree(
                  key: AppKeys.aiProviderDropdown,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('provider_${currentProvider.id}'),
                    isExpanded: true,
                    initialValue: currentProvider.id,
                    decoration: _inputDecoration(theme),
                    items: AiProviderCatalog.providers.map((p) {
                      return DropdownMenuItem(value: p.id, child: Text(p.name));
                    }).toList(),
                    onChanged: (val) => _onProviderChanged(val, settings),
                  ),
                ),
                const SizedBox(height: 16),

                // Protocol selector if provider supports multiple protocols
                if (currentProvider.supportsMultipleProtocols) ...[
                  _buildFieldLabel(
                    theme,
                    Icons.settings_ethernet_rounded,
                    context.l10n.wireProtocol,
                  ),
                  const SizedBox(height: 8),
                  KeyedSubtree(
                    key: AppKeys.aiProtocolDropdown,
                    child: DropdownButtonFormField<AiProtocol>(
                      key: ValueKey(
                        'proto_${currentProvider.id}_${settings.aiProtocol.id}',
                      ),
                      isExpanded: true,
                      initialValue: settings.aiProtocol,
                      decoration: _inputDecoration(theme),
                      items: currentProvider.supportedProtocols.map((proto) {
                        return DropdownMenuItem(
                          value: proto,
                          child: Text(proto.display),
                        );
                      }).toList(),
                      onChanged: (val) => _onProtocolChanged(val, settings),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    settings.aiProtocol.endpointHint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                _buildFieldLabel(
                  theme,
                  Icons.auto_awesome_rounded,
                  context.l10n.modelSelection,
                ),
                const SizedBox(height: 8),
                KeyedSubtree(
                  key: AppKeys.aiModelDropdown,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(
                      'model_${currentProvider.id}_$selectedDropdownValue',
                    ),
                    isExpanded: true,
                    initialValue: selectedDropdownValue,
                    decoration: _inputDecoration(theme),
                    items: [
                      ...availableModels.map((m) {
                        return DropdownMenuItem(
                          value: m.id,
                          child: Text(m.display),
                        );
                      }),
                      DropdownMenuItem(
                        value: '__custom__',
                        child: Text(context.l10n.customModel),
                      ),
                    ],
                    onChanged: (val) => _onModelChanged(val, settings),
                  ),
                ),
                if (selectedDropdownValue == '__custom__') ...[
                  const SizedBox(height: 10),
                  TextField(
                    key: AppKeys.aiCustomModelField,
                    controller: _customModelController,
                    decoration: _inputDecoration(
                      theme,
                      hintText: context.l10n.customModelHint,
                    ),
                    onChanged: (val) {
                      if (val.trim().isNotEmpty) {
                        settings.setAiModel(val.trim());
                      }
                    },
                  ),
                ],
                const SizedBox(height: 16),

                // Thinking / Reasoning Mode
                if (supportsReasoning) ...[
                  _buildReasoningControls(theme, settings),
                  const SizedBox(height: 16),
                ],

                // Custom Gateway Base URL
                if (currentProvider.usesCustomHost) ...[
                  _buildFieldLabel(
                    theme,
                    Icons.link_rounded,
                    context.l10n.customBaseUrl,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: AppKeys.aiBaseUrlField,
                    controller: _baseUrlController,
                    decoration: _inputDecoration(
                      theme,
                      hintText: currentProvider.defaultBaseUrl.isNotEmpty
                          ? currentProvider.defaultBaseUrl
                          : 'https://api.example.com',
                    ),
                    onChanged: (val) => settings.setAiBaseUrl(val),
                  ),
                  if (currentProvider.baseUrlHint.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      currentProvider.baseUrlHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],

                // API Key
                _buildFieldLabel(theme, Icons.key_rounded, context.l10n.apiKey),
                const SizedBox(height: 8),
                TextField(
                  key: AppKeys.aiApiKeyField,
                  controller: _apiKeyController,
                  obscureText: _obscureApiKey,
                  decoration: _inputDecoration(
                    theme,
                    hintText: context.l10n.apiKeyHint,
                    suffixIcon: IconButton(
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
                  onChanged: (val) {
                    _scheduleApiKeySave(val, settings);
                  },
                  onEditingComplete: () {
                    _apiKeyDebounce?.cancel();
                    final pending = _pendingApiKey;
                    _pendingApiKey = null;
                    if (pending != null) {
                      unawaited(_saveApiKey(pending, settings));
                    }
                  },
                ),
                const SizedBox(height: 16),

                // Connection Test Action
                _buildConnectionTestButton(theme, settings),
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
            padding: const EdgeInsets.all(16),
            child: TextField(
              key: AppKeys.aiSystemPromptField,
              controller: _systemPromptController,
              minLines: 3,
              maxLines: 5,
              decoration: _inputDecoration(
                theme,
                hintText: context.l10n.systemPersonaHint,
              ),
              onChanged: (val) => settings.setAiSystemPrompt(val),
            ),
          ),
        ),

        // ── Context Inclusions (Clean Single-Line Switches) ──────────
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

  Widget _buildAiStatusBanner(
    ThemeData theme,
    AiProviderDef provider,
    SettingsRepository settings,
    bool isKeyConfigured,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.22),
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: theme.colorScheme.primary,
              size: 19,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.name,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  '${settings.aiModel} • ${settings.aiProtocol.id.toUpperCase()}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: isKeyConfigured
                  ? const Color(0xFF34C759).withValues(alpha: 0.14)
                  : const Color(0xFFFF9500).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isKeyConfigured
                    ? const Color(0xFF34C759).withValues(alpha: 0.45)
                    : const Color(0xFFFF9500).withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isKeyConfigured
                      ? Icons.check_circle_rounded
                      : Icons.info_rounded,
                  size: 13,
                  color: isKeyConfigured
                      ? const Color(0xFF34C759)
                      : const Color(0xFFFF9500),
                ),
                const SizedBox(width: 4),
                Text(
                  isKeyConfigured ? context.l10n.ready : context.l10n.noKey,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isKeyConfigured
                        ? const Color(0xFF34C759)
                        : const Color(0xFFFF9500),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReasoningControls(ThemeData theme, SettingsRepository settings) {
    final isThinkingEnabled = settings.aiThinkingMode == 'enabled';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () {
              settings.setAiThinkingMode(
                isThinkingEnabled ? 'disabled' : 'enabled',
              );
            },
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const SettingsIconBadge(
                    icon: Icons.psychology_rounded,
                    color: Color(0xFF8B5CF6),
                    size: 30,
                    iconSize: 17,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.l10n.reasoningThinkingMode,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  Transform.scale(
                    scale: 0.9,
                    child: Switch(
                      value: isThinkingEnabled,
                      onChanged: (val) {
                        settings.setAiThinkingMode(
                          val ? 'enabled' : 'disabled',
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isThinkingEnabled) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(
                children: [
                  Text(
                    context.l10n.effort,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                  ...['low', 'medium', 'high'].map((effort) {
                    final isSelected =
                        (settings.aiReasoningEffort.isEmpty &&
                            effort == 'medium') ||
                        settings.aiReasoningEffort == effort;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          effort.toUpperCase(),
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: isSelected,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            settings.setAiReasoningEffort(effort),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConnectionTestButton(
    ThemeData theme,
    SettingsRepository settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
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
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        if (_connectionTestResult != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _connectionTestResult!.success
                  ? const Color(0xFF34C759).withValues(alpha: 0.12)
                  : const Color(0xFFFF3B30).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _connectionTestResult!.success
                    ? const Color(0xFF34C759).withValues(alpha: 0.4)
                    : const Color(0xFFFF3B30).withValues(alpha: 0.4),
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _connectionTestResult!.success
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  size: 16,
                  color: _connectionTestResult!.success
                      ? const Color(0xFF34C759)
                      : const Color(0xFFFF3B30),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _connectionTestResult!.message,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: _connectionTestResult!.success
                          ? const Color(0xFF248A3D)
                          : const Color(0xFFD32F2F),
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

  Widget _buildFieldLabel(ThemeData theme, IconData icon, String label) {
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(
    ThemeData theme, {
    String? hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
        fontSize: 13.5,
      ),
      filled: true,
      fillColor: theme.colorScheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: theme.colorScheme.primary, width: 1.5),
      ),
      suffixIcon: suffixIcon,
    );
  }
}
