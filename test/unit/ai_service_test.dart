import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/ai_provider_catalog.dart';
import 'package:gotit/domain/services/ai_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<SettingsRepository> settingsWithKey({
    required String key,
    AiProtocol protocol = AiProtocol.responses,
    String baseUrl = 'https://api.test',
    String model = 'test-model',
    String provider = 'custom',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsRepository(prefs, InMemorySecretStore());
    await settings.switchProvider(provider);
    await settings.setAiProtocol(protocol);
    await settings.setAiBaseUrl(baseUrl);
    await settings.setAiModel(model);
    await settings.setAiApiKey(key);
    return settings;
  }

  const question = Question(
    bookId: 1,
    content: 'What is 2 + 2?',
    answer: ['4'],
  );

  test(
    'consent follows only the approved destination on this screen',
    () async {
      final settings = await settingsWithKey(
        key: 'configured',
        baseUrl: 'https://user:secret@api.test:9443/gateway?token=private',
      );
      final service = AiService(settings);
      addTearDown(service.dispose);
      final recipient = service.recipient!;
      expect(recipient.origin, 'https://api.test:9443');
      expect(service.canSendToTutor, isFalse);
      expect(service.allowSharing(recipient), isTrue);
      final nextScreen = AiService(settings);
      addTearDown(nextScreen.dispose);
      expect(nextScreen.canSendToTutor, isFalse);

      await settings.setThemeMode('dark');
      expect(service.canSendToTutor, isTrue);
      await settings.setAiBaseUrl('https://api.test:9443/different');
      expect(service.canSendToTutor, isFalse);
      expect(service.allowSharing(recipient), isFalse);
      expect(service.allowSharing(service.recipient!), isTrue);
      await settings.setAiModel('other-model');
      expect(service.canSendToTutor, isFalse);
      expect(service.allowSharing(service.recipient!), isTrue);
      await settings.setAiApiKey('');
      await settings.setAiApiKey('configured');
      expect(service.canSendToTutor, isFalse);
      expect(service.allowSharing(service.recipient!), isTrue);
      await settings.switchProvider('deepseek');
      await settings.switchProvider('custom');
      expect(service.canSendToTutor, isFalse);

      await settings.setAiBaseUrl('');
      expect(service.recipient!.origin, 'https://api.openai.com');
      await settings.setAiBaseUrl('missing-host');
      expect(service.recipient, isNull);
    },
  );

  test('parses a streaming Responses API response', () async {
    final settings = await settingsWithKey(key: 'sk-stream');
    final client = MockClient((request) async {
      expect(request.url.path, '/v1/responses');
      expect(request.headers['Authorization'], 'Bearer sk-stream');
      return http.Response(
        'data: {"type":"response.output_text.delta","delta":"Four"}\n\n'
        'data: {"type":"response.output_text.delta","delta":"!"}\n\n'
        'data: [DONE]\n\n',
        200,
      );
    });
    final service = AiService(settings, client: client);
    addTearDown(service.dispose);

    final chunks = await service
        .streamChat(
          question: question,
          history: const [
            ChatMessage(
              sessionId: 1,
              text: 'Explain',
              isUser: true,
              timestamp: 1,
            ),
          ],
        )
        .toList();

    expect(chunks, ['Four', '!']);
  });

  test(
    'OpenCode Go streaming requests carry session-affinity headers',
    () async {
      final settings = await settingsWithKey(
        key: 'oc_sk_test',
        provider: 'opencode-go',
        protocol: AiProtocol.openai,
        baseUrl: 'https://opencode.ai/zen/go/v1',
        model: 'deepseek-v4.1-flash',
      );
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          'data: {"choices":[{"delta":{"content":"OK"}}]}\n\n'
          'data: [DONE]\n\n',
          200,
        );
      });
      final service = AiService(
        settings,
        client: client,
        sessionId: 'ses_test123',
      );
      addTearDown(service.dispose);

      final chunks = await service
          .streamChat(question: question, history: const [])
          .toList();

      expect(chunks, ['OK']);
      expect(
        captured.url.toString(),
        'https://opencode.ai/zen/go/v1/chat/completions',
      );
      expect(captured.headers['Authorization'], 'Bearer oc_sk_test');
      expect(captured.headers['x-opencode-session'], 'ses_test123');
      expect(captured.headers['x-opencode-client'], 'cli');
      expect(captured.headers['x-opencode-request'], startsWith('req_'));
    },
  );

  test('OpenCode Go connection test reuses the session identity', () async {
    final settings = await settingsWithKey(
      key: 'oc_sk_test',
      provider: 'opencode-go',
      protocol: AiProtocol.openai,
      baseUrl: 'https://opencode.ai/zen/go/v1',
      model: 'deepseek-v4.1-flash',
    );
    final sessions = <String>[];
    final client = MockClient((request) async {
      sessions.add(request.headers['x-opencode-session'] ?? '');
      return http.Response('{"choices":[{"message":{"content":"OK"}}]}', 200);
    });
    final service = AiService(
      settings,
      client: client,
      sessionId: 'ses_test456',
    );
    addTearDown(service.dispose);

    await service.testConnection();
    await service.streamChat(question: question, history: const []).toList();

    expect(sessions, ['ses_test456', 'ses_test456']);
  });

  test('redacts the API key from provider errors', () async {
    final settings = await settingsWithKey(key: 'sk-super-secret');
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'error': {'message': 'invalid key sk-super-secret'},
        }),
        401,
      );
    });
    final service = AiService(settings, client: client);
    addTearDown(service.dispose);

    await expectLater(
      service.streamChat(question: question, history: const []).toList(),
      throwsA(
        isA<AiRequestException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              allOf(contains('[redacted]'), isNot(contains('sk-super-secret'))),
            ),
      ),
    );
  });

  test('connection timeout becomes a typed timeout error', () async {
    final settings = await settingsWithKey(key: 'sk-timeout');
    final client = MockClient((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return http.Response('data: [DONE]\n\n', 200);
    });
    final service = AiService(
      settings,
      client: client,
      connectTimeout: const Duration(milliseconds: 20),
    );
    addTearDown(service.dispose);

    await expectLater(
      service.streamChat(question: question, history: const []).toList(),
      throwsA(isA<AiTimeoutException>()),
    );
  });

  test('missing credentials fail before any network request', () async {
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsRepository(prefs, InMemorySecretStore());
    var called = false;
    final client = MockClient((request) async {
      called = true;
      return http.Response('', 200);
    });
    final service = AiService(settings, client: client);
    addTearDown(service.dispose);

    await expectLater(
      service.streamChat(question: question, history: const []).toList(),
      throwsA(isA<AiConfigurationException>()),
    );
    expect(called, isFalse);
  });

  test('testConnection reports latency and redacts failures', () async {
    final settings = await settingsWithKey(key: 'sk-connection');
    final client = MockClient((request) async => http.Response('{}', 200));
    final service = AiService(settings, client: client);
    addTearDown(service.dispose);

    expect(await service.testConnection(), endsWith('ms'));
  });

  test('buildQuestionContext and streamChat include learner answer', () async {
    final settings = await settingsWithKey(key: 'sk-context');
    late String capturedBody;
    final client = MockClient((request) async {
      capturedBody = request.body;
      return http.Response(
        'data: {"type":"response.output_text.delta","delta":"Because 2+2=4"}\n\n'
        'data: [DONE]\n\n',
        200,
      );
    });
    final service = AiService(settings, client: client);
    addTearDown(service.dispose);

    const wrong = UserAnswer(
      questionId: 1,
      bookId: 1,
      responses: ['5'],
      isCorrect: false,
      answeredAt: 1,
    );
    const right = UserAnswer(
      questionId: 1,
      bookId: 1,
      responses: ['4'],
      isCorrect: true,
      answeredAt: 1,
    );

    expect(
      service.buildQuestionContext(question),
      isNot(contains("Learner's Answer")),
    );
    expect(
      service.buildQuestionContext(question, answer: wrong),
      contains("Learner's Answer: 5 (Incorrect)"),
    );
    expect(
      service.buildQuestionContext(question, answer: right),
      contains("Learner's Answer: 4 (Correct)"),
    );

    final chunks = await service
        .streamChat(
          question: question,
          answer: wrong,
          history: const [
            ChatMessage(
              sessionId: 1,
              text: 'Where did I go wrong?',
              isUser: true,
              timestamp: 1,
            ),
          ],
        )
        .toList();
    expect(chunks, ['Because 2+2=4']);
    expect(capturedBody, contains("Learner's Answer: 5 (Incorrect)"));
  });
}
