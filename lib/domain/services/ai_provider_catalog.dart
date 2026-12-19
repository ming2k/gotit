import 'dart:convert';

import '../../data/models/chat_message.dart';

/// The single reasoning setting shared by every provider and protocol.
///
/// [auto] sends no reasoning parameter, so the model applies its own default.
/// For models that always reason (Gemini 3+/4, GPT-5+, DeepSeek reasoners)
/// that default is not "none": reasoning cannot be switched off from the
/// client, only bounded. The explicit levels map onto each wire format in
/// [AiProtocol.buildStreamRequestBody].
enum AiReasoning {
  auto('auto'),
  low('low'),
  medium('medium'),
  high('high');

  final String id;

  const AiReasoning(this.id);

  bool get isAuto => this == AiReasoning.auto;

  static AiReasoning fromId(String? id) {
    for (final r in values) {
      if (r.id == id) return r;
    }
    return AiReasoning.auto;
  }
}

/// One parsed unit of a streaming response.
sealed class AiStreamEvent {
  const AiStreamEvent();
}

/// The provider accepted the request and the response stream is open.
final class AiResponseStarted extends AiStreamEvent {
  const AiResponseStarted();
}

/// The model is producing reasoning tokens. Their content is deliberately not
/// carried: the tutor shows *that* the model is reasoning, never the
/// scratchpad itself, so it cannot leak into the saved answer.
final class AiReasoningProgress extends AiStreamEvent {
  const AiReasoningProgress();
}

/// A piece of the visible answer.
final class AiTextDelta extends AiStreamEvent {
  final String text;

  const AiTextDelta(this.text);

  @override
  bool operator ==(Object other) => other is AiTextDelta && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'AiTextDelta($text)';
}

/// The provider reported an error inside an otherwise successful stream.
final class AiStreamFailure extends AiStreamEvent {
  final String message;

  const AiStreamFailure(this.message);

  @override
  bool operator ==(Object other) =>
      other is AiStreamFailure && other.message == message;

  @override
  int get hashCode => message.hashCode;

