import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:http/http.dart' as http;

import '../../data/models/ai_quick_prompt.dart';
import '../../data/models/chat_message.dart';
import '../../data/models/question.dart';
import '../../data/models/user_answer.dart';
import '../../data/repositories/settings_repository.dart';
import 'ai_provider_catalog.dart';

class AiException implements Exception {
  final String message;

  const AiException(this.message);

  @override
  String toString() => message;
}

class AiConfigurationException extends AiException {
  const AiConfigurationException(super.message);
}

class AiRequestException extends AiException {
  final int? statusCode;

  const AiRequestException(super.message, {this.statusCode});
}

class AiTimeoutException extends AiException {
  const AiTimeoutException(super.message);
}

/// Show the network origin only. Custom gateway paths, user info and query
/// parameters may be private, but a change to any of them invalidates consent.
final class AiTutorRecipient {
  const AiTutorRecipient._(this.provider, this.origin, this._route);

  final String provider;
  final String origin;
  final Digest _route;
}

/// Streaming AI client with explicit ownership, timeouts, and cancellation.
///
/// A production instance creates one [http.Client] per request and closes it in
/// a `finally` block. An injected client is reused (for tests) and is closed by
/// [dispose].
class AiService {
  final SettingsRepository _settings;
  final http.Client? _injectedClient;
  final Duration connectTimeout;
  final Duration idleTimeout;

  /// Stable routing identity for the lifetime of this service instance.
  ///
  /// Relay channels such as OpenCode Go pin a conversation to one upstream
  /// backend; the identifier must survive across turns but never needs to be
  /// persisted (a new practice session starts a fresh affinity).
  final String _sessionId;

  AiService(
    this._settings, {
    http.Client? client,
    String? sessionId,
    this.connectTimeout = const Duration(seconds: 20),
    this.idleTimeout = const Duration(seconds: 120),
  }) : _injectedClient = client,
       _sessionId = sessionId ?? _newSessionId();

  static final Random _random = Random.secure();

