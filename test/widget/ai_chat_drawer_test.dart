import 'dart:async';
import 'dart:convert';

import 'package:ezp/ezp.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/repositories/chat_repository.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/domain/services/ai_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/practice/components/ai_chat_drawer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart';

/// In-memory stand-in so the drawer can be exercised without SQLite.
class _MemoryChatRepository implements ChatRepository {
  final List<ChatSession> sessions = [];
  final List<ChatMessage> messages = [];
  int _nextId = 1;

  @override
  Future<List<ChatSession>> getChatSessions(int questionId) async =>
      sessions.where((s) => s.questionId == questionId).toList();

  @override
  Future<ChatSession> createSession(
    int questionId, [
    String title = 'New Chat',
  ]) async {
    final s = ChatSession(
      id: _nextId++,
      questionId: questionId,
      title: title,
      createdAt: 0,
    );
    sessions.insert(0, s);
    return s;
  }

  @override
  Future<void> deleteSession(int sessionId) async {
    sessions.removeWhere((s) => s.id == sessionId);
    messages.removeWhere((m) => m.sessionId == sessionId);
  }

  @override
  Future<void> updateScrollPosition(
    int sessionId,
    ChatScrollPosition position,
  ) async {}

  @override
  Future<List<ChatMessage>> getChatHistory(int sessionId) async =>
      messages.where((m) => m.sessionId == sessionId).toList();

  @override
  Future<ChatMessage> saveMessage(ChatMessage message) async {
    final saved = message.copyWith(id: _nextId++);
    messages.add(saved);
    return saved;
  }

