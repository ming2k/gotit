import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../data/models/chat_message.dart';
import '../../../../data/models/question.dart';
import '../../../../data/repositories/chat_repository.dart';
import '../../../../domain/services/ai_service.dart';
import '../../../../domain/services/ai_provider_catalog.dart';
import '../../../common/confirmation_dialog.dart';
import '../../../common/markdown_view.dart';
import '../../settings/ai_tutor_settings_screen.dart';
import '../../../../l10n/l10n.dart';

class AiChatDrawer extends StatefulWidget {
  final Question question;
  final ChatRepository chatRepository;
  final AiService aiService;

  const AiChatDrawer({
    super.key,
    required this.question,
    required this.chatRepository,
    required this.aiService,
  });

  @override
  State<AiChatDrawer> createState() => _AiChatDrawerState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('questionId', question.id));
  }
}

/// Where the in-flight tutor turn is. `idle` means no request is running.
enum _TurnPhase { idle, connecting, reasoning, writing }

class _AiChatDrawerState extends State<AiChatDrawer> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final _drafts = <int, String>{};
  List<ChatSession> _sessions = [];
  ChatSession? _currentSession;
  List<ChatMessage> _messages = [];
  bool _isDetachedFromBottom = false;

  // ── In-flight turn ──
  _TurnPhase _phase = _TurnPhase.idle;
  StreamSubscription<AiStreamEvent>? _streamSub;

  /// Session the in-flight turn belongs to; replies are saved there even if
  /// the visible session were to change.
  int? _turnSessionId;
  final StringBuffer _turnBuffer = StringBuffer();
  String _streamingDelta = '';

  bool get _isLoading => _phase != _TurnPhase.idle;

  /// Cached for stream callbacks and [dispose], which may run when the
  /// context can no longer look up inherited widgets.
  late AppLocalizations _l10n;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _l10n = context.l10n;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadSessions();
  }

  @override
  void dispose() {
    // Closing the drawer mid-answer keeps what arrived, marked as stopped.
    if (_isLoading) {
      _streamSub?.cancel();
      _persistStopped();
    }
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.offset;
    final atBottom = (maxScroll - currentScroll).abs() < 40;

    if (atBottom && _isDetachedFromBottom) {
      setState(() => _isDetachedFromBottom = false);
    } else if (!atBottom && !_isDetachedFromBottom) {
      setState(() => _isDetachedFromBottom = true);
    }
  }

  Future<void> _loadSessions() async {
    final sessions = await widget.chatRepository.getChatSessions(
      widget.question.id,
    );
    if (!mounted) return;

    if (sessions.isEmpty) {
      final initialSession = await widget.chatRepository.createSession(
        widget.question.id,
        context.l10n.questionExplanation,
      );
      if (!mounted) return;
      setState(() {
        _sessions = [initialSession];
        _currentSession = initialSession;
      });
      _loadHistory(initialSession.id);
    } else {
      setState(() {
        _sessions = sessions;
        _currentSession = sessions.first;
      });
      _loadHistory(sessions.first.id);
    }
  }

  Future<void> _loadHistory(int sessionId) async {
    final history = await widget.chatRepository.getChatHistory(sessionId);
    if (!mounted || _currentSession?.id != sessionId) return;
    setState(() {
      _isDetachedFromBottom = false;
      _messages = history;
      _streamingDelta = '';
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      if (_currentSession != null && !_currentSession!.lastScrollAtBottom) {
        final offset = _currentSession!.lastScrollOffset.toDouble();
        if (offset <= _scrollController.position.maxScrollExtent) {
          _scrollController.jumpTo(offset);
          setState(() => _isDetachedFromBottom = true);
          return;
        }
      }
      _scrollToBottom();
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients && !_isDetachedFromBottom) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _switchDraft(int nextId) {
    final previous = _currentSession;
    if (previous != null && _textController.text.isNotEmpty) {
      _drafts[previous.id] = _textController.text;
    }
    _textController.text = _drafts.remove(nextId) ?? '';
  }

  Future<void> _createSession() async {
    final newSession = await widget.chatRepository.createSession(
      widget.question.id,
      context.l10n.chat(_sessions.length + 1),
    );
    if (!mounted) return;
    _switchDraft(newSession.id);
    setState(() {
      _isDetachedFromBottom = false;
      _sessions.insert(0, newSession);
      _currentSession = newSession;
      _messages = [];
      _streamingDelta = '';
    });
  }

  Future<void> _deleteSession(int sessionId) async {
    final l10n = context.l10n;
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: l10n.deleteCurrentSession,
      message: l10n.deleteSessionMessage,
      confirmText: l10n.delete,
      isDestructive: true,
    );
    if (!mounted || !confirmed) return;
    await widget.chatRepository.deleteSession(sessionId);
    if (!mounted) return;
    _textController.clear();
    final remaining = _sessions.where((s) => s.id != sessionId).toList();
    if (remaining.isEmpty) {
      await _loadSessions();
    } else {
      _switchDraft(remaining.first.id);
      setState(() {
        _sessions = remaining;
        _currentSession = remaining.first;
      });
      _loadHistory(remaining.first.id);
    }
  }

  String _aiErrorMessage(Object error) {
    final l10n = _l10n;
    return switch (error) {
      AiConfigurationException() => l10n.aiKeyMissing,
      AiTimeoutException() => l10n.aiTimeout,
      AiRequestException(:final message) => l10n.aiRequestFailedDetail(message),
      _ => l10n.aiError('$error'),
    };
  }

  Future<void> _sendMessage([String? textToSend]) async {
    final text = textToSend ?? _textController.text.trim();
    final session = _currentSession;
    if (text.isEmpty || _isLoading || session == null) return;
    if (!widget.aiService.isConfigured) return;

    if (textToSend == null) _textController.clear();
    final userMsg = await widget.chatRepository.saveMessage(
      ChatMessage(
        sessionId: session.id,
        text: text,
        isUser: true,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (!mounted || _currentSession?.id != session.id) return;
    setState(() => _messages.add(userMsg));
    _startTurn(session.id);
  }

  /// Removes everything after the last user message (a partial answer and
  /// its error) and asks again.
  Future<void> _retry() async {
    final session = _currentSession;
    if (_isLoading || session == null) return;
    final lastUser = _messages.lastIndexWhere((m) => m.isUser);
    if (lastUser < 0) return;
    final stale = _messages.sublist(lastUser + 1);
    for (final m in stale) {
      if (m.id > 0) await widget.chatRepository.deleteMessage(m.id);
    }
    if (!mounted || _currentSession?.id != session.id) return;
    setState(() => _messages.removeRange(lastUser + 1, _messages.length));
    _startTurn(session.id);
  }

  void _startTurn(int sessionId) {
    _turnSessionId = sessionId;
    _turnBuffer.clear();
    setState(() {
      _phase = _TurnPhase.connecting;
      _streamingDelta = '';
      _isDetachedFromBottom = false;
    });
    _scrollToBottom();

    _streamSub = widget.aiService
        .streamChatEvents(
          question: widget.question,
          history: List.of(_messages),
        )
        .listen(
          _onStreamEvent,
          onError: (Object error) => _finishTurn(error: _aiErrorMessage(error)),
          onDone: () => _finishTurn(
            error: _turnBuffer.isEmpty ? _l10n.aiEmptyResponse : null,
          ),
          cancelOnError: true,
        );
  }

  void _onStreamEvent(AiStreamEvent event) {
    if (!mounted) return;
    switch (event) {
      case AiResponseStarted():
        setState(() {
          _phase = widget.aiService.modelReasons
              ? _TurnPhase.reasoning
              : _TurnPhase.writing;
        });
      case AiReasoningProgress():
        if (_phase != _TurnPhase.reasoning && _turnBuffer.isEmpty) {
          setState(() => _phase = _TurnPhase.reasoning);
        }
      case AiTextDelta(:final text):
        _turnBuffer.write(text);
        setState(() {
          _phase = _TurnPhase.writing;
          _streamingDelta = _turnBuffer.toString();
        });
        _scrollToBottom();
      case AiStreamFailure():
        // AiService converts failures into errors before they reach here.
        break;
    }
  }

  /// Persists the outcome of the in-flight turn. A partial answer is always
  /// kept; an [error] is saved after it as an interrupted message that the
  /// UI offers to retry and the service never sends back to the model.
  Future<void> _finishTurn({String? error}) async {
    final sessionId = _turnSessionId;
    if (sessionId == null) return;
    final partial = _turnBuffer.toString();
    _turnSessionId = null;
    _streamSub = null;

    final saved = <ChatMessage>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    if (partial.isNotEmpty) {
      saved.add(
        await widget.chatRepository.saveMessage(
          ChatMessage(
            sessionId: sessionId,
            text: partial,
            isUser: false,
            timestamp: now,
          ),
        ),
      );
    }
    if (error != null) {
      saved.add(
        await widget.chatRepository.saveMessage(
          ChatMessage(
            sessionId: sessionId,
            text: error,
            isUser: false,
            timestamp: now + 1,
            isInterrupted: true,
          ),
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      if (_currentSession?.id == sessionId) _messages.addAll(saved);
      _streamingDelta = '';
      _phase = _TurnPhase.idle;
    });
    _scrollToBottom();
  }

  /// Saves whatever arrived before a user stop as a normal reply (it is a
  /// valid, if incomplete, answer), so the next turn can build on it.
  Future<ChatMessage?> _persistStopped() async {
    final sessionId = _turnSessionId;
    final partial = _turnBuffer.toString();
    _turnSessionId = null;
    if (sessionId == null || partial.isEmpty) return null;
    return widget.chatRepository.saveMessage(
      ChatMessage(
        sessionId: sessionId,
        text: _l10n.stoppedSuffix(partial),
        isUser: false,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> _cancelStream() async {
    // Not awaited: the UI returns to idle at once; the service tears the
    // request down in the background.
    unawaited(_streamSub?.cancel());
    _streamSub = null;
    final sessionId = _turnSessionId;
    final msg = await _persistStopped();
    if (!mounted) return;
    setState(() {
      if (msg != null && _currentSession?.id == sessionId) _messages.add(msg);
      _streamingDelta = '';
      _phase = _TurnPhase.idle;
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AiTutorSettingsScreen()),
    );
    if (mounted) setState(() {});
  }

  void _selectSession(ChatSession session) {
    if (session.id == _currentSession?.id) return;
    _switchDraft(session.id);
    setState(() => _currentSession = session);
    _loadHistory(session.id);
  }

  /// Starter prompts offered while a session is empty. Prompts that do not
  /// apply to the current question (no stored answer, no options) are hidden.
  List<_Suggestion> _suggestions(BuildContext context) {
    final l10n = context.l10n;
    final q = widget.question;
    return [
      _Suggestion('explain', l10n.aiPromptExplain, Icons.menu_book_rounded),
      if (q.hasAnswer)
        _Suggestion(
          'why_answer',
          l10n.aiPromptWhyAnswer,
          Icons.help_outline_rounded,
        ),
      if (q.isChoiceBased)
        _Suggestion(
          'wrong_options',
          l10n.aiPromptWrongOptions,
          Icons.rule_rounded,
        ),
      _Suggestion(
        'step_by_step',
        l10n.aiPromptStepByStep,
        Icons.format_list_numbered_rounded,
      ),
      _Suggestion(
        'key_concept',
        l10n.aiPromptKeyConcept,
        Icons.lightbulb_outline_rounded,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final showEmptyState =
        _currentSession != null &&
        _messages.isEmpty &&
        _streamingDelta.isEmpty &&
        !_isLoading;

    return Material(
      key: AppKeys.aiChatDrawer,
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: AppShapes.sheet,
      child: SizedBox(
        height: math.min(
          media.size.height - media.viewPadding.top,
          media.size.height * AppSize.sheetMaxHeightFraction +
              media.viewInsets.bottom,
        ),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: math.max(media.viewInsets.bottom, media.padding.bottom),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final height = constraints.maxHeight;
              final lineHeight = media.textScaler.scale(20);
              final maxLines = (height * 0.22 / lineHeight).floor().clamp(1, 5);
              return Column(
                children: [
                  if (height >= 120 + lineHeight * 2) _buildHeader(context),
                  if (_sessions.length > 1 && height >= 200 + lineHeight * 3)
                    _buildSessionTabs(context),
                  const Divider(),
                  Expanded(
                    child: showEmptyState
                        ? _buildEmptyState(context)
                        : _buildConversation(context),
                  ),
                  _buildComposer(context, maxLines),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ── Header ───────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final configured = widget.aiService.isConfigured;
    final modelLabel = configured
        ? widget.aiService.modelDisplayName
        : l10n.aiModelNotConfigured;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Column(
        children: [
          const _DragHandle(),
          const SizedBox(height: AppSpacing.xsmall),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: AppKeys.aiChatModelLabel,
                  onTap: _isLoading ? null : _openSettings,
                  borderRadius: AppShapes.control,
                  child: Tooltip(
                    message: configured
                        ? '${widget.aiService.providerDisplayName} · $modelLabel'
                        : modelLabel,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.small,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.aiTutor,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            ),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    modelLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xsmall),
                                Icon(
                                  Icons.expand_more_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              _HeaderAction(
                key: AppKeys.aiChatNewSessionButton,
                icon: Icons.add_comment_outlined,
                tooltip: l10n.newSession,
                onPressed: _isLoading ? null : _createSession,
              ),
              if (_currentSession != null)
                _HeaderAction(
                  key: AppKeys.aiChatClearButton,
                  icon: Icons.delete_outline_rounded,
                  tooltip: l10n.deleteCurrentSession,
                  onPressed: _isLoading
                      ? null
                      : () => _deleteSession(_currentSession!.id),
                ),
              _CloseButton(
                key: AppKeys.aiChatCloseButton,
                tooltip: l10n.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSessionTabs(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.small),
      child: SizedBox(
        height: 48,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.large),
          scrollDirection: Axis.horizontal,
          itemCount: _sessions.length,
          separatorBuilder: (context, index) =>
              const SizedBox(width: AppSpacing.small - 2),
          itemBuilder: (context, index) {
            final s = _sessions[index];
            return _SessionTab(
              key: AppKeys.aiChatSessionTab(s.id),
              label: s.title ?? context.l10n.session(index + 1),
              selected: s.id == _currentSession?.id,
              onTap: _isLoading ? null : () => _selectSession(s),
            );
          },
        ),
      ),
    );
  }

  // ── Empty state ──────────────────────────────────────────────────────────

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final suggestions = _suggestions(context);
    final configured = widget.aiService.isConfigured;

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        key: AppKeys.aiChatEmptyState,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.large,
          AppSpacing.xlarge,
          AppSpacing.large,
          AppSpacing.large,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(
              0,
              constraints.maxHeight - AppSpacing.xlarge * 2,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: _TutorBadge(size: AppSize.avatarLarge)),
              const SizedBox(height: AppSpacing.large),
              Text(
                configured ? l10n.aiTutorEmptyTitle : l10n.aiSetUpTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                configured ? l10n.aiTutorEmptySubtitle : l10n.aiSetUpMessage,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.xlarge),
              if (!configured)
                Center(
                  child: FilledButton(
                    key: AppKeys.aiChatOpenSettingsButton,
                    onPressed: _openSettings,
                    child: Text(l10n.aiOpenSettings),
                  ),
                )
              else
                Material(
                  color: theme.colorScheme.surface,
                  shape: AppShapes.cardShape(theme.colorScheme),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final suggestion in suggestions) ...[
                        if (suggestion != suggestions.first)
                          const Divider(indent: 48),
                        InkWell(
                          key: AppKeys.aiChatSuggestion(suggestion.id),
                          onTap: () => _sendMessage(suggestion.prompt),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.large,
                              vertical: AppSpacing.small,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  suggestion.icon,
                                  size: 20,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: AppSpacing.medium),
                                Expanded(
                                  child: Text(
                                    suggestion.prompt,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.small),
                                Icon(
                                  Icons.north_east_rounded,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Conversation ─────────────────────────────────────────────────────────

  Widget _buildConversation(BuildContext context) {
    final showStatus = _isLoading && _streamingDelta.isEmpty;
    final trailing = (_streamingDelta.isNotEmpty || showStatus) ? 1 : 0;
    final l10n = context.l10n;

    return Stack(
      children: [
        NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            if (_currentSession != null && _scrollController.hasClients) {
              widget.chatRepository.updateScrollPosition(
                _currentSession!.id,
                ChatScrollPosition(
                  offset: _scrollController.offset.toInt(),
                  isAtBottom: !_isDetachedFromBottom,
                ),
              );
            }
            return false;
          },
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.medium,
              AppSpacing.medium,
              AppSpacing.medium,
              AppSpacing.large,
            ),
            itemCount: _messages.length + trailing,
            itemBuilder: (context, index) {
              final isFirst = index == 0;
              if (index < _messages.length) {
                final m = _messages[index];
                final followsSameSide =
                    !isFirst && _messages[index - 1].isUser == m.isUser;
                return Padding(
                  key: AppKeys.aiChatMessage(m.id),
                  padding: EdgeInsets.only(
                    top: isFirst
                        ? 0
                        : (followsSameSide
                              ? AppSpacing.xsmall
                              : AppSpacing.medium),
                  ),
                  child: m.isUser
                      ? _UserMessage(text: m.text)
                      : _AssistantMessage(
                          text: m.text,
                          isInterrupted: m.isInterrupted,
                          retryButton:
                              m.isInterrupted &&
                                  !_isLoading &&
                                  index == _messages.length - 1
                              ? _RetryButton(
                                  key: AppKeys.aiChatRetryButton,
                                  label: l10n.aiRetry,
                                  onPressed: _retry,
                                )
                              : null,
                        ),
                );
              }
              return Padding(
                padding: EdgeInsets.only(top: isFirst ? 0 : AppSpacing.medium),
                child: showStatus
                    ? _TurnStatus(
                        key: AppKeys.aiChatTurnStatus,
                        label: switch (_phase) {
                          _TurnPhase.reasoning => l10n.aiReasoningInProgress,
                          _TurnPhase.writing => l10n.aiWriting,
                          _ => l10n.aiConnecting,
                        },
                      )
                    : _AssistantMessage(
                        text: _streamingDelta,
                        isStreaming: true,
                      ),
              );
            },
          ),
        ),
        if (_isDetachedFromBottom)
          Positioned(
            left: 0,
            right: 0,
            bottom: AppSpacing.medium,
            child: Center(
              child: _JumpToLatestButton(
                key: AppKeys.aiChatScrollToBottomButton,
                tooltip: context.l10n.aiJumpToLatest,
                onPressed: () {
                  setState(() => _isDetachedFromBottom = false);
                  _scrollToBottom();
                },
              ),
            ),
          ),
      ],
    );
  }

  // ── Composer ─────────────────────────────────────────────────────────────

  Widget _buildComposer(BuildContext context, int maxLines) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final inputStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .copyWith(height: 1.25);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.medium,
        AppSpacing.xsmall,
        AppSpacing.medium,
        AppSpacing.medium,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.inset,
          borderRadius: AppShapes.card,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: AppKeys.aiChatInputField,
                controller: _textController,
                enabled: widget.aiService.isConfigured,
                minLines: 1,
                maxLines: maxLines,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                style: inputStyle,
                // Pin the line box so the glyphs sit at the same height on
                // every platform font; otherwise fonts with tall ascenders
                // push the text below the send button's centre line.
                strutStyle: StrutStyle.fromTextStyle(
                  inputStyle,
                  forceStrutHeight: true,
                ),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  hintText: l10n.askAboutQuestion,
                  hintStyle: inputStyle.copyWith(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: AppAlpha.strong,
                    ),
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                  isCollapsed: true,
                  // (48 button lane − 20 line) / 2 = 14 above and below; the
                  // lane height is also the 48px minimum touch target.
                  contentPadding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            _isLoading
                ? _ComposerButton(
                    key: AppKeys.aiChatCancelButton,
                    icon: Icons.stop_rounded,
                    tooltip: l10n.stopGenerating,
                    background: theme.colorScheme.onSurface,
                    foreground: theme.colorScheme.surface,
                    onPressed: _cancelStream,
                  )
                : ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _textController,
                    builder: (context, value, _) {
                      final canSend = value.text.trim().isNotEmpty;
                      return _ComposerButton(
                        key: AppKeys.aiChatSendButton,
                        icon: Icons.arrow_upward_rounded,
                        tooltip: l10n.send,
                        background: canSend
                            ? theme.colorScheme.primary
                            : theme.colorScheme.surfaceContainerHighest,
                        foreground: canSend
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onSurfaceVariant.withValues(
                                alpha: AppAlpha.deemphasized,
                              ),
                        onPressed: canSend ? () => _sendMessage() : null,
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}

// ── Building blocks ────────────────────────────────────────────────────────

class _Suggestion {
  final String id;
  final String prompt;

  final IconData icon;

  const _Suggestion(this.id, this.prompt, this.icon);
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurfaceVariant
            .withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Brand tile for the tutor, matching the identity card in AI Tutor settings.
class _TutorBadge extends StatelessWidget {
  final double size;

  const _TutorBadge({required this.size});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: AppShapes.card,
      ),
      child: Icon(
        Icons.auto_awesome_rounded,
        color: scheme.onPrimaryContainer,
        size: size * 0.5,
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _HeaderAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 19),
      tooltip: tooltip,
      onPressed: onPressed,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      style: IconButton.styleFrom(
        fixedSize: const Size(34, 34),
        minimumSize: const Size(34, 34),
        // Draws at 34px but keeps the 48x48 minimum touch target.
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

/// iOS-style sheet dismiss control: a small tinted disc with a glyph.
class _CloseButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _CloseButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      icon: const Icon(Icons.close_rounded, size: 16),
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size(28, 28),
        minimumSize: const Size(28, 28),
        padding: EdgeInsets.zero,
        // Draws at 28px but keeps the 48x48 minimum touch target.
        tapTargetSize: MaterialTapTargetSize.padded,
        backgroundColor: scheme.surfaceContainerHigh,
        foregroundColor: scheme.onSurfaceVariant,
        shape: const CircleBorder(),
      ),
    );
  }
}

class _SessionTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SessionTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? scheme.primaryContainer : theme.colorScheme.inset,
        borderRadius: AppShapes.control,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppShapes.control,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.medium),
            child: Center(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserMessage extends StatelessWidget {
  final String text;

  const _UserMessage({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.85),
          padding: _bubblePadding,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: _bubbleRadius(isUser: true),
          ),
          child: SelectableText(
            text,
            style: _messageStyle(theme)
                .copyWith(color: scheme.onPrimaryContainer),
          ),
        ),
      ),
    );
  }
}

/// Give explanations the full reading width for lists, tables and formulas.
class _AssistantMessage extends StatelessWidget {
  final String text;
  final bool isStreaming;
  final bool isInterrupted;
  final Widget? retryButton;

  const _AssistantMessage({
    required this.text,
    this.isStreaming = false,
    this.isInterrupted = false,
    this.retryButton,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (isInterrupted) {
      return _AssistantBubble(
        color: scheme.error.withValues(alpha: AppAlpha.statusContainer),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: scheme.error,
              ),
            ),
            const SizedBox(width: AppSpacing.small),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarkdownView(
                    data: text,
                    dense: true,
                    style: _messageStyle(theme),
                  ),
                  if (retryButton != null) ...[
                    const SizedBox(height: 6),
                    Transform.translate(
                      offset: const Offset(-10, 0),
                      child: retryButton!,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MarkdownView(data: text, dense: true, style: _messageStyle(theme)),
        if (isStreaming)
          const Padding(
            padding: EdgeInsets.only(top: 6, bottom: 2),
            child: _StreamingCaret(),
          ),
      ],
    );
  }
}

/// Inset status panel for pending turns and errors.
class _AssistantBubble extends StatelessWidget {
  final Widget child;
  final Color? color;

  const _AssistantBubble({required this.child, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.94),
          padding: _bubblePadding,
          decoration: BoxDecoration(
            color: color ?? theme.colorScheme.inset,
            borderRadius: _bubbleRadius(isUser: false),
          ),
          child: child,
        ),
      ),
    );
  }
}

const _bubblePadding = EdgeInsets.symmetric(horizontal: 13, vertical: 9);

BorderRadius _bubbleRadius({required bool isUser}) {
  const round = Radius.circular(18);
  const tail = Radius.circular(6);
  return BorderRadius.only(
    topLeft: round,
    topRight: round,
    bottomLeft: isUser ? round : tail,
    bottomRight: isUser ? tail : round,
  );
}

/// One type ramp for both sides of the conversation.
TextStyle _messageStyle(ThemeData theme) =>
    (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
      height: 1.5,
      letterSpacing: 0.1,
      color: theme.colorScheme.onSurface,
    );

/// The in-flight turn before any answer text: a pending bubble with a
/// spinning spark and a light sweep across the phase label.
class _TurnStatus extends StatelessWidget {
  final String label;

  const _TurnStatus({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AssistantBubble(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _ThinkingSpark(),
          const SizedBox(width: AppSpacing.small),
          Flexible(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  axis: Axis.horizontal,
                  alignment: Alignment.centerLeft,
                  child: child,
                ),
              ),
              child: _Shimmer(
                key: ValueKey(label),
                child: Text(
                  label,
                  style: _messageStyle(theme)
                      .copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RetryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _RetryButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.refresh_rounded, size: 16),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: scheme.error,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Shared ticker for the small looping animations below: a controller that
/// repeats for as long as the widget is mounted.
abstract class _LoopingState<T extends StatefulWidget> extends State<T>
    with SingleTickerProviderStateMixin {
  Duration get period;

  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: period,
  )..repeat();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

/// The tutor's spark, slowly turning and breathing while it thinks.
class _ThinkingSpark extends StatefulWidget {
  const _ThinkingSpark();

  @override
  State<_ThinkingSpark> createState() => _ThinkingSparkState();
}

class _ThinkingSparkState extends _LoopingState<_ThinkingSpark> {
  @override
  Duration get period => const Duration(milliseconds: 2400);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final t = controller.value;
        // One breath per half turn.
        final breath = 0.5 - 0.5 * math.cos(t * 4 * math.pi);
        return Transform.rotate(
          angle: t * 2 * math.pi,
          child: Transform.scale(scale: 0.85 + 0.2 * breath, child: child),
        );
      },
      child: Icon(Icons.auto_awesome_rounded, size: 16, color: color),
    );
  }
}

/// Sweeps a highlight across [child] from start to end, on repeat.
class _Shimmer extends StatefulWidget {
  final Widget child;

  const _Shimmer({super.key, required this.child});

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends _LoopingState<_Shimmer> {
  @override
  Duration get period => const Duration(milliseconds: 1600);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.onSurfaceVariant.withValues(alpha: 0.55);
    final highlight = scheme.onSurface;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        // Travel from fully left of the text to fully right of it.
        final x = -1.0 + 3.0 * Curves.easeInOut.transform(controller.value);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            colors: [base, highlight, base],
            stops: const [0.0, 0.5, 1.0],
            begin: Alignment(x - 1, 0),
            end: Alignment(x, 0),
            tileMode: TileMode.clamp,
          ).createShader(bounds),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// A soft, breathing dot that trails text while the answer streams in.
class _StreamingCaret extends StatefulWidget {
  const _StreamingCaret();

  @override
  State<_StreamingCaret> createState() => _StreamingCaretState();
}

class _StreamingCaretState extends _LoopingState<_StreamingCaret> {
  @override
  Duration get period => const Duration(milliseconds: 1100);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return FadeTransition(
      opacity: controller.drive(
        TweenSequence([
          TweenSequenceItem(tween: Tween(begin: 0.25, end: 1.0), weight: 1),
          TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.25), weight: 1),
        ]).chain(CurveTween(curve: Curves.easeInOut)),
      ),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}

class _JumpToLatestButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _JumpToLatestButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.surface,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: CircleBorder(
          side: BorderSide(color: scheme.outlineVariant, width: 0.8),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              Icons.arrow_downward_rounded,
              size: 18,
              color: scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color background;
  final Color foreground;
  final VoidCallback? onPressed;

  const _ComposerButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      style: IconButton.styleFrom(
        fixedSize: const Size(34, 34),
        minimumSize: const Size(34, 34),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.padded,
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background,
        disabledForegroundColor: foreground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
