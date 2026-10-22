import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../security/secrets_storage.dart';
import '../../domain/services/ai_provider_catalog.dart';
import '../models/ai_connection_profile.dart';

class SettingsRepository extends ChangeNotifier {
  // Preference keys
  static const String keyThemeMode = 'theme_mode';
  static const String keyLocale = 'locale';
  static const String keyAutoAdvance = 'auto_advance';
  static const String keyShowAnalysis = 'show_analysis';
  static const String keyShowPracticeProgress = 'show_practice_progress';
  static const String keySoundEffects = 'sound_effects';
  static const String keyHapticFeedback = 'haptic_feedback';
  static const String keyContinuousFeedback = 'continuous_feedback';
  static const String keyConfettiEffect = 'confetti_effect';
  static const String keyTestQuestionCount = 'test_question_count';

  static const String keyAiProvider = 'ai_provider';
  static const String keyAiModel = 'ai_model';
  static const String keyAiProtocol = 'ai_protocol';
  static const String keyAiApiKey = 'ai_api_key';
  static const String keyAiBaseUrl = 'ai_base_url';
  static const String keyAiProjectId = 'ai_project_id';
  static const String keyAiLocation = 'ai_location';
  static const String keyAiSystemPrompt = 'ai_system_prompt';
  static const String keyAiContextStem = 'ai_context_include_stem';
  static const String keyAiContextOptions = 'ai_context_include_options';
  static const String keyAiContextAnswer = 'ai_context_include_answer';
  static const String keyAiContextExplanation = 'ai_context_include_explanation';
  static const String keyAiThinkingMode = 'ai_thinking_mode';
  static const String keyAiReasoningEffort = 'ai_reasoning_effort';
  static const String keyAiConnectionProfiles = 'ai_connection_profiles';

  static const String defaultSystemPrompt =
      'You are a helpful study assistant. Please explain questions and answers in a concise and clear manner.';

  final SharedPreferences _prefs;

  SettingsRepository(this._prefs);

