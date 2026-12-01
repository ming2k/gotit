import 'dart:convert';

import '../../data/models/chat_message.dart';

enum AiProtocol {
  gemini(
    id: 'gemini',
    display: 'Google AI Studio (Native SSE)',
    shortName: 'Gemini SSE',
    endpointHint: 'Official Google AI Studio native protocol. Requests: {Base URL}/v1beta/models/...:streamGenerateContent',
  ),
  responses(
    id: 'responses',
    display: 'OpenAI (Responses API)',
    shortName: 'Responses',
    endpointHint: 'Modern OpenAI Responses API protocol. Requests: {Base URL}/v1/responses',
  ),
  openai(
    id: 'openai',
    display: 'OpenAI (Chat Completions)',
    shortName: 'Chat Completions',
    endpointHint: 'OpenAI Chat Completions protocol. Requests: {Base URL}/v1/chat/completions or Google AI Studio /v1beta/openai/chat/completions',
  );

  final String id;
  final String display;

  /// Compact label for single-line summary rows.
  final String shortName;
  final String endpointHint;

  const AiProtocol({
    required this.id,
    required this.display,
    required this.shortName,
    required this.endpointHint,
  });

  static AiProtocol fromId(String? id) {
    if (id == 'responses') return AiProtocol.responses;
    if (id == 'openai') return AiProtocol.openai;
    return AiProtocol.gemini;
  }

  String buildStreamEndpoint({required String baseUrl, required String model}) {
    final cleanModel = model.startsWith('models/') ? model.substring(7) : model;
    switch (this) {
      case AiProtocol.gemini:
        final host = baseUrl.isNotEmpty
            ? baseUrl
            : 'https://generativelanguage.googleapis.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.endsWith('/v1beta')) {
          return '$cleanHost/models/$cleanModel:streamGenerateContent?alt=sse';
        }
        return '$cleanHost/v1beta/models/$cleanModel:streamGenerateContent?alt=sse';

      case AiProtocol.responses:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/responses';
        }
        return '$cleanHost/v1/responses';

