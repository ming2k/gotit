import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../data/models/chat_message.dart';
import '../../../../data/models/user_answer.dart';
import '../../../../l10n/l10n.dart';
import '../../../common/confirmation_dialog.dart';
import '../../../common/markdown_view.dart';
import '../../settings/ai_tutor_settings_screen.dart';
import '../ai_chat_controller.dart';

class AiChatDrawer extends StatefulWidget {
  final AiChatController controller;

  final UserAnswer? answer;
  final bool preview;
  final bool autofocusComposer;

  const AiChatDrawer({
    super.key,
    required this.controller,
    this.answer,
    this.preview = false,
    this.autofocusComposer = false,
  });

  @override
  State<AiChatDrawer> createState() => _AiChatDrawerState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', controller.question.id))
      ..add(
        FlagProperty(
          'autofocusComposer',
          value: autofocusComposer,
          ifTrue: 'autofocus',
        ),
      )
      ..add(FlagProperty('preview', value: preview, ifTrue: 'preview'))
      ..add(
        FlagProperty('hasAnswer', value: answer != null, ifTrue: 'answered'),
      );
  }
}

class _AiChatDrawerState extends State<AiChatDrawer> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final _inputFocus = FocusNode(debugLabel: 'Tutor input');
  List<ChatSession> _sessions = [];
  ChatSession? _currentSession;
  bool _isDetachedFromBottom = false;
  bool _historyReady = false;
  bool _confirmingShare = false;
  late bool _configured;
  AiChatController get _chat => widget.controller;
  List<ChatMessage> get _messages => _chat.messages;
  String get _streamingDelta => _chat.delta;
  bool get _isLoading => _chat.busy;

  void _onTurnChanged() {
    setState(() {});
    _scrollToBottom();
  }

  @override
  void initState() {
    super.initState();
    _configured = _chat.service.isConfigured;
    _chat.service.configurationChanges.addListener(_onConfigurationChanged);
    _chat.addListener(_onTurnChanged);
    _scrollController.addListener(_onScroll);
    _loadSessions();
  }

  @override
  void dispose() {
    _chat.service.configurationChanges.removeListener(_onConfigurationChanged);
    _chat.removeListener(_onTurnChanged);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _saveDraft();
    _inputFocus.dispose();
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

  void _onConfigurationChanged() {
    final configured = _chat.service.isConfigured;
    if (_configured == configured) {
      // The recipient can change even while both services have a key.
      setState(() {});
      return;
    }
    setState(() {
      _configured = configured;
      _historyReady = false;
    });
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final configured = _configured;
    // Without a key, keep previous conversations readable. Empty sessions
    // left by earlier versions should not prevent the first-use setup sheet.
    final sessions = await _chat.repository.getChatSessions(
      _chat.question.id,
      withMessagesOnly: !configured,
    );
    if (!mounted || configured != _configured) return;
    if (sessions.isEmpty && configured) {
      final initial = await _chat.repository.createSession(
        _chat.question.id,
        context.l10n.questionExplanation,
      );
      if (!mounted || !_configured) return;
      sessions.add(initial);
    }

    final selected =
        sessions.where((s) => s.id == _chat.sessionId).firstOrNull ??
        sessions.firstOrNull;
    if (selected?.id != _currentSession?.id) _switchDraft(selected?.id);
    setState(() {
      _sessions = sessions;
      _currentSession = selected;
    });
    if (selected != null) await _loadHistory(selected.id);
  }

  Future<void> _loadHistory(int sessionId) async {
    _historyReady = false;
    await _chat.select(sessionId);
    if (!mounted || _currentSession?.id != sessionId) return;
    setState(() {
      _isDetachedFromBottom = false;
      _historyReady = true;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _currentSession?.id != sessionId) return;
      if (_configured &&
          widget.autofocusComposer &&
          !_isLoading &&
          (_messages.isEmpty || _textController.text.isNotEmpty)) {
        _inputFocus.requestFocus();
      }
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

  void _saveDraft() {
    final id = _currentSession?.id;
    if (id != null) _chat.saveDraft(id, _textController.text);
  }

  void _switchDraft(int? nextId) {
    _saveDraft();
    final text = nextId == null ? '' : _chat.draft(nextId);
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    if (_inputFocus.hasFocus) _inputFocus.unfocus();
  }

  Future<void> _createSession() async {
    final newSession = await _chat.repository.createSession(
      _chat.question.id,
      context.l10n.chat(_sessions.length + 1),
    );
    if (!mounted) return;
    _switchDraft(newSession.id);
    setState(() {
      _isDetachedFromBottom = false;
      _sessions.insert(0, newSession);
      _currentSession = newSession;
    });
    await _loadHistory(newSession.id);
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
    await _chat.repository.deleteSession(sessionId);
    if (!mounted) return;
    _textController.clear();
    _chat.saveDraft(sessionId, '');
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

  Future<void> _sendMessage({String? suggestion, bool retry = false}) async {
    final text = retry ? null : suggestion ?? _textController.text.trim();
    final service = _chat.service;
    if (text == '' ||
        _confirmingShare ||
        !_historyReady ||
        _isLoading ||
        !service.isConfigured) {
      return;
    }
    final l10n = context.l10n;
    if (!service.canSendToTutor) {
      final recipient = service.recipient;
      if (recipient == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.aiConsentInvalidTarget)));
        return;
      }
      final session = _currentSession?.id;
      _confirmingShare = true;
      try {
        final accepted = await ConfirmationDialog.show(
          context: context,
          title: l10n.aiConsentTitle,
          message: l10n.aiConsentMessage(recipient.provider, recipient.origin),
          confirmText: l10n.aiConsentSend,
        );
        if (!mounted || !accepted || _currentSession?.id != session) return;
        if (!service.allowSharing(recipient)) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.aiConsentChanged)));
          return;
        }
      } finally {
        _confirmingShare = false;
      }
    }
    final fromComposer = !retry && suggestion == null;
    if (fromComposer) {
      _textController.clear();
      _saveDraft();
      _inputFocus.unfocus();
    }
    _isDetachedFromBottom = false;
    final sent = await _chat.send(l10n, text: text, answer: widget.answer);
    if (mounted && !sent) {
      if (fromComposer && _textController.text.isEmpty) {
        _textController.text = text!;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.libraryWriteError)));
    }
  }

  void _revokeSharing() {
    setState(_chat.service.revokeSharing);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.aiConsentRevoked)));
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
    final q = _chat.question;
    final answer = widget.answer;
    return [
      if (!widget.preview && answer == null)
        _Suggestion('hint', l10n.aiPromptHint, AppIcons.help),
      if (answer?.isCorrect == true)
        _Suggestion('simpler', l10n.aiPromptSimpler, AppIcons.steps),
      if (answer != null && answer.isCorrect == false)
        if (q.isMultiSelect &&
            q.answer.any((key) => !answer.responses.contains(key)))
          _Suggestion(
            'missed',
            l10n.aiPromptMissed(answer.responseLabel),
            AppIcons.compareAnswers,
          )
        else
          _Suggestion(
            'mistake',
            l10n.aiPromptMistake(answer.responseLabel),
            AppIcons.help,
          ),
      if (q.parentContent?.trim().isNotEmpty == true &&
          _chat.service.includesStem)
        _Suggestion(
          'evidence',
          l10n.aiPromptEvidence,
          AppIcons.explanation,
          label: l10n.aiActionEvidence,
        ),
      _Suggestion(
        'explain',
        l10n.aiPromptExplain,
        AppIcons.explanation,
        label: l10n.aiActionExplain,
      ),
      if (q.hasAnswer)
        _Suggestion(
          'why_answer',
          l10n.aiPromptWhyAnswer,
          AppIcons.help,
          label: l10n.aiActionWhyAnswer,
        ),
      if (q.isChoiceBased)
        _Suggestion(
          'wrong_options',
          l10n.aiPromptWrongOptions,
          AppIcons.compareAnswers,
          label: l10n.aiActionWrongOptions,
        ),
      _Suggestion(
        'step_by_step',
        l10n.aiPromptStepByStep,
        AppIcons.steps,
        label: l10n.aiActionSteps,
      ),
      _Suggestion(
        'key_concept',
        l10n.aiPromptKeyConcept,
        AppIcons.keyConcept,
        label: l10n.aiActionConcept,
      ),
    ];
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        ModalRoute.isCurrentOf(context) != true) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final enter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    final value = _textController.value;
    // The IME owns confirmation and cancellation while composing text.
    if ((enter || key == LogicalKeyboardKey.escape) &&
        _inputFocus.hasFocus &&
        !value.composing.isCollapsed) {
      return KeyEventResult.skipRemainingHandlers;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        if (_inputFocus.hasFocus) {
          _inputFocus.unfocus();
        } else {
          Navigator.of(context).maybePop();
        }
      }
      return KeyEventResult.handled;
    }
    if (!_inputFocus.hasFocus) {
      if (key == LogicalKeyboardKey.slash &&
          !keyboard.isShiftPressed &&
          _configured &&
          _historyReady) {
        if (event is KeyDownEvent) _inputFocus.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!enter) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      if (keyboard.isShiftPressed) {
        final selection = value.selection;
        if (selection.isValid) {
          _textController.value = value
              .replaced(selection, '\n')
              .copyWith(
                selection: TextSelection.collapsed(offset: selection.start + 1),
              );
        }
      } else {
        _sendMessage();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    debugLabel: 'Tutor panel',
    autofocus: true,
    skipTraversal: true,
    onKeyEvent: _handleKey,
    child: _buildPanel(context),
  );

  Widget _buildPanel(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final showEmptyState =
        _configured &&
        _historyReady &&
        _messages.isEmpty &&
        _streamingDelta.isEmpty &&
        !_isLoading;

    return Material(
      key: AppKeys.aiChatDrawer,
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: AppShapes.sheet,
      child: !_configured && _currentSession == null
          ? _buildSetup(context)
          : SizedBox(
              height: math.min(
                media.size.height - media.viewPadding.top,
                media.size.height * AppSize.sheetMaxHeightFraction +
                    media.viewInsets.bottom,
              ),
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: math.max(
                    media.viewInsets.bottom,
                    media.padding.bottom,
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final height = constraints.maxHeight;
                    final lineHeight = media.textScaler.scale(20);
                    final maxLines = (height * 0.22 / lineHeight).floor().clamp(
                      1,
                      5,
                    );
                    return Column(
                      children: [
                        if (height >= 120 + lineHeight * 2)
                          _buildHeader(context),
                        if (_sessions.length > 1 &&
                            height >= 200 + lineHeight * 3)
                          _buildSessionTabs(context),
                        const Divider(),
                        Expanded(
                          child: showEmptyState
                              ? _buildEmptyState(context)
                              : _buildConversation(context),
                        ),
                        if (_configured)
                          _buildComposer(context, maxLines)
                        else
                          Padding(
                            padding: const EdgeInsets.all(AppSpacing.medium),
                            child: _settingsButton(context),
                          ),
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
    final modelLabel = _chat.service.modelDisplayName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Column(
        children: [
          const _DragHandle(),
          const SizedBox(height: AppSpacing.xsmall),
          Row(
            children: [
              if (!_configured)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: AppSpacing.small),
                    child: Text(
                      l10n.aiTutor,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                )
              else
                Expanded(
                  child: InkWell(
                    key: AppKeys.aiChatModelLabel,
                    onTap: _isLoading ? null : _openSettings,
                    borderRadius: AppShapes.control,
                    child: Tooltip(
                      message:
                          '${_chat.service.providerDisplayName} · $modelLabel',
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
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.xsmall),
                                  Icon(
                                    AppIcons.expand,
                                    size: AppIconSize.caption,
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
              if (_configured && _chat.service.consent != null)
                _HeaderAction(
                  key: AppKeys.aiConsentRevoke,
                  icon: AppIcons.locked,
                  tooltip: l10n.aiConsentRevoke,
                  onPressed: _revokeSharing,
                ),
              if (_configured)
                _HeaderAction(
                  key: AppKeys.aiChatNewSessionButton,
                  icon: AppIcons.newChat,
                  tooltip: l10n.newSession,
                  onPressed: _isLoading ? null : _createSession,
                ),
              if (_currentSession != null)
                _HeaderAction(
                  key: AppKeys.aiChatClearButton,
                  icon: AppIcons.delete,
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

  Widget _settingsButton(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      key: AppKeys.aiChatOpenSettingsButton,
      onPressed: _openSettings,
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        // Keep the white label legible on both theme variants of system blue.
        backgroundColor: Color.lerp(
          Theme.of(context).colorScheme.primary,
          Colors.black,
          .15,
        ),
        textStyle: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Text(context.l10n.aiOpenSettings, textAlign: TextAlign.center),
    ),
  );

  // Setup has one action and needs no conversation viewport or input lane.
  Widget _buildSetup(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: AppSpacing.small),
      child: SingleChildScrollView(
        key: AppKeys.aiChatEmptyState,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: _DragHandle()),
            const SizedBox(height: AppSpacing.large),
            Row(
              children: [
                const _TutorBadge(size: 40),
                const SizedBox(width: AppSpacing.medium),
                Expanded(
                  child: Text(
                    l10n.aiTutor,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _CloseButton(
                  key: AppKeys.aiChatCloseButton,
                  tooltip: l10n.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.medium),
            Text(
              l10n.aiSetUpMessage,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.xlarge),
            _settingsButton(context),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) => _StarterPrompts(
    suggestions: _suggestions(context),
    onSend: (prompt) => _sendMessage(suggestion: prompt),
  );

  // ── Conversation ─────────────────────────────────────────────────────────

  Widget _buildConversation(BuildContext context) {
    final showStatus = _isLoading && _streamingDelta.isEmpty;
    final l10n = context.l10n;

    return Stack(
      children: [
        NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            if (_currentSession != null && _scrollController.hasClients) {
              _chat.repository.updateScrollPosition(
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
            itemCount: _messages.length + (_isLoading ? 1 : 0),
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
                              _configured &&
                                  m.isInterrupted &&
                                  !_isLoading &&
                                  index == _messages.length - 1
                              ? _RetryButton(
                                  key: AppKeys.aiChatRetryButton,
                                  label: l10n.aiRetry,
                                  onPressed: () => _sendMessage(retry: true),
                                )
                              : null,
                        ),
                );
              }
              return Padding(
                key: showStatus ? null : AppKeys.aiChatLiveReply,
                padding: EdgeInsets.only(top: isFirst ? 0 : AppSpacing.medium),
                child: showStatus
                    ? _TurnStatus(
                        key: AppKeys.aiChatTurnStatus,
                        label: switch (_chat.phase) {
                          TurnPhase.reasoning => l10n.aiReasoningInProgress,
                          TurnPhase.writing => l10n.aiWriting,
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
                focusNode: _inputFocus,
                readOnly: !_historyReady,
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
                    icon: AppIcons.stop,
                    tooltip: l10n.stopGenerating,
                    background: theme.colorScheme.onSurface,
                    foreground: theme.colorScheme.surface,
                    onPressed: _chat.stop,
                  )
                : ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _textController,
                    builder: (context, value, _) {
                      final canSend =
                          _historyReady && value.text.trim().isNotEmpty;
                      return _ComposerButton(
                        key: AppKeys.aiChatSendButton,
                        icon: AppIcons.send,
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
  final String? label;

  const _Suggestion(this.id, this.prompt, this.icon, {this.label});
}

class _StarterPrompts extends StatelessWidget {
  final List<_Suggestion> suggestions;
  final ValueChanged<String> onSend;

  const _StarterPrompts({required this.suggestions, required this.onSend});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      key: AppKeys.aiChatEmptyState,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(AppSpacing.large),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final paired =
              constraints.maxWidth >=
              20 * MediaQuery.textScalerOf(context).scale(14);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.small,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xsmall),
                child: Text(
                  context.l10n.aiTutorEmptyTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              _card(theme, suggestions.first, featured: true),
              for (var i = 1; i < suggestions.length; i += paired ? 2 : 1)
                if (paired && i + 1 < suggestions.length)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.small,
                      children: [
                        Expanded(child: _card(theme, suggestions[i])),
                        Expanded(child: _card(theme, suggestions[i + 1])),
                      ],
                    ),
                  )
                else
                  _card(theme, suggestions[i]),
            ],
          );
        },
      ),
    );
  }

  Widget _card(
    ThemeData theme,
    _Suggestion suggestion, {
    bool featured = false,
  }) {
    final colors = theme.colorScheme;
    final accent = colors.primary;
    return Material(
      color: featured
          ? Color.alphaBlend(
              accent.withValues(alpha: AppAlpha.statusContainer),
              colors.surface,
            )
          : colors.inset,
      shape: RoundedRectangleBorder(
        borderRadius: featured ? AppShapes.card : AppShapes.control,
        side: featured
            ? BorderSide(color: accent.withValues(alpha: 0.24))
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: AppKeys.aiChatSuggestion(suggestion.id),
        onTap: () => onSend(suggestion.prompt),
        child: Container(
          constraints: BoxConstraints(minHeight: featured ? 72 : 56),
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Row(
            spacing: AppSpacing.small,
            children: [
              if (featured)
                CircleAvatar(
                  radius: 17,
                  backgroundColor: accent,
                  foregroundColor: colors.onPrimary,
                  child: Icon(suggestion.icon, size: AppIconSize.list),
                )
              else
                Icon(
                  suggestion.icon,
                  size: AppIconSize.inline,
                  color: colors.onSurfaceVariant,
                ),
              Expanded(
                child: Text(
                  featured
                      ? suggestion.prompt
                      : suggestion.label ?? suggestion.prompt,
                  semanticsLabel: suggestion.prompt,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: featured ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (featured)
                Icon(
                  AppIcons.useSuggestion,
                  size: AppIconSize.list,
                  color: accent,
                ),
            ],
          ),
        ),
      ),
    );
  }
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

/// Tutor identity on the first-use panel.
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
        AppIcons.tutor,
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
      icon: Icon(icon, size: AppIconSize.list),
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
      icon: const Icon(AppIcons.close, size: AppIconSize.caption),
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

    return _MessageBubble(
      isUser: true,
      child: SelectableText(
        text,
        style: _messageStyle(theme).copyWith(color: scheme.onPrimaryContainer),
      ),
    );
  }
}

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
      return _MessageBubble(
        color: scheme.error.withValues(alpha: AppAlpha.statusContainer),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                AppIcons.error,
                size: AppIconSize.caption,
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

    return _MessageBubble(
      child: Column(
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
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final Widget child;
  final Color? color;

  final bool isUser;
  const _MessageBubble({required this.child, this.color, this.isUser = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.85),
          padding: _bubblePadding,
          decoration: BoxDecoration(
            color:
                color ??
                (isUser
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.inset),
            borderRadius: _bubbleRadius(isUser: isUser),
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
    return _MessageBubble(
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
      icon: const Icon(AppIcons.retry, size: AppIconSize.caption),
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
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (controller.isAnimating) controller.stop();
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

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
      child: Icon(AppIcons.tutor, size: AppIconSize.caption, color: color),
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
              AppIcons.scrollToEnd,
              size: AppIconSize.inline,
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
      icon: Icon(icon, size: AppIconSize.inline),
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