  static String _randomHex(int bytes) {
    final buffer = StringBuffer();
    for (var i = 0; i < bytes; i++) {
      buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  static String _newSessionId() => 'ses_${_randomHex(16)}';

  static String _newRequestId() => 'req_${_randomHex(12)}';

  Map<String, String> _buildHeaders({
    required AiProviderDef provider,
    required AiProtocol protocol,
    required String apiKey,
  }) {
    return provider.buildHeaders(
      protocol: protocol,
      apiKey: apiKey,
      sessionId: _sessionId,
      requestId: _newRequestId(),
    );
  }

  bool get isConfigured => _settings.aiApiKey.trim().isNotEmpty;

  /// A secure-store write may complete after the settings route is popped.
  Listenable get configurationChanges => _settings;

  /// Human-readable name of the model the next request will use.
  String get modelDisplayName => AiProviderCatalog.modelDisplayFor(
    _settings.aiProvider,
    _settings.aiModel,
  );

  /// Human-readable name of the provider the next request will be sent to.
  String get providerDisplayName =>
      AiProviderCatalog.providerName(_settings.aiProvider);

  String _streamEndpoint() {
    var baseUrl = _settings.aiBaseUrl.trim();
    if (baseUrl.isEmpty) {
      baseUrl = AiProviderCatalog.resolve(_settings.aiProvider).defaultBaseUrl;
    }
    if (baseUrl.endsWith('/')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - 1);
    }
    return _settings.aiProtocol.buildStreamEndpoint(
      baseUrl: baseUrl,
      model: _settings.aiModel,
    );
  }

  AiTutorRecipient? get recipient {
    if (!isConfigured) return null;
    final endpoint = Uri.tryParse(_streamEndpoint());
    if (endpoint == null ||
        endpoint.host.isEmpty ||
        (endpoint.scheme != 'https' && endpoint.scheme != 'http')) {
      return null;
    }
    final route = jsonEncode([
      _settings.aiProvider,
      _settings.aiModel,
      _settings.aiProtocol.id,
      endpoint.toString(),
    ]);
    return AiTutorRecipient._(
      providerDisplayName,
      endpoint.origin,
      sha256.convert(utf8.encode(route)),
    );
  }

  // One practice or test review screen owns this service across all its
  // questions. Never persist consent or infer it from a saved API key.
  AiTutorRecipient? _consent;
  AiTutorRecipient? get consent => _consent;
  bool get canSendToTutor =>
      _consent != null && _consent!._route == recipient?._route;

  bool allowSharing(AiTutorRecipient shown) {
    if (shown._route != recipient?._route) return false;
    if (_consent == null) _settings.addListener(_checkConsent);
    _consent = shown;
    return true;
  }

  void _checkConsent() {
    if (!canSendToTutor) revokeSharing();
  }

  void revokeSharing() {
    if (_consent == null) return;
    _consent = null;
    _settings.removeListener(_checkConsent);
  }

  List<AiQuickPrompt> get quickPrompts => _settings.aiQuickPrompts;

  bool get includesStem => _settings.aiContextIncludeStem;

  String buildQuestionContext(Question question, {UserAnswer? answer}) {
    final buffer = StringBuffer();
    if (includesStem && question.content.isNotEmpty) {
      buffer.writeln('Question:');
      buffer.writeln(question.displayStem);
      if (question.parentContent != null &&
          question.parentContent!.isNotEmpty) {
        buffer.writeln('\nContext/Passage:');
        buffer.writeln(question.displayPassage);
      }
    }

    if (_settings.aiContextIncludeOptions && question.choices.isNotEmpty) {
      buffer.writeln('\nChoices:');
      for (final choice in question.choices) {
        buffer.writeln('${choice.key}: ${choice.content}');
      }
    }

    if (answer != null && answer.responses.isNotEmpty) {
      final outcome = switch (answer.isCorrect) {
        true => ' (Correct)',
        false => ' (Incorrect)',
        null => '',
      };
      buffer.writeln("\nLearner's Answer: ${answer.responseLabel}$outcome");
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

  /// Whether the active model reasons, per [AiProviderCatalog.supportsReasoning].
  bool get modelReasons => AiProviderCatalog.supportsReasoning(
    _settings.aiProvider,
    _settings.aiModel,
  );

  /// The answer text only. See [streamChatEvents] for lifecycle events.
  Stream<String> streamChat({
    required Question question,
    required List<ChatMessage> history,
    UserAnswer? answer,
  }) async* {
    await for (final event in streamChatEvents(
      question: question,
      history: history,
      answer: answer,
    )) {
      if (event is AiTextDelta) yield event.text;
    }
  }

  /// Streams one tutor turn as typed lifecycle events:
  /// [AiResponseStarted] once the provider accepts the request, then any mix
  /// of [AiReasoningProgress] and [AiTextDelta]. Failures, including an
  /// [AiStreamFailure] reported mid-stream, surface as typed [AiException]s.
  ///
  /// Built on a [StreamController] so cancelling the subscription closes the
  /// production [http.Client] and drops the upstream connection immediately,
  /// even while the model is silent during reasoning (ADR-0020).
  ///
  /// Messages flagged `isInterrupted` (failed turns) are not sent back to the
  /// model, so an error text never becomes part of the conversation.
  Stream<AiStreamEvent> streamChatEvents({
    required Question question,
    required List<ChatMessage> history,
    UserAnswer? answer,
  }) {
    late final StreamController<AiStreamEvent> controller;
    StreamSubscription<String>? lineSubscription;
    Completer<void>? streamDone;
    http.Client? ownedClient;
    var cancelled = false;

    void completeDone() {
      final done = streamDone;
      if (done != null && !done.isCompleted) {
        done.complete();
      }
    }

    void closeOwnedClient() {
      final client = ownedClient;
      ownedClient = null;
      client?.close();
    }

    Future<void> run() async {
      final providerDef = AiProviderCatalog.resolve(_settings.aiProvider);
      final protocol = _settings.aiProtocol;
      final model = _settings.aiModel;
      final apiKey = _settings.aiApiKey.trim();
      final systemPrompt = _settings.aiSystemPrompt.trim();
      final context = buildQuestionContext(question, answer: answer);

      if (apiKey.isEmpty) {
        controller.addError(
          const AiConfigurationException(
            'API Key is not configured. Please configure it in Settings.',
          ),
        );
        await controller.close();
        return;
      }

      final endpoint = _streamEndpoint();
      final headers = _buildHeaders(
        provider: providerDef,
        protocol: protocol,
        apiKey: apiKey,
      );
      final body = protocol.buildStreamRequestBody(
        model: model,
        systemPrompt: systemPrompt,
        context: context,
        history: [
          for (final m in history)
            if (!m.isInterrupted) m,
        ],
        reasoning: AiProviderCatalog.effectiveReasoning(
          providerDef.id,
          model,
          _settings.aiReasoning,
        ),
        modelReasons: modelReasons,
      );

      final request = http.Request('POST', Uri.parse(endpoint))
        ..followRedirects = false
        ..headers.addAll(headers)
        ..body = body;

      final client = _injectedClient ?? (ownedClient = http.Client());
      try {
        final http.StreamedResponse response;
        try {
          response = await client.send(request).timeout(connectTimeout);
        } on TimeoutException {
          if (!cancelled) {
            controller.addError(
              const AiTimeoutException(
                'The AI provider did not respond in time. Check your network and try again.',
              ),
            );
          }
          return;
        } on http.ClientException catch (error) {
          if (!cancelled) {
            controller.addError(
              AiRequestException(_redact(error.message, apiKey)),
            );
          }
          return;
        }

        if (cancelled) return;

        if (response.statusCode != 200) {
          final errorText = await response.stream.bytesToString().timeout(
            const Duration(seconds: 15),
          );
          if (!cancelled) {
            controller.addError(
              AiRequestException(
                _providerError(response.statusCode, errorText, apiKey),
                statusCode: response.statusCode,
              ),
            );
          }
          return;
        }

        controller.add(const AiResponseStarted());

        final lineStream = response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .timeout(idleTimeout);

        final done = Completer<void>();
        streamDone = done;
        lineSubscription = lineStream.listen(
          (line) {
            if (cancelled || done.isCompleted) return;
            final trimmed = line.trim();
            if (!trimmed.startsWith('data:')) return;
            final dataContent = trimmed.substring(5).trim();
            if (dataContent == '[DONE]') {
              completeDone();
              return;
            }
            for (final event in protocol.parseSseEvents(dataContent)) {
              if (event is AiStreamFailure) {
                controller.addError(
                  AiRequestException(_redact(event.message, apiKey)),
                );
                completeDone();
                return;
              }
              controller.add(event);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!cancelled && !done.isCompleted) {
              if (error is TimeoutException) {
                controller.addError(
                  const AiTimeoutException(
                    'The AI response stalled. The partial answer was kept so you can retry.',
                  ),
                  stack,
                );
              } else if (error is http.ClientException) {
                controller.addError(
                  AiRequestException(_redact(error.message, apiKey)),
                  stack,
                );
              } else {
                controller.addError(error, stack);
              }
            }
            completeDone();
          },
          onDone: completeDone,
          cancelOnError: true,
        );

        await done.future;
      } catch (error, stack) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(error, stack);
        }
      } finally {
        final sub = lineSubscription;
        lineSubscription = null;
        if (sub != null) {
          unawaited(sub.cancel());
        }
        closeOwnedClient();
        if (!controller.isClosed) {
          await controller.close();
        }
      }
    }

    controller = StreamController<AiStreamEvent>(
      onListen: () {
        unawaited(run());
      },
      onCancel: () async {
        cancelled = true;
        final sub = lineSubscription;
        lineSubscription = null;
        completeDone();
        closeOwnedClient();
        if (sub != null) {
          await sub.cancel();
        }
      },
    );

    return controller.stream;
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
      effectiveBaseUrl = effectiveBaseUrl.substring(
        0,
        effectiveBaseUrl.length - 1,
      );
    }

    if (effectiveApiKey.isEmpty) {
      throw const AiConfigurationException(
        'API Key is empty. Please enter an API key.',
      );
    }

    final endpoint = effectiveProtocol.buildTestEndpoint(
      baseUrl: effectiveBaseUrl,
      model: effectiveModel,
    );
    final headers = _buildHeaders(
      provider: providerDef,
      protocol: effectiveProtocol,
      apiKey: effectiveApiKey,
    );
    final body = effectiveProtocol.buildTestRequestBody(effectiveModel);

    final client = _injectedClient ?? http.Client();
    final stopwatch = Stopwatch()..start();
    try {
      final response = await client
          .post(Uri.parse(endpoint), headers: headers, body: body)
          .timeout(const Duration(seconds: 15));
      stopwatch.stop();

      if (response.statusCode != 200) {
        throw AiRequestException(
          _providerError(response.statusCode, response.body, effectiveApiKey),
          statusCode: response.statusCode,
        );
      }
      return '${stopwatch.elapsedMilliseconds}ms';
    } on TimeoutException {
      throw const AiTimeoutException(
        'The connection test timed out. Check your network and endpoint.',
      );
    } on http.ClientException catch (error) {
      throw AiRequestException(_redact(error.message, effectiveApiKey));
    } finally {
      if (_injectedClient == null) {
        client.close();
      }
    }
  }

  String _providerError(int statusCode, String body, String apiKey) {
    var message = body;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] != null) {
        final error = decoded['error'];
        message = error is Map
            ? (error['message'] ?? body).toString()
            : error.toString();
      }
    } catch (_) {}

    if (message.length > 500) {
      message = '${message.substring(0, 500)}…';
    }
    return _redact('HTTP $statusCode: $message', apiKey);
  }

  String _redact(String input, String apiKey) {
    if (apiKey.isEmpty) return input;
    return input.replaceAll(apiKey, '[redacted]');
  }

  void dispose() {
    revokeSharing();
    _injectedClient?.close();
  }
}
