import 'dart:convert';
import '../../data/models/chat_message.dart';

enum AiProtocol {
  gemini(
    id: 'gemini',
    display: 'Google Gemini (Native SSE)',
    endpointHint:
        'Native Google Gemini protocol. Requests: {Base URL}/v1beta/models/...:streamGenerateContent',
  ),
  responses(
    id: 'responses',
    display: 'OpenAI (Responses API)',
    endpointHint:
        'Modern OpenAI Responses API protocol. Requests: {Base URL}/v1/responses',
  ),
  openai(
    id: 'openai',
    display: 'OpenAI (Chat Completions)',
    endpointHint:
        'OpenAI Chat Completions protocol. Requests: {Base URL}/v1/chat/completions',
  );

  final String id;
  final String display;
  final String endpointHint;

  const AiProtocol({
    required this.id,
    required this.display,
    required this.endpointHint,
  });

  static AiProtocol fromId(String? id) {
    if (id == 'responses') return AiProtocol.responses;
    if (id == 'openai') return AiProtocol.openai;
    return AiProtocol.gemini;
  }

  String buildStreamEndpoint({
    required String baseUrl,
    required String model,
  }) {
    switch (this) {
      case AiProtocol.gemini:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://generativelanguage.googleapis.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1beta')) {
          return '$cleanHost/models/$model:streamGenerateContent?alt=sse';
        }
        return '$cleanHost/v1beta/models/$model:streamGenerateContent?alt=sse';

      case AiProtocol.responses:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/responses';
        }
        return '$cleanHost/v1/responses';

