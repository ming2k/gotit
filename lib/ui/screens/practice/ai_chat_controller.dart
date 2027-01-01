import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/models/chat_message.dart';
import '../../../data/models/question.dart';
import '../../../data/models/user_answer.dart';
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
  final _drafts = <int, String>{};

  String draft(int id) => _drafts[id] ?? '';

  void saveDraft(int id, String text) {
    if (text.isEmpty) {
      _drafts.remove(id);
    } else {
      _drafts[id] = text;
    }
  }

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

  /// Reserves the turn before the first database write, even if the sheet
  /// closes immediately. False means the message never reached history.
  /// The composer can recover it without retrying a different turn.
  Future<bool> send(
    AppLocalizations l10n, {
    String? text,
    UserAnswer? answer,
  }) async {
    final id = _sessionId;
    if (_disposed || busy || id == null || !service.canSendToTutor) {
      return false;
    }
    final consent = service.consent;
    final lastUser = _messages.lastIndexWhere((m) => m.isUser);
    if (text == null && lastUser < 0) return false;
    _stopRequested = false;
    _l10n = l10n;
    _phase = TurnPhase.connecting;
    notifyListeners();
    if (text != null) {
      try {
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
      } catch (_) {
        _phase = TurnPhase.idle;
        if (!_disposed) notifyListeners();
        return false;
      }
    }
    try {
      if (_stopRequested) {
        await _finish(stopped: true);
        return true;
      }
      notifyListeners();
      // A setting can change while the user message is being written.
      // A newer approval in another drawer cannot authorize this turn.
      if (!service.canSendToTutor || consent != service.consent) {
        await _finish(error: l10n.aiConsentChanged);
        return true;
      }
      _subscription = service
          .streamChatEvents(
            question: question,
            history: text == null
                ? _messages.sublist(0, lastUser + 1)
                : List.of(_messages),
            answer: answer,
          )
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
    return true;
  }

  String _errorMessage(Object error) => switch (error) {
    AiConfigurationException() => _l10n.aiKeyMissing,
    AiTimeoutException() => _l10n.aiTimeout,
    AiRequestException(:final message) => _l10n.aiRequestFailedDetail(message),
    _ => _l10n.aiRequestFailed,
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
    final session = _sessionId!;
    final replies = [
      if (partial.isNotEmpty)
        ChatMessage(
          sessionId: session,
          text: stopped ? _l10n.stoppedSuffix(partial) : partial,
          isUser: false,
          timestamp: now,
        ),
      if (error != null)
        ChatMessage(
          sessionId: session,
          text: error,
          isUser: false,
          timestamp: now + 1,
          isInterrupted: true,
        ),
    ];
    try {
      if (replies.isEmpty) return;
      final lastUser = _messages.lastIndexWhere((m) => m.isUser);
      final previous = _messages.skip(lastUser + 1);
      // Preserve the old reply on a failed or stopped regeneration.
      final replace = {
        for (final m in previous)
          if (m.isInterrupted || (!stopped && error == null)) m.id,
      };
      final saved = await repository.saveReply(
        session,
        replies,
        replaceIds: replace,
      );
      _messages.removeWhere((m) => replace.contains(m.id));
      _messages.addAll(saved);
    } catch (_) {
      _messages.add(
        ChatMessage(
          sessionId: session,
          text: _l10n.libraryWriteError,
          isUser: false,
          timestamp: now,
          isInterrupted: true,
        ),
      );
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
