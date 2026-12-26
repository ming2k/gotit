import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/ai_connection_profile.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:gotit/domain/services/ai_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _body(
  AiProtocol protocol, {
  required AiReasoning reasoning,
  required bool modelReasons,
}) {
  return jsonDecode(
    protocol.buildStreamRequestBody(
      model: 'm',
      systemPrompt: 's',
      context: '',
      history: const [],
      reasoning: reasoning,
      modelReasons: modelReasons,
    ),
  ) as Map<String, dynamic>;
}

void main() {
  group('Reasoning request mapping', () {
    test('Auto sends no reasoning level on any protocol', () {
      expect(
        _body(
          AiProtocol.responses,
          reasoning: AiReasoning.auto,
          modelReasons: true,
        ).containsKey('reasoning'),
        isFalse,
      );
      expect(
        _body(
          AiProtocol.openai,
          reasoning: AiReasoning.auto,
          modelReasons: true,
        ).containsKey('reasoning_effort'),
        isFalse,
      );
      final gemini = _body(
        AiProtocol.gemini,
        reasoning: AiReasoning.auto,
        modelReasons: true,
      );
      expect(gemini['generationConfig'], {
        'thinkingConfig': {'includeThoughts': true},
      });
    });

    test('Explicit levels map to each wire format', () {
      expect(
        _body(
          AiProtocol.responses,
          reasoning: AiReasoning.low,
          modelReasons: true,
        )['reasoning'],
        {'effort': 'low'},
      );
      expect(
        _body(
          AiProtocol.openai,
          reasoning: AiReasoning.medium,
          modelReasons: true,
        )['reasoning_effort'],
        'medium',
      );
      expect(
        _body(
          AiProtocol.gemini,
          reasoning: AiReasoning.low,
          modelReasons: true,
        )['generationConfig']['thinkingConfig'],
        {'includeThoughts': true, 'thinkingBudget': 1024},
      );
    });

    test('Non-reasoning models never receive reasoning parameters', () {
      for (final protocol in AiProtocol.values) {
        final body = _body(
          protocol,
          reasoning: AiReasoning.high,
          modelReasons: false,
        );
        expect(body.containsKey('reasoning'), isFalse, reason: '$protocol');
        expect(body.containsKey('reasoning_effort'), isFalse);
        expect(body.containsKey('generationConfig'), isFalse);
      }
    });

    test('A level the model does not accept falls back to Auto', () {
      expect(
        AiProviderCatalog.reasoningChoicesFor(
          'opencode-go',
          'deepseek-v4.1-flash',
        ),
        [AiReasoning.auto, AiReasoning.low, AiReasoning.high],
      );
      expect(
        AiProviderCatalog.effectiveReasoning(
          'opencode-go',
          'deepseek-v4.1-flash',
          AiReasoning.medium,
        ),
        AiReasoning.auto,
      );
      expect(
        AiProviderCatalog.effectiveReasoning(
          'google-ai-studio',
          'gemini-4-neon',
          AiReasoning.medium,
        ),
        AiReasoning.medium,
      );
      expect(
        AiProviderCatalog.reasoningChoicesFor(
          'google-ai-studio',
          'gemini-3.5-flash-lite',
        ),
        AiReasoning.values,
      );
    });

    test(
      'AI Studio chat presets use thinking levels for Gemini 3 and later',
      () {
        const provider = 'google-ai-studio';
        final presets = AiProviderCatalog.presetModelsFor(provider);
        expect(AiProviderCatalog.defaultModelFor(provider), 'gemini-helium');
        expect(
          presets.map((model) => model.id),
          isNot(contains('gemini-4-argon')),
        );
        for (final model in presets) {
          expect(model.isReasoning, isTrue);
          for (final level in AiReasoning.values) {
            final body = jsonDecode(
              AiProtocol.gemini.buildStreamRequestBody(
                model: 'models/${model.id}',
                systemPrompt: '',
                context: '',
                history: const [],
                reasoning: level,
                modelReasons: true,
              ),
            );
            expect(body['generationConfig']['thinkingConfig'], {
              'includeThoughts': true,
              if (!level.isAuto) 'thinkingLevel': level.id.toUpperCase(),
            });
          }
        }
      },
    );

    test('Custom model ids use a token-aware heuristic', () {
      expect(AiProviderCatalog.supportsReasoning('custom', 'o3-mini'), isTrue);
      expect(
        AiProviderCatalog.supportsReasoning('custom', 'gemini-4-neon'),
        isTrue,
      );
      // `o1` inside an unrelated id must not count.
      expect(
        AiProviderCatalog.supportsReasoning('custom', 'llama-3.1-70b'),
        isFalse,
      );
    });
  });

  group('Stream event parsing', () {
    test('Responses `.done` events do not repeat the streamed text', () {
      expect(
        AiProtocol.responses.parseSseEvents(
          '{"type":"response.output_text.done","text":"Full answer"}',
        ),
        isEmpty,
      );
    });

    test('Responses failures become stream failures', () {
      expect(
        AiProtocol.responses.parseSseEvents(
          jsonEncode({
            'type': 'response.failed',
            'response': {
              'error': {'message': 'Model overloaded'},
            },
          }),
        ),
        [const AiStreamFailure('Model overloaded')],
      );
    });

    test('Chat Completions reasoning_content reports progress only', () {
      expect(
        AiProtocol.openai.parseSseEvents(
          jsonEncode({
            'choices': [
              {
                'delta': {'reasoning_content': 'scratch'},
              },
            ],
          }),
        ),
        [isA<AiReasoningProgress>()],
      );
    });
  });

  group('Reasoning settings migration', () {
    test('Enabled thinking mode with an effort becomes that level', () async {
      SharedPreferences.setMockInitialValues({
        'ai_thinking_mode': 'enabled',
        'ai_reasoning_effort': 'high',
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = await SettingsRepository.create(
        prefs: prefs,
        secretStore: InMemorySecretStore(),
      );
      expect(repo.aiReasoning, AiReasoning.high);
      expect(prefs.containsKey('ai_thinking_mode'), isFalse);
      expect(prefs.containsKey('ai_reasoning_effort'), isFalse);
    });

    test('Disabled thinking mode becomes Auto', () async {
      SharedPreferences.setMockInitialValues({
        'ai_thinking_mode': 'disabled',
        'ai_reasoning_effort': 'low',
      });
      final repo = await SettingsRepository.create(
        prefs: await SharedPreferences.getInstance(),
        secretStore: InMemorySecretStore(),
      );
      expect(repo.aiReasoning, AiReasoning.auto);
    });

    test('Saved provider profiles migrate their legacy fields', () {
      final profile = AiConnectionProfile.fromMap({
        'thinkingMode': 'enabled',
        'reasoningEffort': 'bogus',
      });
      expect(profile.reasoning, 'medium');
      expect(profile.toMap().containsKey('thinkingMode'), isFalse);
      expect(AiConnectionProfile.fromMap({}).reasoning, 'auto');
    });
  });

  group('AiService lifecycle events', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<SettingsRepository> settings() async {
      final repo = SettingsRepository(
        await SharedPreferences.getInstance(),
        InMemorySecretStore(),
      );
      await repo.switchProvider('google-ai-studio');
      await repo.setAiModel('gemini-4-neon');
      await repo.setAiApiKey('k');
      return repo;
    }

    const question = Question(bookId: 1, content: 'Q', answer: ['A']);

    test('Emits started, reasoning progress, then text', () async {
      final client = MockClient(
        (request) async => http.Response(
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'thought': true, 'text': 'hmm'},
                  ],
                },
              },
            ],
          })}\n\n'
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'Answer'},
                  ],
                },
              },
            ],
          })}\n\n',
          200,
        ),
      );
      final service = AiService(await settings(), client: client);
      addTearDown(service.dispose);

      final events = await service
          .streamChatEvents(question: question, history: const [])
          .toList();
      expect(events, [
        isA<AiResponseStarted>(),
        isA<AiReasoningProgress>(),
        const AiTextDelta('Answer'),
      ]);
    });

    test('A mid-stream provider error surfaces as AiRequestException', () {
      final client = MockClient(
        (request) async => http.Response(
          'data: ${jsonEncode({
            'error': {'message': 'Quota exceeded'},
          })}\n\n',
          200,
        ),
      );
      expect(
        () async {
          final service = AiService(await settings(), client: client);
          await service
              .streamChatEvents(question: question, history: const [])
              .toList();
        }(),
        throwsA(
          isA<AiRequestException>().having(
            (e) => e.message,
            'message',
            'Quota exceeded',
          ),
        ),
      );
    });

    test('Failed turns are not sent back to the model', () async {
      late Map<String, dynamic> sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response('data: [DONE]\n\n', 200);
      });
      final service = AiService(await settings(), client: client);
      addTearDown(service.dispose);

      await service
          .streamChatEvents(
            question: question,
            history: const [
              ChatMessage(sessionId: 1, text: 'Hi', isUser: true, timestamp: 1),
              ChatMessage(
                sessionId: 1,
                text: 'The AI request failed: HTTP 500',
                isUser: false,
                timestamp: 2,
                isInterrupted: true,
              ),
              ChatMessage(
                sessionId: 1,
                text: 'Again',
                isUser: true,
                timestamp: 3,
              ),
            ],
          )
          .toList();

      final texts = [
        for (final turn in sent['contents'] as List)
          for (final part in turn['parts'] as List) part['text'],
      ];
      expect(texts, ['Hi', 'Again']);
    });

    test(
      'cancelling a silent stream immediately cancels the upstream response',
      () async {
        var upstreamCancelled = false;
        final body = StreamController<List<int>>(
          onCancel: () {
            upstreamCancelled = true;
          },
        );
        final client = MockClient.streaming(
          (request, _) async => http.StreamedResponse(body.stream, 200),
        );
        final service = AiService(
          await settings(),
          client: client,
          idleTimeout: const Duration(seconds: 60),
        );
        addTearDown(service.dispose);

        final started = Completer<void>();
        final subscription = service
            .streamChatEvents(question: question, history: const [])
            .listen((event) {
              if (event is AiResponseStarted && !started.isCompleted) {
                started.complete();
              }
            });

        await started.future.timeout(const Duration(seconds: 2));
        await subscription.cancel().timeout(const Duration(seconds: 2));
        expect(upstreamCancelled, isTrue);
      },
    );
  });
}