      case AiProtocol.openai:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.contains('generativelanguage.googleapis.com')) {
          if (cleanHost.endsWith('/chat/completions')) return cleanHost;
          if (cleanHost.endsWith('/openai')) {
            return '$cleanHost/chat/completions';
          }
          if (cleanHost.endsWith('/v1beta')) {
            return '$cleanHost/openai/chat/completions';
          }
          return '$cleanHost/v1beta/openai/chat/completions';
        }
        if (cleanHost.endsWith('/chat/completions')) {
          return cleanHost;
        }
        if (cleanHost.endsWith('/v1') || cleanHost.endsWith('/openai')) {
          return '$cleanHost/chat/completions';
        }
        return '$cleanHost/v1/chat/completions';
    }
  }

  String buildTestEndpoint({required String baseUrl, required String model}) {
    final cleanModel = model.startsWith('models/') ? model.substring(7) : model;
    switch (this) {
      case AiProtocol.gemini:
        final host = baseUrl.isNotEmpty
            ? baseUrl
            : 'https://generativelanguage.googleapis.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.endsWith('/v1beta')) {
          return '$cleanHost/models/$cleanModel:generateContent';
        }
        return '$cleanHost/v1beta/models/$cleanModel:generateContent';

      case AiProtocol.responses:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.endsWith('/v1')) {
          return '$cleanHost/responses';
        }
        return '$cleanHost/v1/responses';

      case AiProtocol.openai:
        final host = baseUrl.isNotEmpty ? baseUrl : 'https://api.openai.com';
        final cleanHost = host.endsWith('/')
            ? host.substring(0, host.length - 1)
            : host;
        if (cleanHost.contains('generativelanguage.googleapis.com')) {
          if (cleanHost.endsWith('/chat/completions')) return cleanHost;
          if (cleanHost.endsWith('/openai')) {
            return '$cleanHost/chat/completions';
          }
          if (cleanHost.endsWith('/v1beta')) {
            return '$cleanHost/openai/chat/completions';
          }
          return '$cleanHost/v1beta/openai/chat/completions';
        }
        if (cleanHost.endsWith('/chat/completions')) {
          return cleanHost;
        }
        if (cleanHost.endsWith('/v1') || cleanHost.endsWith('/openai')) {
          return '$cleanHost/chat/completions';
        }
        return '$cleanHost/v1/chat/completions';
    }
  }

  Map<String, String> buildHeaders(String apiKey) {
    if (this == AiProtocol.gemini) {
      return {'x-goog-api-key': apiKey, 'Content-Type': 'application/json'};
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
        final instructionParts = <String>[];
        if (systemPrompt.isNotEmpty) {
          instructionParts.add(systemPrompt);
        }
        if (context.isNotEmpty) {
          instructionParts.add('Study Context:\n$context');
        }

        final contents = <Map<String, dynamic>>[];
        for (final m in history) {
          final role = m.isUser ? 'user' : 'model';
          final text = m.text.trim();
          if (text.isEmpty) continue;

          // In Google Gemini API, multiturn conversation must strictly alternate roles.
          // If consecutive turns have the same role, merge their parts.
          if (contents.isNotEmpty && contents.last['role'] == role) {
            final parts = contents.last['parts'] as List;
            parts.add({'text': text});
          } else {
            contents.add({
              'role': role,
              'parts': <dynamic>[
                {'text': text},
              ],
            });
          }
        }

        // Ensure conversation starts with a user turn
        if (contents.isEmpty) {
          contents.add({
            'role': 'user',
            'parts': <dynamic>[
              {'text': 'Please assist me with this question.'},
            ],
          });
        } else if (contents.first['role'] != 'user') {
          contents.insert(0, {
            'role': 'user',
            'parts': <dynamic>[
              {'text': 'Hello'},
            ],
          });
        }

        final map = <String, dynamic>{'contents': contents};

        // Top-level system_instruction supported by Google AI Studio / Gemini REST API
        if (instructionParts.isNotEmpty) {
          map['system_instruction'] = {
            'parts': [
              {'text': instructionParts.join('\n\n')},
            ],
          };
        }

        if (thinkingMode == 'enabled') {
          int budget = 2048;
          if (reasoningEffort == 'low') budget = 1024;
          if (reasoningEffort == 'medium') budget = 4096;
          if (reasoningEffort == 'high') budget = 8192;
          map['generationConfig'] = {
            'thinkingConfig': {
              'thinkingBudget': budget,
              'includeThoughts': false,
            },
          };
        }

        // Standard safety settings to avoid false-positive blocking on educational exam questions
        map['safetySettings'] = [
          {
            'category': 'HARM_CATEGORY_HARASSMENT',
            'threshold': 'BLOCK_ONLY_HIGH',
          },
          {
            'category': 'HARM_CATEGORY_HATE_SPEECH',
            'threshold': 'BLOCK_ONLY_HIGH',
          },
          {
            'category': 'HARM_CATEGORY_SEXUALLY_EXPLICIT',
            'threshold': 'BLOCK_ONLY_HIGH',
          },
          {
            'category': 'HARM_CATEGORY_DANGEROUS_CONTENT',
            'threshold': 'BLOCK_ONLY_HIGH',
          },
        ];

        return jsonEncode(map);

      case AiProtocol.responses:
        final cleanModel = model.startsWith('models/')
            ? model.substring(7)
            : model;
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
          'model': cleanModel,
          'instructions': instructions,
          'input': input,
          'stream': true,
        };

        final isReasoningModel =
            cleanModel.toLowerCase().contains('reasoner') ||
            cleanModel.toLowerCase().contains('o1') ||
            cleanModel.toLowerCase().contains('o3');

        if (isReasoningModel || thinkingMode == 'enabled') {
          final effort = (reasoningEffort != null && reasoningEffort.isNotEmpty)
              ? reasoningEffort
              : 'medium';
          requestPayload['reasoning'] = {'effort': effort};
        }

        return jsonEncode(requestPayload);

      case AiProtocol.openai:
        final cleanModel = model.startsWith('models/')
            ? model.substring(7)
            : model;
        final systemContent = context.isNotEmpty
            ? '$systemPrompt\n\nStudy Context:\n$context'
            : systemPrompt;
        final messages = <Map<String, String>>[
          {'role': 'system', 'content': systemContent},
        ];

        for (final m in history) {
          messages.add({
            'role': m.isUser ? 'user' : 'assistant',
            'content': m.text,
          });
        }

        final requestPayload = <String, dynamic>{
          'model': cleanModel,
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
    final cleanModel = model.startsWith('models/') ? model.substring(7) : model;
    switch (this) {
      case AiProtocol.gemini:
        return jsonEncode({
          'contents': [
            {
              'role': 'user',
              'parts': [
                {'text': 'Ping! Reply with "OK"'},
              ],
            },
          ],
          'generationConfig': {'maxOutputTokens': 10},
        });

      case AiProtocol.responses:
        return jsonEncode({
          'model': cleanModel,
          'input': 'Ping! Reply with "OK"',
          'max_output_tokens': 128,
          'stream': false,
        });

      case AiProtocol.openai:
        return jsonEncode({
          'model': cleanModel,
          'messages': [
            {'role': 'user', 'content': 'Ping! Reply with "OK"'},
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

          // Check for mid-stream error payloads
          if (decoded.containsKey('error') && decoded['error'] != null) {
            final err = decoded['error'];
            final msg = err is Map
                ? (err['message'] ?? err.toString())
                : err.toString();
            return ['\n[Google AI Studio Error: $msg]'];
          }

          // Check for prompt feedback blocking
          final promptFeedback =
              decoded['promptFeedback'] as Map<String, dynamic>?;
          if (promptFeedback != null && promptFeedback['blockReason'] != null) {
            return [
              '\n[Response blocked by safety filter: ${promptFeedback['blockReason']}]',
            ];
          }

          final candidates = decoded['candidates'] as List?;
          if (candidates != null && candidates.isNotEmpty) {
            final first = candidates.first as Map<String, dynamic>;
            final content = first['content'] as Map<String, dynamic>?;
            final parts = content?['parts'] as List?;
            final finishReason = first['finishReason'] as String?;

            final results = <String>[];
            if (parts != null) {
              for (final p in parts) {
                if (p is Map<String, dynamic>) {
                  // Skip internal reasoning/thought scratchpad tokens
                  if (p['thought'] == true) continue;
                  final text = p['text'] as String?;
                  if (text != null && text.isNotEmpty) {
                    results.add(text);
                  }
                }
              }
            }

            // Surface non-standard completion reasons if no text produced
            if (results.isEmpty &&
                finishReason != null &&
                finishReason != 'STOP' &&
                finishReason != 'MAX_TOKENS') {
              results.add('\n[Generation ended: $finishReason]');
            }

            return results;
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

/// Channel-specific transport requirements layered on top of a [AiProtocol].
///
/// A wire protocol owns authentication and payload shape; a channel affinity
/// owns the routing headers a particular relay requires in addition to them.
enum AiChannelAffinity {
  /// Only the protocol's standard authentication headers are sent.
  none,

  /// The OpenCode relay assigns a conversation to one upstream backend, so
  /// every request must carry a stable `x-opencode-session` (plus the client
  /// and per-request identifiers the gateway expects). Without the session
  /// header the gateway rejects the request with `MissingSessionID`.
  opencode,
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
  final AiChannelAffinity channelAffinity;

  const AiProviderDef({
    required this.id,
    required this.name,
    required this.supportedProtocols,
    required this.defaultProtocol,
    required this.presetModels,
    this.usesCustomHost = false,
    this.defaultBaseUrl = '',
    this.baseUrlHint = '',
    this.channelAffinity = AiChannelAffinity.none,
  });

  bool get supportsMultipleProtocols => supportedProtocols.length > 1;

  /// Combines the wire protocol's authentication headers with the channel
  /// affinity headers this provider requires.
  Map<String, String> buildHeaders({
    required AiProtocol protocol,
    required String apiKey,
    required String sessionId,
    required String requestId,
  }) {
    final headers = protocol.buildHeaders(apiKey);
    switch (channelAffinity) {
      case AiChannelAffinity.none:
        break;
      case AiChannelAffinity.opencode:
        headers['x-opencode-session'] = sessionId;
        headers['x-opencode-client'] = 'cli';
        headers['x-opencode-request'] = requestId;
    }
    return headers;
  }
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
      baseUrlHint: 'Estuary gateway endpoint. Supports native Gemini SSE and modern Responses API.',
      presetModels: [
        AiModelDef(
          id: 'gemini-3.8-flash-tiered',
          display: 'Gemini 3.8 Flash (Tiered)',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.8-flash',
          display: 'Gemini 3.8 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.7-flash-tiered',
          display: 'Gemini 3.7 Flash (Tiered)',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.7-flash',
          display: 'Gemini 3.7 Flash',
          isReasoning: true,
        ),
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
      baseUrlHint: 'Official DeepSeek API endpoint (https://api.deepseek.com). Modern Responses API protocol.',
      presetModels: [
        AiModelDef(
          id: 'deepseek-flash',
          display: 'DeepSeek Flash (V4.1)',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'deepseek-v4-pro',
          display: 'DeepSeek V4 Pro',
          isReasoning: true,
        ),
      ],
    ),
    AiProviderDef(
      id: 'opencode-go',
      name: 'OpenCode Go',
      supportedProtocols: [AiProtocol.openai],
      defaultProtocol: AiProtocol.openai,
      defaultBaseUrl: 'https://opencode.ai/zen/go/v1',
      usesCustomHost: false,
      baseUrlHint: 'OpenCode Go subscription relay (https://opencode.ai/zen/go/v1). OpenAI Chat Completions protocol with mandatory session-affinity headers.',
      channelAffinity: AiChannelAffinity.opencode,
      presetModels: [
        AiModelDef(
          id: 'deepseek-v4.1-flash',
          display: 'DeepSeek V4.1 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'deepseek-v4-pro',
          display: 'DeepSeek V4 Pro',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'glm-5.3-flash',
          display: 'GLM-5.3 Flash',
          isReasoning: true,
        ),
        AiModelDef(id: 'glm-5.3', display: 'GLM-5.3', isReasoning: true),
        AiModelDef(
          id: 'kimi-k3.1-pro',
          display: 'Kimi K3.1 Pro',
          isReasoning: true,
        ),
        AiModelDef(id: 'kimi-k3', display: 'Kimi K3', isReasoning: true),
        AiModelDef(id: 'hy4-flash', display: 'Hy4 Flash', isReasoning: true),
        AiModelDef(id: 'hy4', display: 'Hy4', isReasoning: true),
        AiModelDef(
          id: 'minimax-m3.1-flash',
          display: 'MiniMax M3.1 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'mimo-v2.6-flash',
          display: 'MiMo V2.6 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'mimo-v2.6-pro',
          display: 'MiMo V2.6 Pro',
          isReasoning: true,
        ),
      ],
    ),
    AiProviderDef(
      id: 'google-ai-studio',
      name: 'Google AI Studio',
      supportedProtocols: [AiProtocol.gemini, AiProtocol.openai],
      defaultProtocol: AiProtocol.gemini,
      defaultBaseUrl: 'https://generativelanguage.googleapis.com',
      usesCustomHost: false,
      baseUrlHint: 'Official Google AI Studio endpoint (https://generativelanguage.googleapis.com). Supports native Gemini SSE and OpenAI-compatible endpoint (/v1beta/openai).',
      presetModels: [
        AiModelDef(
          id: 'gemini-4-hydrogen',
          display: 'Gemini 4 Hydrogen',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-neon',
          display: 'Gemini 4 Neon',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-carbon',
          display: 'Gemini 4 Carbon',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-argon',
          display: 'Gemini 4 Argon',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.8-flash',
          display: 'Gemini 3.8 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.6-flash',
          display: 'Gemini 3.6 Flash',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.5-flash-lite',
          display: 'Gemini 3.5 Flash-Lite',
        ),
      ],
    ),
    AiProviderDef(
      id: 'openai',
      name: 'OpenAI',
      supportedProtocols: [AiProtocol.responses],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: 'https://api.openai.com',
      usesCustomHost: false,
      baseUrlHint: 'Official OpenAI API (https://api.openai.com). Modern Responses API protocol.',
      presetModels: [
        AiModelDef(
          id: 'gpt-6.2-sol',
          display: 'GPT-6.2 Sol',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gpt-6.2-astra',
          display: 'GPT-6.2 Astra',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gpt-6.1-terra',
          display: 'GPT-6.1 Terra',
          isReasoning: true,
        ),
        AiModelDef(id: 'gpt-6-luna', display: 'GPT-6 Luna', isReasoning: true),
      ],
    ),
    AiProviderDef(
      id: 'custom',
      name: 'Custom Gateway',
      supportedProtocols: [
        AiProtocol.responses,
        AiProtocol.gemini,
        AiProtocol.openai,
      ],
      defaultProtocol: AiProtocol.responses,
      defaultBaseUrl: '',
      usesCustomHost: true,
      baseUrlHint: 'Custom reverse proxy or relay. Supports modern Responses API, native Gemini SSE, or standard OpenAI chat completions.',
      presetModels: [
        AiModelDef(id: 'deepseek-chat', display: 'DeepSeek Chat'),
        AiModelDef(
          id: 'deepseek-reasoner',
          display: 'DeepSeek Reasoner',
          isReasoning: true,
        ),
        AiModelDef(id: 'gpt-4o', display: 'GPT-4o'),
        AiModelDef(
          id: 'gemini-2.5-flash',
          display: 'Gemini 2.5 Flash',
          isReasoning: true,
        ),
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
    if (id == 'google-aistudio' ||
        id == 'google_aistudio' ||
        id == 'google-gemini' ||
        id == 'aistudio' ||
        id == 'gemini') {
      return providers.firstWhere((p) => p.id == 'google-ai-studio');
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