  static Future<SettingsRepository> create() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs);
    final secureKey = await SecretsStorage.readSecret(keyAiApiKey);
    if (secureKey != null && secureKey.isNotEmpty) {
      await prefs.setString(keyAiApiKey, secureKey);
    }
    return repo;
  }

  // Getters
  String get themeMode => _prefs.getString(keyThemeMode) ?? 'system';
  String get locale => _prefs.getString(keyLocale) ?? 'system';
  bool get autoAdvance => _prefs.getBool(keyAutoAdvance) ?? true;
  bool get showAnalysis => _prefs.getBool(keyShowAnalysis) ?? true;
  bool get showPracticeProgress => _prefs.getBool(keyShowPracticeProgress) ?? true;
  bool get soundEffects => _prefs.getBool(keySoundEffects) ?? true;
  bool get hapticFeedback => _prefs.getBool(keyHapticFeedback) ?? true;
  bool get continuousFeedback => _prefs.getBool(keyContinuousFeedback) ?? true;
  bool get confettiEffect => _prefs.getBool(keyConfettiEffect) ?? true;
  int get testQuestionCount => _prefs.getInt(keyTestQuestionCount) ?? 20;

  String get aiProvider => _prefs.getString(keyAiProvider) ?? 'estuary';

  AiProtocol get aiProtocol {
    final rawProto = _prefs.getString(keyAiProtocol);
    if (rawProto != null && rawProto.isNotEmpty) {
      return AiProtocol.fromId(rawProto);
    }
    return AiProviderCatalog.resolve(aiProvider).defaultProtocol;
  }

  String get aiModel => _prefs.getString(keyAiModel) ?? 'gemini-3.8-flash-tiered';
  String get aiApiKey => _prefs.getString(keyAiApiKey) ?? '';
  String get aiBaseUrl => _prefs.getString(keyAiBaseUrl) ?? '';
  String get aiProjectId => _prefs.getString(keyAiProjectId) ?? '';
  String get aiLocation => _prefs.getString(keyAiLocation) ?? '';
  String get aiSystemPrompt => _prefs.getString(keyAiSystemPrompt) ?? defaultSystemPrompt;
  bool get aiContextIncludeStem => _prefs.getBool(keyAiContextStem) ?? true;
  bool get aiContextIncludeOptions => _prefs.getBool(keyAiContextOptions) ?? true;
  bool get aiContextIncludeAnswer => _prefs.getBool(keyAiContextAnswer) ?? true;
  bool get aiContextIncludeExplanation => _prefs.getBool(keyAiContextExplanation) ?? true;
  String get aiThinkingMode => _prefs.getString(keyAiThinkingMode) ?? 'disabled';
  String get aiReasoningEffort => _prefs.getString(keyAiReasoningEffort) ?? '';

  Map<String, AiConnectionProfile> get aiConnectionProfiles {
    final jsonStr = _prefs.getString(keyAiConnectionProfiles) ?? '';
    return AiConnectionProfile.parseProfilesJson(jsonStr);
  }

  AiConnectionProfile getActiveAiProfile() {
    final profiles = aiConnectionProfiles;
    return profiles[aiProvider] ??
        AiConnectionProfile(
          apiKey: aiApiKey,
          baseUrl: aiBaseUrl,
          protocol: aiProtocol.id,
          selectedModel: aiModel,
          projectId: aiProjectId,
          location: aiLocation,
          thinkingMode: aiThinkingMode,
          reasoningEffort: aiReasoningEffort,
        );
  }

  // Setters
  Future<void> setThemeMode(String value) async {
    await _prefs.setString(keyThemeMode, value);
    notifyListeners();
  }

  Future<void> setLocale(String value) async {
    await _prefs.setString(keyLocale, value);
    notifyListeners();
  }

  Future<void> setAutoAdvance(bool value) async {
    await _prefs.setBool(keyAutoAdvance, value);
    notifyListeners();
  }

  Future<void> setShowAnalysis(bool value) async {
    await _prefs.setBool(keyShowAnalysis, value);
    notifyListeners();
  }

  Future<void> setShowPracticeProgress(bool value) async {
    await _prefs.setBool(keyShowPracticeProgress, value);
    notifyListeners();
  }

  Future<void> setSoundEffects(bool value) async {
    await _prefs.setBool(keySoundEffects, value);
    notifyListeners();
  }

  Future<void> setHapticFeedback(bool value) async {
    await _prefs.setBool(keyHapticFeedback, value);
    notifyListeners();
  }

  Future<void> setContinuousFeedback(bool value) async {
    await _prefs.setBool(keyContinuousFeedback, value);
    notifyListeners();
  }

  Future<void> setConfettiEffect(bool value) async {
    await _prefs.setBool(keyConfettiEffect, value);
    notifyListeners();
  }

  Future<void> setTestQuestionCount(int value) async {
    await _prefs.setInt(keyTestQuestionCount, value);
    notifyListeners();
  }

  Future<void> switchProvider(String newProvider) async {
    // 1. Save current provider's active profile
    await _saveCurrentProfile();

    final def = AiProviderCatalog.resolve(newProvider);
    final normalizedId = def.id;
    await _prefs.setString(keyAiProvider, normalizedId);

    // 2. Load the target provider's saved profile if available
    final profiles = aiConnectionProfiles;
    final savedProfile = profiles[normalizedId];

    if (savedProfile != null) {
      final apiKey = savedProfile.apiKey;
      final baseUrl = savedProfile.baseUrl.isNotEmpty ? savedProfile.baseUrl : def.defaultBaseUrl;
      final protoStr = savedProfile.protocol.isNotEmpty ? savedProfile.protocol : def.defaultProtocol.id;
      final model = savedProfile.selectedModel.isNotEmpty ? savedProfile.selectedModel : def.presetModels.first.id;

      await _prefs.setString(keyAiApiKey, apiKey);
      await SecretsStorage.writeSecret(keyAiApiKey, apiKey);
      await _prefs.setString(keyAiBaseUrl, baseUrl);
      await _prefs.setString(keyAiProtocol, protoStr);
      await _prefs.setString(keyAiModel, model);
      await _prefs.setString(keyAiProjectId, savedProfile.projectId);
      await _prefs.setString(keyAiLocation, savedProfile.location);
      await _prefs.setString(keyAiThinkingMode, savedProfile.thinkingMode);
      await _prefs.setString(keyAiReasoningEffort, savedProfile.reasoningEffort);
    } else {
      // First time selecting this provider: apply defaults
      await _prefs.setString(keyAiApiKey, '');
      await SecretsStorage.writeSecret(keyAiApiKey, '');
      await _prefs.setString(keyAiBaseUrl, def.defaultBaseUrl);
      await _prefs.setString(keyAiProtocol, def.defaultProtocol.id);
      await _prefs.setString(keyAiModel, def.presetModels.first.id);
      await _prefs.setString(keyAiThinkingMode, 'disabled');
      await _prefs.setString(keyAiReasoningEffort, '');
    }

    notifyListeners();
  }

  Future<void> setAiProvider(String value) async {
    await switchProvider(value);
  }

  Future<void> setAiModel(String value) async {
    await _prefs.setString(keyAiModel, value);
    await _saveCurrentProfile(selectedModel: value);
    notifyListeners();
  }

  Future<void> setAiProtocol(AiProtocol protocol) async {
    await _prefs.setString(keyAiProtocol, protocol.id);
    await _saveCurrentProfile(protocol: protocol.id);
    notifyListeners();
  }

  Future<void> setAiApiKey(String value) async {
    await _prefs.setString(keyAiApiKey, value);
    await SecretsStorage.writeSecret(keyAiApiKey, value);
    await _saveCurrentProfile(apiKey: value);
    notifyListeners();
  }

  Future<void> setAiBaseUrl(String value) async {
    await _prefs.setString(keyAiBaseUrl, value);
    await _saveCurrentProfile(baseUrl: value);
    notifyListeners();
  }

  Future<void> setAiProjectId(String value) async {
    await _prefs.setString(keyAiProjectId, value);
    await _saveCurrentProfile(projectId: value);
    notifyListeners();
  }

  Future<void> setAiLocation(String value) async {
    await _prefs.setString(keyAiLocation, value);
    await _saveCurrentProfile(location: value);
    notifyListeners();
  }

  Future<void> setAiSystemPrompt(String value) async {
    await _prefs.setString(keyAiSystemPrompt, value);
    notifyListeners();
  }

  Future<void> setAiContextIncludeStem(bool value) async {
    await _prefs.setBool(keyAiContextStem, value);
    notifyListeners();
  }

  Future<void> setAiContextIncludeOptions(bool value) async {
    await _prefs.setBool(keyAiContextOptions, value);
    notifyListeners();
  }

  Future<void> setAiContextIncludeAnswer(bool value) async {
    await _prefs.setBool(keyAiContextAnswer, value);
    notifyListeners();
  }

  Future<void> setAiContextIncludeExplanation(bool value) async {
    await _prefs.setBool(keyAiContextExplanation, value);
    notifyListeners();
  }

  Future<void> setAiThinkingMode(String value) async {
    await _prefs.setString(keyAiThinkingMode, value);
    await _saveCurrentProfile(thinkingMode: value);
    notifyListeners();
  }

  Future<void> setAiReasoningEffort(String value) async {
    await _prefs.setString(keyAiReasoningEffort, value);
    await _saveCurrentProfile(reasoningEffort: value);
    notifyListeners();
  }

  Future<void> _saveCurrentProfile({
    String? apiKey,
    String? baseUrl,
    String? protocol,
    String? selectedModel,
    String? projectId,
    String? location,
    String? thinkingMode,
    String? reasoningEffort,
  }) async {
    final current = getActiveAiProfile();
    final updated = current.copyWith(
      apiKey: apiKey,
      baseUrl: baseUrl,
      protocol: protocol,
      selectedModel: selectedModel,
      projectId: projectId,
      location: location,
      thinkingMode: thinkingMode,
      reasoningEffort: reasoningEffort,
    );
    final profiles = Map<String, AiConnectionProfile>.from(aiConnectionProfiles);
    profiles[aiProvider] = updated;
    await _prefs.setString(
      keyAiConnectionProfiles,
      AiConnectionProfile.encodeProfilesJson(profiles),
    );
  }
}
