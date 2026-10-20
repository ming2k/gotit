enum AiProtocol { gemini, openai }

class AiModelDef {
  final String id;
  final String display;

  const AiModelDef({required this.id, required this.display});
}

class AiSchemeDef {
  final String id;
  final String display;
  final List<AiModelDef> models;
  final AiProtocol protocol;
  final bool usesCustomHost;
  final String baseUrlHint;

  const AiSchemeDef({
    required this.id,
    required this.display,
    required this.models,
    required this.protocol,
    this.usesCustomHost = false,
    this.baseUrlHint = '',
  });
}

class AiProviderCatalog {
  AiProviderCatalog._();

  static const List<AiSchemeDef> schemes = [
    AiSchemeDef(
      id: 'estuary',
      display: 'Estuary (Google Gemini)',
      models: [
        AiModelDef(id: 'gemini-3.8-flash-tiered', display: 'Gemini 3.8 Flash (Tiered)'),
        AiModelDef(id: 'gemini-3.8-flash', display: 'Gemini 3.8 Flash'),
        AiModelDef(id: 'gemini-3.7-flash-tiered', display: 'Gemini 3.7 Flash (Tiered)'),
        AiModelDef(id: 'gemini-3.7-flash', display: 'Gemini 3.7 Flash'),
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
        AiModelDef(id: 'gemini-2.5-pro', display: 'Gemini 2.5 Pro'),
        AiModelDef(id: 'gemini-2.0-flash', display: 'Gemini 2.0 Flash'),
      ],
      protocol: AiProtocol.gemini,
      usesCustomHost: true,
      baseUrlHint: 'Estuary gateway via native Google Gemini protocol. '
          'Requests are sent to {Base URL}/v1beta/models/...:streamGenerateContent',
    ),
    AiSchemeDef(
      id: 'estuary-completion',
      display: 'Estuary (Chat Completions)',
      models: [
        AiModelDef(id: 'gemini-3.8-flash-tiered', display: 'Gemini 3.8 Flash (Tiered)'),
        AiModelDef(id: 'gemini-3.8-flash', display: 'Gemini 3.8 Flash'),
        AiModelDef(id: 'gemini-3.7-flash-tiered', display: 'Gemini 3.7 Flash (Tiered)'),
        AiModelDef(id: 'gemini-3.7-flash', display: 'Gemini 3.7 Flash'),
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
        AiModelDef(id: 'gemini-2.5-pro', display: 'Gemini 2.5 Pro'),
        AiModelDef(id: 'gemini-2.0-flash', display: 'Gemini 2.0 Flash'),
      ],
      protocol: AiProtocol.openai,
      usesCustomHost: true,
      baseUrlHint: 'Estuary gateway via OpenAI Chat Completions protocol. '
          'Requests are sent to {Base URL}/v1/chat/completions',
    ),
    AiSchemeDef(
      id: 'google-gemini',
      display: 'Google Gemini (Official)',
      models: [
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
        AiModelDef(id: 'gemini-2.5-pro', display: 'Gemini 2.5 Pro'),
        AiModelDef(id: 'gemini-3.7-flash', display: 'Gemini 3.7 Flash'),
        AiModelDef(id: 'gemini-2.0-flash', display: 'Gemini 2.0 Flash'),
      ],
      protocol: AiProtocol.gemini,
      usesCustomHost: false,
    ),
    AiSchemeDef(
      id: 'openai-completion',
      display: 'OpenAI (Official)',
      models: [
        AiModelDef(id: 'gpt-4o', display: 'GPT-4o'),
        AiModelDef(id: 'gpt-4o-mini', display: 'GPT-4o mini'),
        AiModelDef(id: 'o1', display: 'o1'),
        AiModelDef(id: 'o3-mini', display: 'o3-mini'),
      ],
      protocol: AiProtocol.openai,
      usesCustomHost: false,
    ),
    AiSchemeDef(
      id: 'custom-completion',
      display: 'Custom (Chat Completions)',
      models: [
        AiModelDef(id: 'gpt-4o', display: 'GPT-4o'),
        AiModelDef(id: 'deepseek-chat', display: 'DeepSeek Chat'),
        AiModelDef(id: 'deepseek-reasoner', display: 'DeepSeek Reasoner'),
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
      ],
      protocol: AiProtocol.openai,
      usesCustomHost: true,
      baseUrlHint: 'Custom OpenAI-compatible gateway. '
          'Requests are sent to {Base URL}/v1/chat/completions',
    ),
  ];

  static String get defaultProviderId => schemes.first.id;
  static String get defaultModelId => schemes.first.models.first.id;

  static AiSchemeDef resolve(String? schemeId) {
    if (schemeId == null || schemeId.isEmpty) return schemes.first;
    for (final s in schemes) {
      if (s.id == schemeId) return s;
    }
    // Backward compatibility aliases
    if (schemeId == 'openai') return resolve('openai-completion');
    if (schemeId == 'custom-openai') return resolve('custom-completion');
    return schemes.first;
  }

  static List<AiModelDef> modelsFor(String schemeId) =>
      resolve(schemeId).models;

  static String defaultModelFor(String schemeId) =>
      modelsFor(schemeId).first.id;

  static String displayFor(String schemeId) => resolve(schemeId).display;

  static String modelDisplayFor(String schemeId, String modelId) {
    final models = modelsFor(schemeId);
    for (final m in models) {
      if (m.id == modelId) return m.display;
    }
    return modelId;
  }
}
