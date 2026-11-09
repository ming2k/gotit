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

    if (_settings.aiContextIncludeAnswer && question.hasAnswer) {
      buffer.writeln('\nCorrect Answer: ${question.answerLabel}');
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
    final providerDef = AiProviderCatalog.resolve(_settings.aiProvider);
    final protocol = _settings.aiProtocol;
    final model = _settings.aiModel;
    final apiKey = _settings.aiApiKey.trim();
    final systemPrompt = _settings.aiSystemPrompt.trim();
    final context = buildQuestionContext(question);

    if (apiKey.isEmpty) {
      throw Exception('API Key is not configured. Please configure it in Settings.');
    }

    String baseUrl = _settings.aiBaseUrl.trim();
    if (baseUrl.isEmpty) {
      baseUrl = providerDef.defaultBaseUrl;
    }
    if (baseUrl.endsWith('/')) baseUrl = baseUrl.substring(0, baseUrl.length - 1);

    final endpoint = protocol.buildStreamEndpoint(baseUrl: baseUrl, model: model);
    final headers = protocol.buildHeaders(apiKey);
    final body = protocol.buildStreamRequestBody(
      model: model,
      systemPrompt: systemPrompt,
      context: context,
      history: history,
      thinkingMode: _settings.aiThinkingMode,
      reasoningEffort: _settings.aiReasoningEffort,
    );

    final request = http.Request('POST', Uri.parse(endpoint))
      ..headers.addAll(headers)
      ..body = body;

    final streamedResponse = await _client.send(request);

    if (streamedResponse.statusCode != 200) {
      final errorText = await streamedResponse.stream.bytesToString();
      String errorMsg = errorText;
      try {
        final decoded = jsonDecode(errorText);
        if (decoded is Map && decoded['error'] != null) {
          final err = decoded['error'];
          errorMsg = err is Map ? (err['message'] ?? errorText) : err.toString();
        }
      } catch (_) {}
      throw Exception('AI request failed (${streamedResponse.statusCode}): $errorMsg');
    }

    final lineStream = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lineStream) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('data:')) continue;
      final dataContent = trimmed.substring(5).trim();
      if (dataContent == '[DONE]') break;

      for (final text in protocol.parseSseDataChunk(dataContent)) {
        yield text;
      }
    }
  }

  Future<String> testConnection({
    String? apiKey,
    String? baseUrl,
    String? providerId,
    AiProtocol? protocol,
    String? model,
  }) async {
    final effectiveProviderId = providerId ?? _settings.aiProvider;
    final providerDef = AiProviderCatalog.resolve(effectiveProviderId);
    final effectiveProtocol = protocol ?? _settings.aiProtocol;
    final effectiveModel = model ?? _settings.aiModel;
    final effectiveApiKey = (apiKey ?? _settings.aiApiKey).trim();
    String effectiveBaseUrl = (baseUrl ?? _settings.aiBaseUrl).trim();
    if (effectiveBaseUrl.isEmpty) {
      effectiveBaseUrl = providerDef.defaultBaseUrl;
    }
    if (effectiveBaseUrl.endsWith('/')) {
      effectiveBaseUrl = effectiveBaseUrl.substring(0, effectiveBaseUrl.length - 1);
    }

    if (effectiveApiKey.isEmpty) {
      throw Exception('API Key is empty. Please enter an API key.');
    }

    final endpoint = effectiveProtocol.buildTestEndpoint(
      baseUrl: effectiveBaseUrl,
      model: effectiveModel,
    );
    final headers = effectiveProtocol.buildHeaders(effectiveApiKey);
    final body = effectiveProtocol.buildTestRequestBody(effectiveModel);

    final stopwatch = Stopwatch()..start();
    final response = await _client
        .post(
          Uri.parse(endpoint),
          headers: headers,
          body: body,
        )
        .timeout(const Duration(seconds: 15));
    stopwatch.stop();

    if (response.statusCode != 200) {
      String errorMsg = 'HTTP ${response.statusCode}';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['error'] != null) {
          final err = decoded['error'];
          errorMsg = err is Map ? (err['message'] ?? errorMsg) : err.toString();
        }
      } catch (_) {}
      throw Exception(errorMsg);
    }
    return '${stopwatch.elapsedMilliseconds}ms';
  }

  void dispose() {
    _client.close();
  }
}
