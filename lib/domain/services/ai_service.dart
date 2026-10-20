import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../data/models/chat_message.dart';
import '../../data/models/question.dart';
import '../../data/repositories/settings_repository.dart';
import 'ai_provider_catalog.dart';

class AiService {
  final SettingsRepository _settings;
  final http.Client _client;

  AiService(this._settings, [http.Client? client])
      : _client = client ?? http.Client();

  bool get isConfigured => _settings.aiApiKey.trim().isNotEmpty;

  String buildQuestionContext(Question question) {
    final buffer = StringBuffer();
    if (_settings.aiContextIncludeStem && question.content.isNotEmpty) {
      buffer.writeln('Question:');
      buffer.writeln(question.content);
      if (question.parentContent != null && question.parentContent!.isNotEmpty) {
        buffer.writeln('\nContext/Passage:');
        buffer.writeln(question.parentContent);
      }
    }

    if (_settings.aiContextIncludeOptions && question.choices.isNotEmpty) {
      buffer.writeln('\nChoices:');
      for (final c in question.choices) {
        buffer.writeln('${c.key}: ${c.content}');
      }
    }

    if (_settings.aiContextIncludeAnswer && question.answer.isNotEmpty) {
      buffer.writeln('\nCorrect Answer: ${question.answer}');
    }

    if (_settings.aiContextIncludeExplanation &&
        question.explanation.isNotEmpty) {
      buffer.writeln('\nOfficial Explanation:');
      buffer.writeln(question.explanation);
    }

    return buffer.toString().trim();
  }

  Stream<String> streamChat({
    required Question question,
    required List<ChatMessage> history,
  }) async* {
    final providerId = _settings.aiProvider;
    final scheme = AiProviderCatalog.resolve(providerId);
    final model = _settings.aiModel;
    final apiKey = _settings.aiApiKey.trim();
    final systemPrompt = _settings.aiSystemPrompt.trim();
    final context = buildQuestionContext(question);

    if (apiKey.isEmpty) {
      throw Exception('API Key is not configured. Please configure it in Settings.');
    }

    if (scheme.protocol == AiProtocol.gemini) {
      yield* _streamGemini(
        scheme: scheme,
        model: model,
        apiKey: apiKey,
        systemPrompt: systemPrompt,
        context: context,
        history: history,
      );
    } else {
      yield* _streamOpenAi(
        scheme: scheme,
        model: model,
        apiKey: apiKey,
        systemPrompt: systemPrompt,
        context: context,
        history: history,
      );
    }
  }

  Stream<String> _streamOpenAi({
    required AiSchemeDef scheme,
    required String model,
    required String apiKey,
    required String systemPrompt,
    required String context,
    required List<ChatMessage> history,
  }) async* {
    String baseUrl = _settings.aiBaseUrl.trim();
    if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);

    final String endpoint;
    if (scheme.usesCustomHost && baseUrl.isNotEmpty) {
      endpoint = '$baseUrl/v1/chat/completions';
    } else {
      endpoint = 'https://api.openai.com/v1/chat/completions';
    }

    final messages = <Map<String, String>>[
      {
        'role': 'system',
        'content': '$systemPrompt\n\nStudy Context:\n$context',
      },
    ];

    for (final m in history) {
      messages.add({
        'role': m.isUser ? 'user' : 'assistant',
        'content': m.text,
      });
    }

    final requestBody = jsonEncode({
      'model': model,
      'stream': true,
      'messages': messages,
    });

    final request = http.Request('POST', Uri.parse(endpoint))
      ..headers['Authorization'] = 'Bearer $apiKey'
      ..headers['Content-Type'] = 'application/json'
      ..body = requestBody;

    final streamedResponse = await _client.send(request);

    if (streamedResponse.statusCode != 200) {
      final errorText = await streamedResponse.stream.bytesToString();
      throw Exception('AI request failed (${streamedResponse.statusCode}): $errorText');
    }

    final lineStream = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lineStream) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final dataContent = trimmed.substring(5).trim();
      if (dataContent == '[DONE]') break;

      try {
        final decoded = jsonDecode(dataContent) as Map<String, dynamic>;
        final choices = decoded['choices'] as List?;
        if (choices != null && choices.isNotEmpty) {
          final first = choices.first as Map<String, dynamic>;
          final delta = first['delta'] as Map<String, dynamic>?;
          final content = delta?['content'] as String?;
          if (content != null && content.isNotEmpty) {
            yield content;
          }
        }
      } catch (_) {}
    }
  }

  Stream<String> _streamGemini({
    required AiSchemeDef scheme,
    required String model,
    required String apiKey,
    required String systemPrompt,
    required String context,
    required List<ChatMessage> history,
  }) async* {
    String baseUrl = _settings.aiBaseUrl.trim();
    if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);

    final String host = (scheme.usesCustomHost && baseUrl.isNotEmpty)
        ? baseUrl
        : 'https://generativelanguage.googleapis.com';

    final endpoint = '$host/v1beta/models/$model:streamGenerateContent?alt=sse';

    final contents = <Map<String, dynamic>>[];

    // Include context in first prompt
    final firstUserPrompt = 'System Instructions:\n$systemPrompt\n\nStudy Context:\n$context';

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

    final requestBody = jsonEncode({'contents': contents});

    final request = http.Request('POST', Uri.parse(endpoint))
      ..headers['x-goog-api-key'] = apiKey
      ..headers['Content-Type'] = 'application/json'
      ..body = requestBody;

    final streamedResponse = await _client.send(request);

    if (streamedResponse.statusCode != 200) {
      final errorText = await streamedResponse.stream.bytesToString();
      throw Exception('AI request failed (${streamedResponse.statusCode}): $errorText');
    }

    final lineStream = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lineStream) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final dataContent = trimmed.substring(5).trim();

      try {
        final decoded = jsonDecode(dataContent) as Map<String, dynamic>;
        final candidates = decoded['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final first = candidates.first as Map<String, dynamic>;
          final content = first['content'] as Map<String, dynamic>?;
          final parts = content?['parts'] as List?;
          if (parts != null && parts.isNotEmpty) {
            for (final p in parts) {
              final text = (p as Map<String, dynamic>)['text'] as String?;
              if (text != null && text.isNotEmpty) {
                yield text;
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  void dispose() {
    _client.close();
  }
}
