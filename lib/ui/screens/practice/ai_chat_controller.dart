import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/models/chat_message.dart';
import '../../../data/models/question.dart';
import '../../../data/repositories/chat_repository.dart';
import '../../../domain/services/ai_provider_catalog.dart';
import '../../../domain/services/ai_service.dart';
import '../../../l10n/l10n.dart';

enum TurnPhase { idle, connecting, reasoning, writing }

/// Owned by the practice screen for one question, across drawer mounts.
class AiChatController extends ChangeNotifier {
  AiChatController(this.question, this.repository, this.service);

  final Question question;
  final ChatRepository repository;
  final AiService service;
  final _buffer = StringBuffer();
  StreamSubscription<AiStreamEvent>? _subscription;
  late AppLocalizations _l10n;
  bool _disposed = false;
  bool _finishing = false;
  bool _stopRequested = false;
  int? _sessionId;
  int? get sessionId => _sessionId;
  List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => _messages;
  TurnPhase _phase = TurnPhase.idle;
  TurnPhase get phase => _phase;
  bool get busy => _phase != TurnPhase.idle;
  String get delta => _buffer.toString();

  Future<void> select(int id) async {
    if (busy || _disposed) return;
    _sessionId = id;
    _messages = [];
    final history = await repository.getChatHistory(id);
    if (!_disposed && _sessionId == id && !busy) _messages = history;
  }

  // Reserve the turn before the first database write, even if the sheet
  // is dismissed immediately after the tap.
  Future<void> send(AppLocalizations l10n, {String? text}) async {
    final id = _sessionId;
    if (_disposed || busy || id == null || !service.isConfigured) return;
    final lastUser = _messages.lastIndexWhere((m) => m.isUser);
    if (text == null && lastUser < 0) return;
    _stopRequested = false;
    _l10n = l10n;
    _phase = TurnPhase.connecting;
    notifyListeners();
    try {
      if (text != null) {
        _messages.add(
          await repository.saveMessage(
            ChatMessage(
              sessionId: id,
              text: text,
              isUser: true,
              timestamp: DateTime.now().millisecondsSinceEpoch,
            ),
          ),
        );
      } else {
        for (final message in _messages.skip(lastUser + 1)) {
          await repository.deleteMessage(message.id);
        }
        _messages.removeRange(lastUser + 1, _messages.length);
      }
      if (_stopRequested) {
        await _finish(stopped: true);
        return;
      }
      notifyListeners();
      _subscription = service
          .streamChatEvents(question: question, history: List.of(_messages))
          .listen(
            _onEvent,
            onError: (Object error) => _finish(error: _errorMessage(error)),
            onDone: () =>
                _finish(error: _buffer.isEmpty ? l10n.aiEmptyResponse : null),
            cancelOnError: true,
          );
    } catch (error) {
      if (!_disposed) await _finish(error: _errorMessage(error));
    }
  }

  String _errorMessage(Object error) => switch (error) {
    AiConfigurationException() => _l10n.aiKeyMissing,
    AiTimeoutException() => _l10n.aiTimeout,
    AiRequestException(:final message) => _l10n.aiRequestFailedDetail(message),
    _ => _l10n.aiError('$error'),
  };

  void _onEvent(AiStreamEvent event) {
    switch (event) {
      case AiResponseStarted():
        _phase = service.modelReasons ? TurnPhase.reasoning : TurnPhase.writing;
      case AiReasoningProgress():
        if (_buffer.isNotEmpty || _phase == TurnPhase.reasoning) return;
        _phase = TurnPhase.reasoning;
      case AiTextDelta(:final text):
        _buffer.write(text);
        _phase = TurnPhase.writing;
      case AiStreamFailure():
        return; // Converted to a stream error by AiService.
    }
    notifyListeners();
  }

  Future<void> stop() async {
    if (!busy || _finishing) return;
    // Keep the session locked until pending history writes have settled.
    _stopRequested = true;
    if (_subscription != null) await _finish(stopped: true);
  }

  Future<void> _finish({bool stopped = false, String? error}) async {
    if (!busy || _finishing) return;
    _finishing = true;
    if (stopped) unawaited(_subscription?.cancel());
    _subscription = null;
    final partial = delta;
    final now = DateTime.now().millisecondsSinceEpoch;
    final saved = <ChatMessage>[];
    try {
      if (partial.isNotEmpty) {
        saved.add(
          await repository.saveMessage(
            ChatMessage(
              sessionId: _sessionId!,
              text: stopped ? _l10n.stoppedSuffix(partial) : partial,
              isUser: false,
              timestamp: now,
            ),
          ),
        );
      }
      if (error != null) {
        saved.add(
          await repository.saveMessage(
            ChatMessage(
              sessionId: _sessionId!,
              text: error,
              isUser: false,
              timestamp: now + 1,
              isInterrupted: true,
            ),
          ),
        );
      }
      _messages.addAll(saved);
    } finally {
      _buffer.clear();
      _phase = TurnPhase.idle;
      _finishing = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}