  @override
  Future<void> deleteMessage(int messageId) async =>
      messages.removeWhere((m) => m.id == messageId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _question = Question(
  id: 7,
  bookId: 1,
  content: 'Which is even?',
  choices: [
    QuestionChoice(key: 'A', content: 'Three'),
    QuestionChoice(key: 'B', content: 'Four'),
  ],
  answer: ['B'],
  questionType: QuestionType.multipleChoice,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsRepository> settings({String apiKey = ''}) async {
    final repo = SettingsRepository(
      await SharedPreferences.getInstance(),
      InMemorySecretStore(),
    );
    await repo.switchProvider('estuary');
    await repo.setAiModel('gemini-2.5-pro');
    if (apiKey.isNotEmpty) await repo.setAiApiKey(apiKey);
    return repo;
  }

  Future<void> pumpDrawer(
    WidgetTester tester, {
    required AiService service,
    _MemoryChatRepository? repo,
    Locale locale = const Locale('en'),
    double textScale = 1.0,
    Size? surface,
    bool dark = false,
  }) async {
    if (surface != null) {
      tester.view
        ..physicalSize = surface
        ..devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: AiChatDrawer(
              question: _question,
              chatRepository: repo ?? _MemoryChatRepository(),
              aiService: service,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('header shows the active model under the title', (tester) async {
    final service = AiService(await settings(apiKey: 'sk-test'));
    await pumpDrawer(tester, service: service);

    expect(find.text('AI Tutor'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(AppKeys.aiChatModelLabel),
        matching: find.text('Gemini 2.5 Pro'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('switching chats restores each unsent draft', (tester) async {
    final repo = _MemoryChatRepository();
    final original = await repo.createSession(_question.id);
    await pumpDrawer(
      tester,
      service: AiService(await settings(apiKey: 'k')),
      repo: repo,
    );
    final input = find.byKey(AppKeys.aiChatInputField);
    await tester.enterText(input, 'First draft');
    await tester.tap(find.byKey(AppKeys.aiChatNewSessionButton));
    await tester.pumpAndSettle();
    expect(find.text('First draft'), findsNothing);
    await tester.enterText(input, 'Second draft');
    await tester.tap(find.byKey(AppKeys.aiChatSessionTab(original.id)));
    await tester.pumpAndSettle();
    expect(find.text('First draft'), findsOneWidget);
    await tester.tap(
      find.byKey(AppKeys.aiChatSessionTab(repo.sessions.first.id)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Second draft'), findsOneWidget);
    expect(repo.messages, isEmpty);
  });

  testWidgets('deleting a session requires confirmation', (tester) async {
    final repo = _MemoryChatRepository();
    final original = await repo.createSession(_question.id);
    await pumpDrawer(
      tester,
      service: AiService(await settings(apiKey: 'k')),
      repo: repo,
    );
    for (final confirm in [false, true]) {
      await tester.tap(find.byKey(AppKeys.aiChatClearButton));
      await tester.pumpAndSettle();
      expect(repo.sessions.single.id, original.id);
      await tester.tap(
        find.byKey(
          confirm ? AppKeys.dialogConfirmButton : AppKeys.dialogCancelButton,
        ),
      );
      await tester.pumpAndSettle();
    }
    expect(repo.sessions.single.id, isNot(original.id));
  });

  testWidgets('header flags a missing configuration', (tester) async {
    final service = AiService(await settings());
    await pumpDrawer(tester, service: service);

    expect(find.text('Model not configured'), findsOneWidget);
  });

  testWidgets('empty session offers starter prompts and disables send', (
    tester,
  ) async {
    final service = AiService(await settings(apiKey: 'sk-test'));
    await pumpDrawer(tester, service: service);

    expect(find.byKey(AppKeys.aiChatEmptyState), findsOneWidget);
    for (final id in [
      'explain',
      'why_answer',
      'wrong_options',
      'step_by_step',
      'key_concept',
    ]) {
      expect(find.byKey(AppKeys.aiChatSuggestion(id)), findsOneWidget);
    }

    IconButton sendButton() => tester.widget<IconButton>(
      find.descendant(
        of: find.byKey(AppKeys.aiChatSendButton),
        matching: find.byType(IconButton),
      ),
    );
    expect(sendButton().onPressed, isNull);

    await tester.enterText(find.byKey(AppKeys.aiChatInputField), 'Hi');
    await tester.pump();
    expect(sendButton().onPressed, isNotNull);
  });

  testWidgets('composer text is vertically centred on the send button', (
    tester,
  ) async {
    final service = AiService(await settings(apiKey: 'sk-test'));
    await pumpDrawer(tester, service: service);

    final hint = tester.getCenter(find.text('Ask about this question...'));
    final send = tester.getCenter(find.byKey(AppKeys.aiChatSendButton));
    expect((hint.dy - send.dy).abs(), lessThan(1.0));

    await tester.enterText(find.byKey(AppKeys.aiChatInputField), 'Hello');
    await tester.pump();
    final typed = tester.getCenter(
      find.descendant(
        of: find.byKey(AppKeys.aiChatInputField),
        matching: find.byType(EditableText),
      ),
    );
    expect((typed.dy - send.dy).abs(), lessThan(1.0));
  });

  testWidgets('tapping a starter prompt sends it and shows the reply', (
    tester,
  ) async {
    final client = MockClient(
      (request) async => http.Response(
        'data: {"type":"response.output_text.delta","delta":"Four is even."}\n\n'
        'data: [DONE]\n\n',
        200,
      ),
    );
    final service = AiService(
      await settings(apiKey: 'sk-test'),
      client: client,
    );
    addTearDown(service.dispose);
    final repo = _MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    // The streaming indicator animates indefinitely, so pump in steps rather
    // than waiting for the tree to settle.
    for (var i = 0; i < 20 && repo.messages.length < 2; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.aiChatEmptyState), findsNothing);
    expect(find.text('Explain this question'), findsOneWidget);
    expect(find.textContaining('Four is even.'), findsOneWidget);
    expect(repo.messages.map((m) => m.isUser), [true, false]);
  });

  // ── Lifecycle ────────────────────────────────────────────────────────────

  /// Pumps frames (the status dots animate forever, so the tree never
  /// settles) until [condition] holds.
  Future<void> pumpUntil(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 40 && !condition(); i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  String sse(String text) =>
      'data: ${jsonEncode({'type': 'response.output_text.delta', 'delta': text})}\n\n';

  testWidgets('unconfigured tutor offers setup instead of prompts', (
    tester,
  ) async {
    final service = AiService(await settings());
    await pumpDrawer(tester, service: service);

    expect(find.text('Set up the AI Tutor'), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatOpenSettingsButton), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatSuggestion('explain')), findsNothing);
    final field = tester.widget<TextField>(
      find.byKey(AppKeys.aiChatInputField),
    );
    expect(field.enabled, isFalse);
  });

  testWidgets('provider errors show their reason and can be retried', (
    tester,
  ) async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) {
        return http.Response(
          '{"error":{"message":"Backend unavailable"}}',
          503,
        );
      }
      return http.Response('${sse('Recovered.')}data: [DONE]\n\n', 200);
    });
    final service = AiService(
      await settings(apiKey: 'sk-test'),
      client: client,
    );
    addTearDown(service.dispose);
    final repo = _MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();

    expect(
      find.text('The AI request failed: HTTP 503: Backend unavailable'),
      findsOneWidget,
    );
    expect(repo.messages.last.isInterrupted, isTrue);

    await tester.tap(find.byKey(AppKeys.aiChatRetryButton));
    await pumpUntil(
      tester,
      () => repo.messages.length == 2 && !repo.messages.last.isInterrupted,
    );
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsNothing);
    expect(find.textContaining('Recovered.'), findsOneWidget);
    expect(repo.messages.map((m) => m.text), [
      'Explain this question',
      'Recovered.',
    ]);
  });

  testWidgets('an empty response is reported instead of vanishing', (
    tester,
  ) async {
    final client = MockClient(
      (request) async => http.Response('data: [DONE]\n\n', 200),
    );
    final service = AiService(
      await settings(apiKey: 'sk-test'),
      client: client,
    );
    addTearDown(service.dispose);
    final repo = _MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();

    expect(find.textContaining('finished without an answer'), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsOneWidget);
  });

  testWidgets('status follows the turn and stop keeps the partial answer', (
    tester,
  ) async {
    final body = StreamController<List<int>>();
    final client = MockClient.streaming(
      (request, _) async => http.StreamedResponse(body.stream, 200),
    );
    final repoSettings = await settings(apiKey: 'sk-test');
    await repoSettings.setAiModel('gemini-3.8-flash'); // a reasoning preset
    final service = AiService(repoSettings, client: client);
    addTearDown(service.dispose);
    final repo = _MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    Finder status(String label) => find.descendant(
      of: find.byKey(AppKeys.aiChatTurnStatus),
      matching: find.text(label),
    );

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await pumpUntil(tester, () => status('Reasoning…').evaluate().isNotEmpty);
    expect(status('Reasoning…'), findsOneWidget);
    // Session controls are locked while a turn runs.
    expect(
      tester
          .widget<IconButton>(
            find.descendant(
              of: find.byKey(AppKeys.aiChatNewSessionButton),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    body.add(utf8.encode(sse('Partial')));
    await pumpUntil(
      tester,
      () => find.textContaining('Partial').evaluate().isNotEmpty,
    );
    expect(find.byKey(AppKeys.aiChatTurnStatus), findsNothing);

    await tester.tap(find.byKey(AppKeys.aiChatCancelButton));
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();

    final stopped = repo.messages.last;
    expect(stopped.text, 'Partial (Stopped)');
    expect(stopped.isInterrupted, isFalse);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsNothing);
    unawaited(body.close());
  });

  group('large text on a compact phone (ADR-0010)', () {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final variant = '${locale.languageCode} @ ${maxSupportedTextScale}x';

      testWidgets('empty session lays out ($variant)', (tester) async {
        final service = AiService(await settings(apiKey: 'sk-test'));
        await pumpDrawer(
          tester,
          service: service,
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
        );
        expect(find.byKey(AppKeys.aiChatEmptyState), findsOneWidget);
      });

      testWidgets('keyboard leaves room for chat and large text ($variant)', (
        tester,
      ) async {
        final repo = _MemoryChatRepository();
        await repo.createSession(_question.id, 'First');
        await repo.createSession(_question.id, 'Second');
        await pumpDrawer(
          tester,
          service: AiService(await settings(apiKey: 'k')),
          repo: repo,
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
          dark: true,
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.enterText(
          find.byKey(AppKeys.aiChatInputField),
          'One\nTwo\nThree\nFour\nFive',
        );
        await tester.pumpAndSettle();
        final send = tester.getRect(find.byKey(AppKeys.aiChatSendButton));
        expect(send.bottom, lessThanOrEqualTo(compactPhoneSize.height - 260));
        expect(send.shortestSide, greaterThanOrEqualTo(48));
        expect(
          tester.getSize(find.byKey(AppKeys.aiChatEmptyState)).height,
          greaterThan(40),
        );
      });

      testWidgets('conversation lays out ($variant)', (tester) async {
        final service = AiService(await settings(apiKey: 'sk-test'));
        final repo = _MemoryChatRepository();
        final session = await repo.createSession(_question.id, 'Explain');
        await repo.saveMessage(
          ChatMessage(
            sessionId: session.id,
            text: 'Why is this the answer, step by step, in detail?',
            isUser: true,
            timestamp: 1,
          ),
        );
        await repo.saveMessage(
          ChatMessage(
            sessionId: session.id,
            text:
                '## Short answer\n\nBecause the premise holds.\n\n'
                '- First, consider the definition carefully.\n'
                '- Then apply it to every option in turn.',
            isUser: false,
            timestamp: 2,
          ),
        );
        await pumpDrawer(
          tester,
          service: service,
          repo: repo,
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
        );
        expect(find.textContaining('Because the premise'), findsOneWidget);
      });

      testWidgets('unconfigured tutor lays out ($variant)', (tester) async {
        final service = AiService(await settings());
        await pumpDrawer(
          tester,
          service: service,
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
        );
      });
    }
  });

  testWidgets('drawer meets touch-target, labelling, and contrast guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final service = AiService(await settings(apiKey: 'sk-test'));
    final repo = _MemoryChatRepository();
    await repo.createSession(_question.id, 'Explain');
    await pumpDrawer(tester, service: service, repo: repo);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
