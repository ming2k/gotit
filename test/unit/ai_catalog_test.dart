import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/ai_connection_profile.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AiProviderCatalog & Protocol Tests', () {
    test('Default provider and model are consistent', () {
      expect(AiProviderCatalog.defaultProviderId, 'estuary');
      expect(AiProviderCatalog.defaultModelId, 'gemini-3.8-flash-tiered');
    });

    test('Clean provider catalog list has 6 distinct providers without redundant duplication', () {
      final providers = AiProviderCatalog.providers;
      expect(providers.length, 6);

      final ids = providers.map((p) => p.id).toList();
      expect(ids, [
        'estuary',
        'deepseek',
        'opencode-go',
        'google-ai-studio',
        'openai',
        'custom',
      ]);

      final names = providers.map((p) => p.name).toList();
      expect(names, [
        'Estuary',
        'DeepSeek',
        'OpenCode Go',
        'Google AI Studio',
        'OpenAI',
        'Custom Gateway',
      ]);
    });

    test('Google AI Studio provider supports Native Gemini SSE and OpenAI compatibility', () {
      final google = AiProviderCatalog.resolve('google-ai-studio');
      expect(google.name, 'Google AI Studio');
      expect(google.supportsMultipleProtocols, true);
      expect(google.supportedProtocols, [AiProtocol.gemini, AiProtocol.openai]);
      expect(google.defaultProtocol, AiProtocol.gemini);
      expect(
        google.defaultBaseUrl,
        'https://generativelanguage.googleapis.com',
      );
      expect(google.usesCustomHost, false);

      // Provider ID alias resolution
      expect(
        AiProviderCatalog.resolve('google-aistudio').id,
        'google-ai-studio',
      );
      expect(AiProviderCatalog.resolve('google-gemini').id, 'google-ai-studio');
      expect(AiProviderCatalog.resolve('gemini').id, 'google-ai-studio');
      expect(AiProviderCatalog.resolve('aistudio').id, 'google-ai-studio');
    });

    test('Estuary supports Responses and Gemini native protocols', () {
      final estuary = AiProviderCatalog.resolve('estuary');
      expect(estuary.supportsMultipleProtocols, true);
      expect(estuary.supportedProtocols, [
        AiProtocol.responses,
        AiProtocol.gemini,
      ]);
      expect(estuary.defaultProtocol, AiProtocol.responses);
      expect(estuary.usesCustomHost, true);
      expect(estuary.defaultBaseUrl, 'https://ai.hihusky.com');
    });

    test('DeepSeek natively and exclusively speaks modern Responses API protocol without legacy baggage', () {
      final deepseek = AiProviderCatalog.resolve('deepseek');
      expect(deepseek.name, 'DeepSeek');
      expect(deepseek.supportsMultipleProtocols, false);
      expect(deepseek.supportedProtocols, [AiProtocol.responses]);
      expect(deepseek.defaultProtocol, AiProtocol.responses);
      expect(deepseek.defaultBaseUrl, 'https://api.deepseek.com');
      expect(deepseek.usesCustomHost, false);
      expect(deepseek.presetModels.first.id, 'deepseek-flash');
      expect(deepseek.presetModels[1].id, 'deepseek-v4-pro');
      expect(deepseek.presetModels[1].isReasoning, true);
    });

    test('OpenCode Go is a dedicated Chat Completions channel with session affinity', () {
      final opencode = AiProviderCatalog.resolve('opencode-go');
      expect(opencode.name, 'OpenCode Go');
      expect(opencode.supportsMultipleProtocols, false);
      expect(opencode.supportedProtocols, [AiProtocol.openai]);
      expect(opencode.defaultProtocol, AiProtocol.openai);
      expect(opencode.defaultBaseUrl, 'https://opencode.ai/zen/go/v1');
      expect(opencode.usesCustomHost, false);
      expect(opencode.channelAffinity, AiChannelAffinity.opencode);
      expect(opencode.presetModels.first.id, 'deepseek-v4.1-flash');
      expect(opencode.presetModels.first.isReasoning, true);

      expect(
        AiProtocol.openai.buildStreamEndpoint(
          baseUrl: opencode.defaultBaseUrl,
          model: opencode.presetModels.first.id,
        ),
        'https://opencode.ai/zen/go/v1/chat/completions',
      );

      final headers = opencode.buildHeaders(
        protocol: AiProtocol.openai,
        apiKey: 'oc_sk_test',
        sessionId: 'ses_test',
        requestId: 'req_test',
      );
      expect(headers['Authorization'], 'Bearer oc_sk_test');
      expect(headers['x-opencode-session'], 'ses_test');
      expect(headers['x-opencode-client'], 'cli');
      expect(headers['x-opencode-request'], 'req_test');

      // Standard channels never receive relay routing headers.
      final deepseekHeaders = AiProviderCatalog.resolve('deepseek')
          .buildHeaders(
            protocol: AiProtocol.responses,
            apiKey: 'sk-test',
            sessionId: 'ses_test',
            requestId: 'req_test',
          );
      expect(deepseekHeaders.containsKey('x-opencode-session'), false);
      expect(deepseekHeaders.containsKey('x-opencode-request'), false);
    });

    test('Resolves canonical providers and protocol types directly', () {
      final estuary = AiProviderCatalog.resolve('estuary');
      expect(estuary.defaultProtocol, AiProtocol.responses);
      expect(estuary.usesCustomHost, true);

      final deepseek = AiProviderCatalog.resolve('deepseek');
      expect(deepseek.defaultProtocol, AiProtocol.responses);
      expect(deepseek.usesCustomHost, false);

      final openAi = AiProviderCatalog.resolve('openai');
      expect(openAi.defaultProtocol, AiProtocol.responses);
      expect(openAi.usesCustomHost, false);

      final custom = AiProviderCatalog.resolve('custom');
      expect(custom.defaultProtocol, AiProtocol.responses);
      expect(custom.usesCustomHost, true);
    });

    test('Unknown provider ID safely falls back to default provider', () {
      expect(AiProviderCatalog.resolve('unknown_id').id, 'estuary');
    });

    test('AiProtocol.fromId resolves responses and legacy identifiers', () {
      expect(AiProtocol.fromId('responses'), AiProtocol.responses);
      expect(AiProtocol.fromId('openai'), AiProtocol.openai);
      expect(AiProtocol.fromId('gemini'), AiProtocol.gemini);
      expect(AiProtocol.fromId(null), AiProtocol.gemini);
      expect(AiProtocol.fromId('invalid'), AiProtocol.gemini);
    });

    test(
      'Modern OpenAI Responses API protocol formats endpoints and payloads',
      () {
        // 1. Endpoint formatting with and without trailing /v1
        final responsesUrl = AiProtocol.responses.buildStreamEndpoint(
          baseUrl: 'https://api.deepseek.com',
          model: 'deepseek-chat',
        );
        expect(responsesUrl, 'https://api.deepseek.com/v1/responses');

        final responsesUrlWithV1 = AiProtocol.responses.buildStreamEndpoint(
          baseUrl: 'https://api.deepseek.com/v1',
          model: 'deepseek-chat',
        );
        expect(responsesUrlWithV1, 'https://api.deepseek.com/v1/responses');

        final testUrl = AiProtocol.responses.buildTestEndpoint(
          baseUrl: 'https://api.deepseek.com',
          model: 'deepseek-chat',
        );
        expect(testUrl, 'https://api.deepseek.com/v1/responses');

        // 2. Auth headers
        final headers = AiProtocol.responses.buildHeaders('deepseek-key-123');
        expect(headers['Authorization'], 'Bearer deepseek-key-123');
        expect(headers['Content-Type'], 'application/json');

        // 3. Streaming request body structure with reasoning effort
        final body = AiProtocol.responses.buildStreamRequestBody(
          model: 'deepseek-reasoner',
          systemPrompt: 'You are an AI study assistant.',
          context: 'Question: What is 2+2?',
          history: [
            ChatMessage(
              sessionId: 1,
              text: 'Hello',
              isUser: true,
              timestamp: 0,
            ),
            ChatMessage(
              sessionId: 1,
              text: 'Hi! How can I help?',
              isUser: false,
              timestamp: 1,
            ),
            ChatMessage(
              sessionId: 1,
              text: 'Explain choice A',
              isUser: true,
              timestamp: 2,
            ),
          ],
          reasoning: AiReasoning.high,
          modelReasons: true,
        );
        final decoded = jsonDecode(body) as Map<String, dynamic>;
        expect(decoded['model'], 'deepseek-reasoner');
        expect(decoded['stream'], true);
        expect(
          (decoded['instructions'] as String).contains(
            'You are an AI study assistant.',
          ),
          true,
        );
        expect(
          (decoded['instructions'] as String).contains(
            'Study Context:\nQuestion: What is 2+2?',
          ),
          true,
        );
        final inputList = decoded['input'] as List;
        expect(inputList.length, 3);
        expect(inputList[0]['role'], 'user');
        expect(inputList[0]['content'], 'Hello');
        expect(inputList[1]['role'], 'assistant');
        expect(inputList[1]['content'], 'Hi! How can I help?');
        expect(inputList[2]['role'], 'user');
        expect(inputList[2]['content'], 'Explain choice A');
        // Native reasoning payload
        expect(decoded['reasoning'], {'effort': 'high'});

        // 4. Test request body
        final testBody = AiProtocol.responses.buildTestRequestBody(
          'deepseek-chat',
        );
        final decodedTest = jsonDecode(testBody) as Map<String, dynamic>;
        expect(decodedTest['model'], 'deepseek-chat');
        expect(decodedTest['input'], 'Ping! Reply with "OK"');
        expect(decodedTest['max_output_tokens'], 128);
        expect(decodedTest['stream'], false);
      },
    );

    test('Responses API SSE parser handles text, reasoning, and structured delta events', () {
      // Standard output_text delta
      final chunk1 = '{"type":"response.output_text.delta","delta":"Hello "}';
      expect(AiProtocol.responses.parseSseDataChunk(chunk1), ['Hello ']);

      // Beta text delta
      final chunk2 = '{"type":"response.text.delta","delta":"world"}';
      expect(AiProtocol.responses.parseSseDataChunk(chunk2), ['world']);

      // Reasoning delta: progress only, never part of the answer
      final chunk3 =
          '{"type":"response.reasoning_text.delta","delta":"Let us analyze step by step."}';
      expect(AiProtocol.responses.parseSseDataChunk(chunk3), isEmpty);
      expect(AiProtocol.responses.parseSseEvents(chunk3), [
        isA<AiReasoningProgress>(),
      ]);

      // Content part delta object
      final chunk4 =
          '{"type":"response.content_part.delta","delta":{"type":"text","text":"!"}}';
      expect(AiProtocol.responses.parseSseDataChunk(chunk4), ['!']);

      // Direct delta object
      final chunk5 = '{"delta":{"text":"direct text"}}';
      expect(AiProtocol.responses.parseSseDataChunk(chunk5), ['direct text']);

      // Non-text lifecycle events return empty list
      expect(
        AiProtocol.responses.parseSseDataChunk('{"type":"response.created"}'),
        isEmpty,
      );
      expect(
        AiProtocol.responses.parseSseDataChunk(
          '{"type":"response.output_item.added"}',
        ),
        isEmpty,
      );
      expect(
        AiProtocol.responses.parseSseDataChunk('{"type":"response.completed"}'),
        isEmpty,
      );
      expect(AiProtocol.responses.parseSseDataChunk('invalid json'), isEmpty);
    });

    test('Protocol correctly formats wire endpoints and request payloads for Gemini and OpenAI', () {
      // Gemini SSE formatting
      final geminiStreamUrl = AiProtocol.gemini.buildStreamEndpoint(
        baseUrl: 'https://ai.hihusky.com',
        model: 'gemini-2.5-flash',
      );
      expect(
        geminiStreamUrl,
        'https://ai.hihusky.com/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse',
      );

      final geminiHeaders = AiProtocol.gemini.buildHeaders('test-key');
      expect(geminiHeaders['x-goog-api-key'], 'test-key');

      final geminiBody = AiProtocol.gemini.buildStreamRequestBody(
        model: 'gemini-2.5-flash',
        systemPrompt: 'System prompt',
        context: 'Context data',
        history: [
          ChatMessage(sessionId: 1, text: 'Hello', isUser: true, timestamp: 0),
        ],
      );
      expect(geminiBody.contains('contents'), true);

      // OpenAI Chat Completions formatting
      final openAiStreamUrl = AiProtocol.openai.buildStreamEndpoint(
        baseUrl: 'https://api.openai.com',
        model: 'gpt-4o',
      );
      expect(openAiStreamUrl, 'https://api.openai.com/v1/chat/completions');

      final openAiHeaders = AiProtocol.openai.buildHeaders('test-key');
      expect(openAiHeaders['Authorization'], 'Bearer test-key');

      final openAiBody = AiProtocol.openai.buildStreamRequestBody(
        model: 'gpt-4o',
        systemPrompt: 'System prompt',
        context: 'Context data',
        history: [
          ChatMessage(sessionId: 1, text: 'Hello', isUser: true, timestamp: 0),
        ],
      );
      expect(openAiBody.contains('messages'), true);
      expect(openAiBody.contains('"stream":true'), true);
    });

    test('Google AI Studio endpoints normalize model prefixes and route OpenAI compatibility', () {
      // Strips leading models/ prefix
      final nativeUrl = AiProtocol.gemini.buildStreamEndpoint(
        baseUrl: 'https://generativelanguage.googleapis.com',
        model: 'models/gemini-2.5-flash',
      );
      expect(
        nativeUrl,
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse',
      );

      final nativeTestUrl = AiProtocol.gemini.buildTestEndpoint(
        baseUrl: 'https://generativelanguage.googleapis.com',
        model: 'models/gemini-2.5-flash',
      );
      expect(
        nativeTestUrl,
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
      );

      // Google AI Studio OpenAI-compatible endpoint routing
      final openAiStreamUrl = AiProtocol.openai.buildStreamEndpoint(
        baseUrl: 'https://generativelanguage.googleapis.com',
        model: 'gemini-2.5-flash',
      );
      expect(
        openAiStreamUrl,
        'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
      );

      final openAiTestUrl = AiProtocol.openai.buildTestEndpoint(
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        model: 'gemini-2.5-flash',
      );
      expect(
        openAiTestUrl,
        'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',
      );
    });

    test('Google AI Studio Gemini request body conforms to system_instruction, alternating roles and thinkingConfig', () {
      final bodyStr = AiProtocol.gemini.buildStreamRequestBody(
        model: 'gemini-2.5-flash',
        systemPrompt: 'You are an expert tutor.',
        context: 'Question: Solve x + 2 = 5.',
        history: [
          ChatMessage(
            sessionId: 1,
            text: 'First user prompt',
            isUser: true,
            timestamp: 1,
          ),
          ChatMessage(
            sessionId: 1,
            text: 'Second user prompt consecutive',
            isUser: true,
            timestamp: 2,
          ),
          ChatMessage(
            sessionId: 1,
            text: 'Model response',
            isUser: false,
            timestamp: 3,
          ),
        ],
        reasoning: AiReasoning.high,
        modelReasons: true,
      );

      final decoded = jsonDecode(bodyStr) as Map<String, dynamic>;

      // 1. Top-level system_instruction
      expect(decoded.containsKey('system_instruction'), true);
      final sysParts = decoded['system_instruction']['parts'] as List;
      final sysText = sysParts.first['text'] as String;
      expect(sysText.contains('You are an expert tutor.'), true);
      expect(
        sysText.contains('Study Context:\nQuestion: Solve x + 2 = 5.'),
        true,
      );

      // 2. Strict alternating contents: consecutive user turns are merged
      final contents = decoded['contents'] as List;
      expect(contents.length, 2); // 1 merged user turn + 1 model turn
      expect(contents[0]['role'], 'user');
      final userParts = contents[0]['parts'] as List;
      expect(userParts.length, 2);
      expect(userParts[0]['text'], 'First user prompt');
      expect(userParts[1]['text'], 'Second user prompt consecutive');
      expect(contents[1]['role'], 'model');

      // 3. Reasoning budget; thought summaries are streamed so the response
      // starts while the model reasons (the parser drops their text).
      expect(decoded.containsKey('generationConfig'), true);
      final genConfig = decoded['generationConfig'] as Map<String, dynamic>;
      expect(genConfig['thinkingConfig']['thinkingBudget'], 8192);
      expect(genConfig['thinkingConfig']['includeThoughts'], true);

      // 4. Educational safety settings configured to BLOCK_ONLY_HIGH
      expect(decoded.containsKey('safetySettings'), true);
      final safetySettings = decoded['safetySettings'] as List;
      expect(safetySettings.length, 4);
      expect(
        safetySettings.every((s) => s['threshold'] == 'BLOCK_ONLY_HIGH'),
        true,
      );
    });

    test('Google AI Studio Gemini SSE parser handles normal text, thoughts, errors, and safety blocks', () {
      // 1. Chunk with thinking part + text part: thought is filtered, text is yielded
      final chunkWithThought = jsonEncode({
        'candidates': [
          {
            'content': {
              'parts': [
                {'thought': true, 'text': 'Internal reasoning scratchpad...'},
                {'text': 'The solution is x = 3.'},
              ],
              'role': 'model',
            },
          },
        ],
      });
      final parsed = AiProtocol.gemini.parseSseDataChunk(chunkWithThought);
      expect(parsed, ['The solution is x = 3.']);
      expect(AiProtocol.gemini.parseSseEvents(chunkWithThought), [
        isA<AiReasoningProgress>(),
        const AiTextDelta('The solution is x = 3.'),
      ]);

      // 2. Mid-stream error event
      final errorChunk = jsonEncode({
        'error': {
          'code': 429,
          'message': 'Resource has been exhausted',
          'status': 'RESOURCE_EXHAUSTED',
        },
      });
      expect(AiProtocol.gemini.parseSseEvents(errorChunk), [
        const AiStreamFailure('Resource has been exhausted'),
      ]);

      // 3. Prompt feedback block reason
      final blockedChunk = jsonEncode({
        'promptFeedback': {'blockReason': 'SAFETY'},
      });
      final blockedParsed = AiProtocol.gemini.parseSseDataChunk(blockedChunk);
      expect(blockedParsed, ['\n[Response blocked by safety filter: SAFETY]']);

      // 4. Abnormal finishReason with no text
      final finishReasonChunk = jsonEncode({
        'candidates': [
          {'finishReason': 'SAFETY', 'index': 0},
        ],
      });
      final finishParsed = AiProtocol.gemini.parseSseDataChunk(
        finishReasonChunk,
      );
      expect(finishParsed, ['\n[Generation ended: SAFETY]']);
    });

    test('Model IDs with models/ prefix are normalized across all request builders', () {
      final geminiBody = AiProtocol.gemini.buildTestRequestBody(
        'models/gemini-2.5-flash',
      );
      expect(geminiBody.contains('contents'), true);

      final openAiBody = AiProtocol.openai.buildStreamRequestBody(
        model: 'models/gemini-2.5-flash',
        systemPrompt: 'System',
        context: '',
        history: [],
      );
      final decodedOpenAi = jsonDecode(openAiBody) as Map<String, dynamic>;
      expect(decodedOpenAi['model'], 'gemini-2.5-flash');

      final responsesBody = AiProtocol.responses.buildStreamRequestBody(
        model: 'models/gemini-2.5-flash',
        systemPrompt: 'System',
        context: '',
        history: [],
      );
      final decodedResponses =
          jsonDecode(responsesBody) as Map<String, dynamic>;
      expect(decodedResponses['model'], 'gemini-2.5-flash');
    });
  });

  group('AI Lifecycle & Configuration Boundaries Tests', () {
    late SettingsRepository settings;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      settings = SettingsRepository(prefs, InMemorySecretStore());
    });

    test('Provider credentials belong to Provider, not Model', () async {
      // 1. Configure Estuary credentials
      await settings.switchProvider('estuary');
      await settings.setAiApiKey('estuary-secret-key-123');
      await settings.setAiBaseUrl('https://ai.hihusky.com');
      await settings.setAiModel('gemini-3.8-flash-tiered');

      expect(settings.aiApiKey, 'estuary-secret-key-123');
      expect(settings.aiBaseUrl, 'https://ai.hihusky.com');
      expect(settings.aiModel, 'gemini-3.8-flash-tiered');

      // 2. Switch Model within Estuary: API key and Base URL remain untouched!
      await settings.setAiModel('gemini-2.5-pro');
      expect(settings.aiApiKey, 'estuary-secret-key-123');
      expect(settings.aiBaseUrl, 'https://ai.hihusky.com');
      expect(settings.aiModel, 'gemini-2.5-pro');

      // 3. Switch to DeepSeek and configure its credentials
      await settings.switchProvider('deepseek');
      expect(settings.aiProvider, 'deepseek');
      expect(settings.aiProtocol, AiProtocol.responses);
      expect(settings.aiBaseUrl, 'https://api.deepseek.com');
      expect(settings.aiModel, 'deepseek-flash');

      await settings.setAiApiKey('deepseek-key-777');
      expect(settings.aiApiKey, 'deepseek-key-777');

      // 4. Switch to OpenAI and configure its credentials
      await settings.switchProvider('openai');
      await settings.setAiApiKey('openai-sk-999');
      await settings.setAiModel('gpt-4o');

      expect(settings.aiProvider, 'openai');
      expect(settings.aiApiKey, 'openai-sk-999');
      expect(settings.aiModel, 'gpt-4o');

      // 5. Switch back to DeepSeek: DeepSeek credentials and Responses protocol are preserved!
      await settings.switchProvider('deepseek');
      expect(settings.aiProvider, 'deepseek');
      expect(settings.aiApiKey, 'deepseek-key-777');
      expect(settings.aiProtocol, AiProtocol.responses);
      expect(settings.aiModel, 'deepseek-flash');

      // 6. Switch back to Estuary: Estuary credentials and last model are restored!
      await settings.switchProvider('estuary');
      expect(settings.aiProvider, 'estuary');
      expect(settings.aiApiKey, 'estuary-secret-key-123');
      expect(settings.aiBaseUrl, 'https://ai.hihusky.com');
      expect(settings.aiModel, 'gemini-2.5-pro');
    });

    test('Protocol switching on multi-protocol provider preserves credentials and model', () async {
      await settings.switchProvider('estuary');
      await settings.setAiApiKey('estuary-key-123');
      await settings.setAiModel('gemini-3.8-flash');
      expect(settings.aiProtocol, AiProtocol.responses);

      // Switch wire protocol to Gemini native
      await settings.setAiProtocol(AiProtocol.gemini);
      expect(settings.aiProtocol, AiProtocol.gemini);
      expect(settings.aiApiKey, 'estuary-key-123');
      expect(settings.aiModel, 'gemini-3.8-flash');

      // Switch wire protocol back to modern Responses API
      await settings.setAiProtocol(AiProtocol.responses);
      expect(settings.aiProtocol, AiProtocol.responses);
      expect(settings.aiApiKey, 'estuary-key-123');
    });

    test('Profile serialization uses pure provider keying', () {
      final profiles = {
        'estuary': const AiConnectionProfile(
          baseUrl: 'https://ai.hihusky.com',
          protocol: 'responses',
          selectedModel: 'gemini-3.8-flash',
        ),
        'deepseek': const AiConnectionProfile(
          baseUrl: 'https://api.deepseek.com',
          protocol: 'responses',
          selectedModel: 'deepseek-chat',
        ),
        'openai': const AiConnectionProfile(
          protocol: 'responses',
          selectedModel: 'gpt-4o',
        ),
      };

      final encoded = AiConnectionProfile.encodeProfilesJson(profiles);
      final decoded = AiConnectionProfile.parseProfilesJson(encoded);

      expect(decoded.length, 3);
      expect(encoded, isNot(contains('apiKey')));
      expect(encoded, isNot(contains('key-estuary')));
      expect(decoded['estuary']?.protocol, 'responses');
      expect(decoded['estuary']?.baseUrl, 'https://ai.hihusky.com');
      expect(decoded['deepseek']?.protocol, 'responses');
      expect(decoded['openai']?.selectedModel, 'gpt-4o');
    });
  });
}