      case AiProtocol.openai:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/chat/completions';
        }
        return '$cleanHost/v1/chat/completions';
    }
  }

  String buildTestEndpoint({
    required String baseUrl,
    required String model,
  }) {
    switch (this) {
      case AiProtocol.gemini:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://generativelanguage.googleapis.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1beta')) {
          return '$cleanHost/models/$model:generateContent';
        }
        return '$cleanHost/v1beta/models/$model:generateContent';

      case AiProtocol.responses:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/responses';
        }
        return '$cleanHost/v1/responses';

      case AiProtocol.openai:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/') ? host.substring(0, host.length - 1) : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/chat/completions';
        }
        return '$cleanHost/v1/chat/completions';
    }
  }

  Map<String, String> buildHeaders(String apiKey) {
    if (this == AiProtocol.gemini) {
      return {
        'x-goog-api-key': apiKey,
        'Content-Type': 'application/json',
      };
    } else {
      return {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      };
    }
  }

  String buildStreamRequestBody({
    required String model,
    required String systemPrompt,
    required String context,
    required List<ChatMessage> history,
    String? thinkingMode,
    String? reasoningEffort,
  }) {
    switch (this) {
      case AiProtocol.gemini:
        final firstUserPrompt = context.isNotEmpty
            ? 'System Instructions:\n$systemPrompt\n\nStudy Context:\n$context'
            : systemPrompt;
        final contents = <Map<String, dynamic>>[];

        if (history.isEmpty) {
          contents.add({
            'role': 'user',
            'parts': [
              {'text': firstUserPrompt}
            ],
          });
        } else {
          bool isFirst = true;
          for (final m in history) {
            final role = m.isUser ? 'user' : 'model';
            final text = isFirst && m.isUser
                ? '$firstUserPrompt\n\nQuestion:\n${m.text}'
                : m.text;
            contents.add({
              'role': role,
              'parts': [
                {'text': text}
              ],
            });
            isFirst = false;
          }
        }

        final map = <String, dynamic>{'contents': contents};
        if (thinkingMode == 'enabled') {
          map['generationConfig'] = {
            'thinkingConfig': {'thinkingBudget': 2048}
          };
        }
        return jsonEncode(map);

      case AiProtocol.responses:
        final instructions = context.isNotEmpty
            ? 'System Instructions:\n$systemPrompt\n\nStudy Context:\n$context'
            : systemPrompt;
        final input = <Map<String, dynamic>>[];

        if (history.isEmpty) {
          input.add({
            'role': 'user',
            'content': 'Please assist me with this question.',
          });
        } else {
          for (final m in history) {
            input.add({
              'role': m.isUser ? 'user' : 'assistant',
              'content': m.text,
            });
          }
        }

        final requestPayload = <String, dynamic>{
          'model': model,
          'instructions': instructions,
          'input': input,
          'stream': true,
        };

        final isReasoningModel = model.toLowerCase().contains('reasoner') ||
            model.toLowerCase().contains('o1') ||
            model.toLowerCase().contains('o3');

        if (isReasoningModel || thinkingMode == 'enabled') {
          final effort = (reasoningEffort != null && reasoningEffort.isNotEmpty)
              ? reasoningEffort
              : 'medium';
          requestPayload['reasoning'] = {'effort': effort};
        }

        return jsonEncode(requestPayload);

      case AiProtocol.openai:
        final systemContent = context.isNotEmpty
            ? '$systemPrompt\n\nStudy Context:\n$context'
            : systemPrompt;
        final messages = <Map<String, String>>[
          {
            'role': 'system',
            'content': systemContent,
          },
        ];

        for (final m in history) {
          messages.add({
            'role': m.isUser ? 'user' : 'assistant',
            'content': m.text,
          });
        }

        final requestPayload = <String, dynamic>{
          'model': model,
          'stream': true,
          'messages': messages,
        };

        if (reasoningEffort != null && reasoningEffort.isNotEmpty) {
          requestPayload['reasoning_effort'] = reasoningEffort;
        }

        return jsonEncode(requestPayload);
    }
  }

  String buildTestRequestBody(String model) {
    switch (this) {
      case AiProtocol.gemini:
        return jsonEncode({
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': 'Ping! Reply with "OK"'}
              ]
            }
          ],
          'generationConfig': {'maxOutputTokens': 10}
        });

      case AiProtocol.responses:
        return jsonEncode({
          'model': model,
          'input': 'Ping! Reply with "OK"',
          'max_output_tokens': 128,
          'stream': false,
        });

      case AiProtocol.openai:
        return jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': 'Ping! Reply with "OK"'}
          ],
          'max_tokens': 10,
          'stream': false,
        });
    }
  }

  List<String> parseSseDataChunk(String dataContent) {
    switch (this) {
      case AiProtocol.gemini:
        try {
          final decoded = jsonDecode(dataContent) as Map<String, dynamic>;
          final candidates = decoded['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final first = candidates.first as Map<String, dynamic>;
            final content = first['content'] as Map<String, dynamic>?;
            final parts = content?['parts'] as List?;
            if (parts != null) {
              final results = <String>[];
              for (final p in parts) {
                final text = (p as Map<String, dynamic>)['text'] as String?;
                if (text != null && text.isNotEmpty) {
                  results.add(text);
                }
              }
              return results;
            }
          }
        } catch (_) {}
        return const [];

      case AiProtocol.responses:
        try {
          final decoded = jsonDecode(dataContent) as Map<String, dynamic>;
          final type = decoded['type'] as String?;

          // Standard streaming events: response.output_text.delta, response.text.delta, response.reasoning_text.delta
          if (type == 'response.output_text.delta' ||
              type == 'response.text.delta' ||
              type == 'response.reasoning_text.delta') {
            final delta = decoded['delta'];
            if (delta is String && delta.isNotEmpty) {
              return [delta];
            } else if (delta is Map && delta['text'] is String) {
              final text = delta['text'] as String;
              if (text.isNotEmpty) return [text];
            }
          }

          // Structured content part delta: response.content_part.delta
          if (type == 'response.content_part.delta') {
            final delta = decoded['delta'];
            if (delta is Map) {
              final text = delta['text'] as String?;
              if (text != null && text.isNotEmpty) return [text];
            } else if (delta is String && delta.isNotEmpty) {
              return [delta];
            }
          }

          // Direct delta string / map
          if (decoded['delta'] != null) {
            final delta = decoded['delta'];
            if (delta is String && delta.isNotEmpty) return [delta];
            if (delta is Map && delta['text'] is String) {
              final text = delta['text'] as String;
              if (text.isNotEmpty) return [text];
            }
          }

          // Direct text field
          final text = decoded['text'];
          if (text is String && text.isNotEmpty) {
            return [text];
          }
        } catch (_) {}
        return const [];

      case AiProtocol.openai:
        try {
          final decoded = jsonDecode(dataContent) as Map<String, dynamic>;
          final choices = decoded['choices'] as List?;
          if (choices != null && choices.isNotEmpty) {
            final first = choices.first as Map<String, dynamic>;
            final delta = first['delta'] as Map<String, dynamic>?;
            final content = delta?['content'] as String?;
            if (content != null && content.isNotEmpty) {
              return [content];
            }
          }
        } catch (_) {}
        return const [];
    }
  }
}

class AiModelDef {
  final String id;
  final String display;
  final bool isReasoning;

  const AiModelDef({
    required this.id,
    required this.display,
    this.isReasoning = false,
  });
}

class AiProviderDef {
  final String id;
  final String name;
  final List<AiProtocol> supportedProtocols;
  final AiProtocol defaultProtocol;
  final List<AiModelDef> presetModels;
  final bool usesCustomHost;
  final String defaultBaseUrl;
  final String baseUrlHint;

  const AiProviderDef({
    required this.id,
    required this.name,
    required this.supportedProtocols,
    required this.defaultProtocol,
    required this.presetModels,
    this.usesCustomHost = false,
    this.defaultBaseUrl = '',
    this.baseUrlHint = '',
  });

