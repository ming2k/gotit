import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_connection_profile.dart';
import '../models/haptic_mode.dart';
import '../security/secret_store.dart';
import '../../domain/services/ai_provider_catalog.dart';

class SettingsRepository extends ChangeNotifier {
  // Preference keys
  static const String keyThemeMode = 'theme_mode';
  static const String keyLocale = 'locale';
  static const String keyAutoAdvance = 'auto_advance';
  static const String keyShowAnalysis = 'show_analysis';
  static const String keyShowPracticeProgress = 'show_practice_progress';
  static const String keySoundEffects = 'sound_effects';
  static const String keyHapticMode = 'haptic_mode';
  static const String keyContinuousFeedback = 'continuous_feedback';
  static const String keyConfettiEffect = 'confetti_effect';
  static const String keyTestQuestionCount = 'test_question_count';

  static const String keyAiProvider = 'ai_provider';
  static const String keyAiModel = 'ai_model';
  static const String keyAiProtocol = 'ai_protocol';
  static const String keyAiBaseUrl = 'ai_base_url';
  static const String keyAiProjectId = 'ai_project_id';
  static const String keyAiLocation = 'ai_location';
  static const String keyAiSystemPrompt = 'ai_system_prompt';
  static const String keyAiContextStem = 'ai_context_include_stem';
  static const String keyAiContextOptions = 'ai_context_include_options';
  static const String keyAiContextAnswer = 'ai_context_include_answer';
  static const String keyAiContextExplanation =
      'ai_context_include_explanation';
  static const String keyAiReasoning = 'ai_reasoning';
  static const String keyAiConnectionProfiles = 'ai_connection_profiles_v2';

  static const String _legacyKeyAiApiKey = 'ai_api_key';
  static const String _legacyKeyAiConnectionProfiles = 'ai_connection_profiles';
  static const String _legacyKeyAiThinkingMode = 'ai_thinking_mode';
  static const String _legacyKeyAiReasoningEffort = 'ai_reasoning_effort';

  static const String defaultSystemPrompt =
      'You are a helpful study assistant. Please explain questions and answers in a concise and clear manner.';

  final SharedPreferences _prefs;
  final SecretStore _secretStore;

  /// In-memory cache of the active provider's key, loaded from [SecretStore].
  String _aiApiKey = '';

  SettingsRepository(this._prefs, this._secretStore);

  /// Builds the repository and performs the one-time clean break from the
  /// pre-production plaintext credential format.
  ///
  /// Legacy keys are deleted, never migrated. A secure-storage failure
  /// propagates so the application can show a retryable startup error instead
  /// of silently operating without credentials.
  static Future<SettingsRepository> create({
    SecretStore? secretStore,
    SharedPreferences? prefs,
  }) async {
    final resolvedPrefs = prefs ?? await SharedPreferences.getInstance();
    if (resolvedPrefs.containsKey(_legacyKeyAiApiKey)) {
      await resolvedPrefs.remove(_legacyKeyAiApiKey);
    }
    if (resolvedPrefs.containsKey(_legacyKeyAiConnectionProfiles)) {
      await resolvedPrefs.remove(_legacyKeyAiConnectionProfiles);
    }
    await _migrateReasoning(resolvedPrefs);

    final repo = SettingsRepository(
      resolvedPrefs,
      secretStore ?? const FlutterSecureSecretStore(),
    );
    repo._aiApiKey =
        await repo._secretStore.read(secretKeyFor(repo.aiProvider)) ?? '';
    return repo;
  }

  /// Folds the retired thinking-mode switch and effort keys into
  /// [keyAiReasoning]. Saved provider profiles migrate lazily in
  /// [AiConnectionProfile.fromMap] and are rewritten on the next save.
  static Future<void> _migrateReasoning(SharedPreferences prefs) async {
    final hasLegacy =
        prefs.containsKey(_legacyKeyAiThinkingMode) ||
        prefs.containsKey(_legacyKeyAiReasoningEffort);
    if (!hasLegacy) return;
    if (!prefs.containsKey(keyAiReasoning)) {
      await prefs.setString(
        keyAiReasoning,
        AiConnectionProfile.legacyReasoning(
          prefs.getString(_legacyKeyAiThinkingMode),
          prefs.getString(_legacyKeyAiReasoningEffort),
        ),
      );
    }
    await prefs.remove(_legacyKeyAiThinkingMode);
    await prefs.remove(_legacyKeyAiReasoningEffort);
  }

  static String secretKeyFor(String providerId) => 'ai.api_key.$providerId';

