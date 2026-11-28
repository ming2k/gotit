import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/chat_message.dart';
import '../../../../data/models/question.dart';
import '../../../../data/repositories/chat_repository.dart';
import '../../../../domain/services/ai_service.dart';
import '../../../common/markdown_view.dart';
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
}

class _AiChatDrawerState extends State<AiChatDrawer> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<ChatSession> _sessions = [];
  ChatSession? _currentSession;
  List<ChatMessage> _messages = [];
  bool _isLoading = false;
  String _streamingDelta = '';
  StreamSubscription<String>? _streamSub;
  bool _isDetachedFromBottom = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadSessions();
  }

  @override
  void dispose() {
    _streamSub?.cancel();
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
    if (!mounted) return;
    setState(() {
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

  Future<void> _createSession() async {
    final newSession = await widget.chatRepository.createSession(
      widget.question.id,
      context.l10n.chat(_sessions.length + 1),
    );
    if (!mounted) return;
    setState(() {
      _sessions.insert(0, newSession);
      _currentSession = newSession;
      _messages = [];
      _streamingDelta = '';
    });
  }

  Future<void> _deleteSession(int sessionId) async {
    await widget.chatRepository.deleteSession(sessionId);
    if (!mounted) return;
    final remaining = _sessions.where((s) => s.id != sessionId).toList();
    if (remaining.isEmpty) {
      await _loadSessions();
    } else {
      setState(() {
        _sessions = remaining;
        _currentSession = remaining.first;
      });
      _loadHistory(remaining.first.id);
    }
  }

  String _aiErrorMessage(Object error) {
    if (error is AiConfigurationException) return context.l10n.aiKeyMissing;
    if (error is AiTimeoutException) return context.l10n.aiTimeout;
    if (error is AiRequestException) return context.l10n.aiRequestFailed;
    return context.l10n.aiError('$error');
  }

  Future<void> _sendMessage([String? textToSend]) async {
    final text = textToSend ?? _textController.text.trim();
    if (text.isEmpty || _isLoading || _currentSession == null) return;

    _textController.clear();
    final userMsg = await widget.chatRepository.saveMessage(
      ChatMessage(
        sessionId: _currentSession!.id,
        text: text,
        isUser: true,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    setState(() {
      _messages.add(userMsg);
      _isLoading = true;
      _streamingDelta = '';
      _isDetachedFromBottom = false;
    });
    _scrollToBottom();

    final buffer = StringBuffer();
    try {
      final stream = widget.aiService.streamChat(
        question: widget.question,
        history: _messages,
      );

      _streamSub = stream.listen(
        (token) {
          buffer.write(token);
          setState(() {
            _streamingDelta = buffer.toString();
          });
          _scrollToBottom();
        },
        onError: (err) async {
          if (!mounted) return;
          final errMsg = _aiErrorMessage(err);
          final assistantMsg = await widget.chatRepository.saveMessage(
            ChatMessage(
              sessionId: _currentSession!.id,
              text: errMsg,
              isUser: false,
              timestamp: DateTime.now().millisecondsSinceEpoch,
              isInterrupted: true,
            ),
          );
          if (!mounted) return;
          setState(() {
            _messages.add(assistantMsg);
            _streamingDelta = '';
            _isLoading = false;
          });
        },
        onDone: () async {
          final completeText = buffer.toString();
          if (completeText.isNotEmpty) {
            final assistantMsg = await widget.chatRepository.saveMessage(
              ChatMessage(
                sessionId: _currentSession!.id,
                text: completeText,
                isUser: false,
                timestamp: DateTime.now().millisecondsSinceEpoch,
              ),
            );
            if (!mounted) return;
            setState(() {
              _messages.add(assistantMsg);
              _streamingDelta = '';
              _isLoading = false;
            });
          } else {
            if (mounted) setState(() => _isLoading = false);
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add(
            ChatMessage(
              sessionId: _currentSession!.id,
              text: context.l10n.failedToStartAiStream(_aiErrorMessage(e)),
              isUser: false,
              timestamp: DateTime.now().millisecondsSinceEpoch,
              isInterrupted: true,
            ),
          );
          _isLoading = false;
        });
      }
    }
  }

  void _cancelStream() {
    _streamSub?.cancel();
    if (_streamingDelta.isNotEmpty && _currentSession != null) {
      widget.chatRepository
          .saveMessage(
            ChatMessage(
              sessionId: _currentSession!.id,
              text: context.l10n.stoppedSuffix(_streamingDelta),
              isUser: false,
              timestamp: DateTime.now().millisecondsSinceEpoch,
              isInterrupted: true,
            ),
          )
          .then((msg) {
            if (mounted) {
              setState(() {
                _messages.add(msg);
                _streamingDelta = '';
                _isLoading = false;
              });
            }
          });
    } else {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      key: AppKeys.aiChatDrawer,
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header with Session Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 22,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  context.l10n.aiTutor,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.add_rounded),
                  tooltip: context.l10n.newSession,
                  onPressed: _createSession,
                ),
                if (_currentSession != null)
                  IconButton(
                    key: AppKeys.aiChatClearButton,
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    tooltip: context.l10n.deleteCurrentSession,
                    onPressed: () => _deleteSession(_currentSession!.id),
                  ),
                IconButton(
                  key: AppKeys.aiChatCloseButton,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          if (_sessions.length > 1)
            SizedBox(
              height: 36,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _sessions.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final s = _sessions[index];
                  final isSelected = s.id == _currentSession?.id;
                  return ChoiceChip(
                    label: Text(s.title ?? context.l10n.session(index + 1)),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() => _currentSession = s);
                      _loadHistory(s.id);
                    },
                  );
                },
              ),
            ),
          const Divider(height: 1),
          // Chat message list
          Expanded(
            child: Stack(
              children: [
                NotificationListener<ScrollEndNotification>(
                  onNotification: (notification) {
                    if (_currentSession != null &&
                        _scrollController.hasClients) {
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
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount:
                        _messages.length + (_streamingDelta.isNotEmpty ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index < _messages.length) {
                        final m = _messages[index];
                        return _buildMessageBubble(m.text, m.isUser);
                      } else {
                        return _buildMessageBubble(
                          _streamingDelta,
                          false,
                          isStreaming: true,
                        );
                      }
                    },
                  ),
                ),
                if (_isDetachedFromBottom)
                  Positioned(
                    right: 16,
                    bottom: 12,
                    child: FloatingActionButton.small(
                      key: AppKeys.aiChatScrollToBottomButton,
                      onPressed: () {
                        setState(() => _isDetachedFromBottom = false);
                        _scrollToBottom();
                      },
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Bottom prompt input
          Container(
            padding: EdgeInsets.only(
              left: 12,
              right: 12,
              top: 8,
              bottom: MediaQuery.of(context).viewInsets.bottom + 8,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: AppKeys.aiChatInputField,
                    controller: _textController,
                    decoration: InputDecoration(
                      hintText: context.l10n.askAboutQuestion,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    onSubmitted: (val) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                if (_isLoading)
                  IconButton.filled(
                    key: AppKeys.aiChatCancelButton,
                    style: IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                    ),
                    onPressed: _cancelStream,
                    icon: const Icon(Icons.stop_rounded),
                  )
                else
                  IconButton.filled(
                    key: AppKeys.aiChatSendButton,
                    onPressed: () => _sendMessage(),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(
    String text,
    bool isUser, {
    bool isStreaming = false,
  }) {
    final theme = Theme.of(context);

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        child: isUser
            ? Text(
                text,
                style: TextStyle(
                  color: theme.colorScheme.onPrimaryContainer,
                  fontSize: 15,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarkdownView(data: text),
                  if (isStreaming)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