  bool get supportsMultipleProtocols => supportedProtocols.length > 1;
}

class AiProviderCatalog {
  AiProviderCatalog._();

  static const List<AiProviderDef> providers = [
    AiProviderDef(
      id: 'estuary',
      name: 'Estuary',
      supportedProtocols: [AiProtocol.responses, AiProtocol.gemini],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: 'https://ai.hihusky.com',
      usesCustomHost: true,
      baseUrlHint:
          'Estuary gateway endpoint. Supports native Gemini SSE and modern Responses API.',
      presetModels: [
        AiModelDef(id: 'gemini-3.8-flash-tiered', display: 'Gemini 3.8 Flash (Tiered)', isReasoning: true),
        AiModelDef(id: 'gemini-3.8-flash', display: 'Gemini 3.8 Flash', isReasoning: true),
        AiModelDef(id: 'gemini-3.7-flash-tiered', display: 'Gemini 3.7 Flash (Tiered)', isReasoning: true),
        AiModelDef(id: 'gemini-3.7-flash', display: 'Gemini 3.7 Flash', isReasoning: true),
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
        AiModelDef(id: 'gemini-2.5-pro', display: 'Gemini 2.5 Pro'),
        AiModelDef(id: 'gemini-2.0-flash', display: 'Gemini 2.0 Flash'),
      ],
    ),
    AiProviderDef(
      id: 'deepseek',
      name: 'DeepSeek',
      supportedProtocols: [AiProtocol.responses],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: 'https://api.deepseek.com',
      usesCustomHost: false,
      baseUrlHint:
          'Official DeepSeek API endpoint (https://api.deepseek.com). Modern Responses API protocol.',
      presetModels: [
        AiModelDef(id: 'deepseek-chat', display: 'DeepSeek Chat (V3 / Flash)'),
        AiModelDef(id: 'deepseek-reasoner', display: 'DeepSeek Reasoner (R1 / Pro)', isReasoning: true),
      ],
    ),
    AiProviderDef(
      id: 'google-gemini',
      name: 'Google Gemini',
      supportedProtocols: [AiProtocol.gemini],
      defaultProtocol: AiProtocol.gemini,
      defaultBaseUrl: 'https://generativelanguage.googleapis.com',
      usesCustomHost: false,
      presetModels: [
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
        AiModelDef(id: 'gemini-2.5-pro', display: 'Gemini 2.5 Pro'),
        AiModelDef(id: 'gemini-3.7-flash', display: 'Gemini 3.7 Flash', isReasoning: true),
        AiModelDef(id: 'gemini-2.0-flash', display: 'Gemini 2.0 Flash'),
      ],
    ),
    AiProviderDef(
      id: 'openai',
      name: 'OpenAI',
      supportedProtocols: [AiProtocol.responses],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: 'https://api.openai.com',
      usesCustomHost: false,
      baseUrlHint:
          'Official OpenAI API (https://api.openai.com). Modern Responses API protocol.',
      presetModels: [
        AiModelDef(id: 'gpt-4o', display: 'GPT-4o'),
        AiModelDef(id: 'gpt-4o-mini', display: 'GPT-4o mini'),
        AiModelDef(id: 'o1', display: 'o1', isReasoning: true),
        AiModelDef(id: 'o3-mini', display: 'o3-mini', isReasoning: true),
      ],
    ),
    AiProviderDef(
      id: 'custom',
      name: 'Custom Gateway',
      supportedProtocols: [AiProtocol.responses, AiProtocol.gemini],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: '',
      usesCustomHost: true,
      baseUrlHint:
          'Custom reverse proxy or relay. Modern Responses API protocol by default.',
      presetModels: [
        AiModelDef(id: 'deepseek-chat', display: 'DeepSeek Chat'),
        AiModelDef(id: 'deepseek-reasoner', display: 'DeepSeek Reasoner', isReasoning: true),
        AiModelDef(id: 'gpt-4o', display: 'GPT-4o'),
        AiModelDef(id: 'gemini-2.5-flash', display: 'Gemini 2.5 Flash'),
      ],
    ),
  ];

  static String get defaultProviderId => providers.first.id;
  static String get defaultModelId => providers.first.presetModels.first.id;

  static AiProviderDef resolve(String? id) {
    if (id == null || id.isEmpty) return providers.first;
    for (final p in providers) {
      if (p.id == id) return p;
    }
    return providers.first;
  }

  static List<AiModelDef> presetModelsFor(String providerId) =>
      resolve(providerId).presetModels;

  static String defaultModelFor(String providerId) =>
      presetModelsFor(providerId).first.id;

  static String providerName(String providerId) => resolve(providerId).name;

  static String modelDisplayFor(String providerId, String modelId) {
    final models = presetModelsFor(providerId);
    for (final m in models) {
      if (m.id == modelId) return m.display;
    }
    return modelId;
  }
}