  // Getters
  String get themeMode => _prefs.getString(keyThemeMode) ?? 'system';
  String get locale => _prefs.getString(keyLocale) ?? 'system';
  bool get autoAdvance => _prefs.getBool(keyAutoAdvance) ?? true;
  bool get showAnalysis => _prefs.getBool(keyShowAnalysis) ?? true;
  bool get showPracticeProgress =>
      _prefs.getBool(keyShowPracticeProgress) ?? true;
  bool get soundEffects => _prefs.getBool(keySoundEffects) ?? true;
  HapticMode get hapticMode =>
      HapticMode.values.asNameMap()[_prefs.getString(keyHapticMode)] ??
      HapticMode.standard;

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

  String get aiModel =>
      _prefs.getString(keyAiModel) ?? 'gemini-3.8-flash-tiered';
  String get aiApiKey => _aiApiKey;
  String get aiBaseUrl => _prefs.getString(keyAiBaseUrl) ?? '';
  String get aiProjectId => _prefs.getString(keyAiProjectId) ?? '';
  String get aiLocation => _prefs.getString(keyAiLocation) ?? '';
  String get aiSystemPrompt =>
      _prefs.getString(keyAiSystemPrompt) ?? defaultSystemPrompt;
  bool get aiContextIncludeStem => _prefs.getBool(keyAiContextStem) ?? true;
  bool get aiContextIncludeOptions =>
      _prefs.getBool(keyAiContextOptions) ?? true;
  bool get aiContextIncludeAnswer => _prefs.getBool(keyAiContextAnswer) ?? true;
  bool get aiContextIncludeExplanation =>
      _prefs.getBool(keyAiContextExplanation) ?? true;
  AiReasoning get aiReasoning =>
      AiReasoning.fromId(_prefs.getString(keyAiReasoning));

  Map<String, AiConnectionProfile> get aiConnectionProfiles {
    final jsonStr = _prefs.getString(keyAiConnectionProfiles) ?? '';
    return AiConnectionProfile.parseProfilesJson(jsonStr);
  }

  AiConnectionProfile getActiveAiProfile() {
    final profiles = aiConnectionProfiles;
    return profiles[aiProvider] ??
        AiConnectionProfile(
          baseUrl: aiBaseUrl,
          protocol: aiProtocol.id,
          selectedModel: aiModel,
          projectId: aiProjectId,
          location: aiLocation,
          reasoning: aiReasoning.id,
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

  Future<void> setHapticMode(HapticMode value) async {
    await _prefs.setString(keyHapticMode, value.name);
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
    final def = AiProviderCatalog.resolve(newProvider);
    final normalizedId = def.id;

    // Load the target credential before mutating the active provider so a
    // secure-storage failure leaves the current configuration intact.
    final targetKey = await _secretStore.read(secretKeyFor(normalizedId)) ?? '';

    // Persist the current provider's non-secret connection metadata.
    await _saveCurrentProfile();

    final profiles = aiConnectionProfiles;
    final savedProfile = profiles[normalizedId];

    final baseUrl = savedProfile?.baseUrl.isNotEmpty == true
        ? savedProfile!.baseUrl
        : def.defaultBaseUrl;
    final protocol = savedProfile?.protocol.isNotEmpty == true
        ? savedProfile!.protocol
        : def.defaultProtocol.id;
    final model = savedProfile?.selectedModel.isNotEmpty == true
        ? savedProfile!.selectedModel
        : def.presetModels.first.id;

    await _prefs.setString(keyAiProvider, normalizedId);
    await _prefs.setString(keyAiBaseUrl, baseUrl);
    await _prefs.setString(keyAiProtocol, protocol);
    await _prefs.setString(keyAiModel, model);
    await _prefs.setString(keyAiProjectId, savedProfile?.projectId ?? '');
    await _prefs.setString(keyAiLocation, savedProfile?.location ?? '');
    await _prefs.setString(keyAiReasoning, savedProfile?.reasoning ?? 'auto');

    _aiApiKey = targetKey;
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
    final secretKey = secretKeyFor(aiProvider);
    if (value.isEmpty) {
      await _secretStore.delete(secretKey);
    } else {
      await _secretStore.write(secretKey, value);
    }
    _aiApiKey = value;
    await _saveCurrentProfile();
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

  Future<void> setAiReasoning(AiReasoning value) async {
    await _prefs.setString(keyAiReasoning, value.id);
    await _saveCurrentProfile(reasoning: value.id);
    notifyListeners();
  }

  Future<void> _saveCurrentProfile({
    String? baseUrl,
    String? protocol,
    String? selectedModel,
    String? projectId,
    String? location,
    String? reasoning,
  }) async {
    final current = getActiveAiProfile();
    final updated = current.copyWith(
      baseUrl: baseUrl,
      protocol: protocol,
      selectedModel: selectedModel,
      projectId: projectId,
      location: location,
      reasoning: reasoning,
    );
    final profiles = Map<String, AiConnectionProfile>.from(
      aiConnectionProfiles,
    );
    profiles[aiProvider] = updated;
    await _prefs.setString(
      keyAiConnectionProfiles,
      AiConnectionProfile.encodeProfilesJson(profiles),
    );
  }
}