  @override
  String toString() => 'AiStreamFailure($message)';
}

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
    AiReasoning reasoning = AiReasoning.auto,
    bool modelReasons = false,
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

        // Reasoning models stream thought summaries so the response starts
        // (and stays alive) while the model reasons; without them the first
        // byte waits for the whole reasoning phase. The parser drops their
        // text, reporting only progress.
        if (modelReasons) {
          final thinkingConfig = <String, dynamic>{'includeThoughts': true};
          final id = model.startsWith('models/') ? model.substring(7) : model;
          if (id == 'gemini-helium' ||
              id.startsWith('gemini-4-') ||
              id.startsWith('gemini-3.')) {
            if (!reasoning.isAuto) {
              thinkingConfig['thinkingLevel'] = reasoning.id.toUpperCase();
            }
          } else {
            final budget = switch (reasoning) {
              AiReasoning.auto => null,
              AiReasoning.low => 1024,
              AiReasoning.medium => 4096,
              AiReasoning.high => 8192,
            };
            if (budget != null) thinkingConfig['thinkingBudget'] = budget;
          }
          map['generationConfig'] = {'thinkingConfig': thinkingConfig};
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

        if (modelReasons && !reasoning.isAuto) {
          requestPayload['reasoning'] = {'effort': reasoning.id};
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

        if (modelReasons && !reasoning.isAuto) {
          requestPayload['reasoning_effort'] = reasoning.id;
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

  /// Visible answer text in one SSE `data:` payload; reasoning, lifecycle,
  /// and failure events are dropped. See [parseSseEvents].
  List<String> parseSseDataChunk(String dataContent) => [
    for (final e in parseSseEvents(dataContent))
      if (e is AiTextDelta) e.text,
  ];

  /// Parses one SSE `data:` payload into typed stream events.
  List<AiStreamEvent> parseSseEvents(String dataContent) {
    final Object? decodedRaw;
    try {
      decodedRaw = jsonDecode(dataContent);
    } catch (_) {
      return const [];
    }
    if (decodedRaw is! Map<String, dynamic>) return const [];
    final decoded = decodedRaw;

    switch (this) {
      case AiProtocol.gemini:
        // Mid-stream error payloads
        if (decoded['error'] != null) {
          return [AiStreamFailure(_errorMessage(decoded['error']))];
        }

        final promptFeedback = decoded['promptFeedback'];
        if (promptFeedback is Map && promptFeedback['blockReason'] != null) {
          return [
            AiTextDelta(
              '\n[Response blocked by safety filter: ${promptFeedback['blockReason']}]',
            ),
          ];
        }

        final candidates = decoded['candidates'];
        if (candidates is! List || candidates.isEmpty) return const [];
        final first = candidates.first;
        if (first is! Map) return const [];
        final content = first['content'];
        final parts = content is Map ? content['parts'] : null;
        final finishReason = first['finishReason'] as String?;

        final events = <AiStreamEvent>[];
        var reasoned = false;
        if (parts is List) {
          for (final p in parts) {
            if (p is! Map) continue;
            if (p['thought'] == true) {
              reasoned = true;
              continue;
            }
            final text = p['text'];
            if (text is String && text.isNotEmpty) {
              events.add(AiTextDelta(text));
            }
          }
        }
        if (reasoned) events.insert(0, const AiReasoningProgress());

        // Surface non-standard completion reasons if no text produced
        if (!events.any((e) => e is AiTextDelta) &&
            finishReason != null &&
            finishReason != 'STOP' &&
            finishReason != 'MAX_TOKENS') {
          events.add(AiTextDelta('\n[Generation ended: $finishReason]'));
        }
        return events;

      case AiProtocol.responses:
        final type = decoded['type'] as String?;

        if (type == 'error') {
          return [AiStreamFailure(_errorMessage(decoded['error'] ?? decoded))];
        }
        if (type == 'response.failed') {
          final response = decoded['response'];
          final error = response is Map ? response['error'] : null;
          return [AiStreamFailure(_errorMessage(error ?? 'Response failed'))];
        }

        // Reasoning scratchpad and summaries: progress only.
        if (type != null && type.startsWith('response.reasoning')) {
          return const [AiReasoningProgress()];
        }

        // `*.done` events repeat the full text already streamed as deltas.
        if (type != null && type.endsWith('.done')) return const [];

        final text = _deltaText(decoded['delta']) ?? decoded['text'];
        if (text is String && text.isNotEmpty) return [AiTextDelta(text)];
        return const [];

      case AiProtocol.openai:
        if (decoded['error'] != null) {
          return [AiStreamFailure(_errorMessage(decoded['error']))];
        }
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) return const [];
        final first = choices.first;
        final delta = first is Map ? first['delta'] : null;
        if (delta is! Map) return const [];

        final events = <AiStreamEvent>[];
        // DeepSeek / OpenRouter style reasoning fields.
        for (final field in const ['reasoning_content', 'reasoning']) {
          final r = delta[field];
          if (r is String && r.isNotEmpty) {
            events.add(const AiReasoningProgress());
            break;
          }
        }
        final content = delta['content'];
        if (content is String && content.isNotEmpty) {
          events.add(AiTextDelta(content));
        }
        return events;
    }
  }

  static String? _deltaText(Object? delta) {
    if (delta is String && delta.isNotEmpty) return delta;
    if (delta is Map && delta['text'] is String) {
      final text = delta['text'] as String;
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  static String _errorMessage(Object? error) {
    if (error is Map) {
      final message = error['message'];
      if (message is String && message.isNotEmpty) return message;
    }
    return error.toString();
  }
}

class AiModelDef {
  final String id;
  final String display;
  final bool isReasoning;

  /// Explicit reasoning levels the upstream accepts for this model, in
  /// addition to [AiReasoning.auto]. Ignored unless [isReasoning].
  final List<AiReasoning> reasoningLevels;

  const AiModelDef({
    required this.id,
    required this.display,
    this.isReasoning = false,
    this.reasoningLevels = AiProviderCatalog.standardReasoningLevels,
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

  static const List<AiReasoning> standardReasoningLevels = [
    AiReasoning.low,
    AiReasoning.medium,
    AiReasoning.high,
  ];

  /// DeepSeek on OpenCode Go advertises `low`/`high` (and `max`) only.
  static const List<AiReasoning> lowHighReasoningLevels = [
    AiReasoning.low,
    AiReasoning.high,
  ];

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
          reasoningLevels: AiProviderCatalog.lowHighReasoningLevels,
        ),
        AiModelDef(
          id: 'deepseek-v4-pro',
          display: 'DeepSeek V4 Pro',
          isReasoning: true,
          reasoningLevels: AiProviderCatalog.lowHighReasoningLevels,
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
          id: 'gemini-helium',
          display: 'Gemini Helium',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-hydrogen',
          display: 'Gemini Hydrogen',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-neon',
          display: 'Gemini Neon',
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-4-carbon',
          display: 'Gemini Carbon',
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
          isReasoning: true,
        ),
        AiModelDef(
          id: 'gemini-3.1-flash-lite',
          display: 'Gemini 3.1 Flash-Lite',
          isReasoning: true,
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

  static AiModelDef? _presetModel(String providerId, String modelId) {
    for (final m in presetModelsFor(providerId)) {
      if (m.id == modelId) return m;
    }
    return null;
  }

  /// Whether [modelId] reasons. Preset metadata is authoritative: a channel
  /// can serve a reasoning model whose id carries no `reasoner`/version marker
  /// (e.g. `deepseek-v4.1-flash`). Arbitrary custom ids fall back to a
  /// structural heuristic.
  static bool supportsReasoning(String providerId, String modelId) {
    final preset = _presetModel(providerId, modelId);
    if (preset != null) return preset.isReasoning;
    final m = (modelId.startsWith('models/') ? modelId.substring(7) : modelId)
        .toLowerCase();
    return m.contains('reasoner') ||
        RegExp(r'(^|[-/])o[134](-|$)').hasMatch(m) ||
        m.contains('gemini-2.5') ||
        m.contains('gemini-3') ||
        m == 'gemini-helium' ||
        m.contains('gemini-4') ||
        m.contains('gpt-5') ||
        m.contains('gpt-6');
  }

  /// Reasoning choices to offer for [modelId], always starting with
  /// [AiReasoning.auto]. Only `auto` for models that do not reason.
  static List<AiReasoning> reasoningChoicesFor(
    String providerId,
    String modelId,
  ) {
    if (!supportsReasoning(providerId, modelId)) {
      return const [AiReasoning.auto];
    }
    final levels =
        _presetModel(providerId, modelId)?.reasoningLevels ??
        standardReasoningLevels;
    return [AiReasoning.auto, ...levels];
  }

  /// [requested] if [modelId] accepts it, otherwise [AiReasoning.auto], so a
  /// level saved for one model is never sent to a model that rejects it.
  static AiReasoning effectiveReasoning(
    String providerId,
    String modelId,
    AiReasoning requested,
  ) => reasoningChoicesFor(providerId, modelId).contains(requested)
      ? requested
      : AiReasoning.auto;

  static String modelDisplayFor(String providerId, String modelId) {
    final models = presetModelsFor(providerId);
    for (final m in models) {
      if (m.id == modelId) return m.display;
    }
    return modelId;
  }
}
