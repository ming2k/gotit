import 'dart:async';
import 'dart:convert';

import 'package:ezp/ezp.dart';
import 'package:flutter_math_fork/flutter_math.dart' show Math;
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/core/theme/app_theme.dart';
import 'package:gotit/data/models/ai_quick_prompt.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/models/question.dart';
import 'package:gotit/data/models/user_answer.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/dev/simulated_tutor.dart';
import 'package:gotit/domain/services/ai_service.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/screens/practice/ai_chat_controller.dart';
import 'package:gotit/ui/screens/practice/components/ai_chat_drawer.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart';
import '../support/fixtures.dart';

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
    await repo.switchProvider('custom');
    await repo.setAiBaseUrl('https://gateway.example.test');
    await repo.setAiModel('gpt-4o');
    if (apiKey.isNotEmpty) await repo.setAiApiKey(apiKey);
    return repo;
  }

  Future<void> allowSharing(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.confirmationDialog), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
    await tester.pump();
  }

  Future<void> pumpDrawer(
    WidgetTester tester, {
    required AiService service,
    MemoryChatRepository? repo,
    AiChatController? controller,
    UserAnswer? answer,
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
              answer: answer,
              controller:
                  controller ??
                  AiChatController(
                    _question,
                    repo ?? MemoryChatRepository(),
                    service,
                  ),
            ),
          ),
        ),
      ),
    );
    if (controller?.busy ?? false) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
  }

  testWidgets('offline tutor streams a sample without a key', (tester) async {
    final config = await settings();
    expect(config.aiApiKey, isEmpty);
    final service = SimulatedTutor(config);
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    final chat = AiChatController(_question, repo, service);
    addTearDown(chat.dispose);
    await pumpDrawer(tester, service: service, controller: chat);
    expect(find.text('模拟流 · Offline'), findsOneWidget);
    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Reasoning…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(AppKeys.aiChatLiveReply), findsOneWidget);
    final partial = chat.delta;
    expect(partial, contains('离线模拟'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(chat.delta.length, greaterThan(partial.length));
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(chat.busy, isFalse);
    expect(repo.messages.last.text, contains('本轮模拟已完成'));
    expect(repo.messages.last.isInterrupted, isFalse);
    expect(config.aiApiKey, isEmpty);
  });

  testWidgets('header shows the active model under the title', (tester) async {
    final service = AiService(await settings(apiKey: 'sk-test'));
    await pumpDrawer(tester, service: service);

    expect(find.text('AI Tutor'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(AppKeys.aiChatModelLabel),
        matching: find.text('GPT-4o'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('switching chats restores each unsent draft', (tester) async {
    final repo = MemoryChatRepository();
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
    final repo = MemoryChatRepository();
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

  testWidgets('setup fits its content and creates no empty sessions', (
    tester,
  ) async {
    final repo = MemoryChatRepository();
    final service = AiService(await settings());
    await pumpDrawer(
      tester,
      service: service,
      repo: repo,
      surface: const Size(390, 844),
      dark: true,
    );
    final sheet = tester.getRect(find.byKey(AppKeys.aiChatDrawer));
    final action = tester.getRect(find.byKey(AppKeys.aiChatOpenSettingsButton));
    expect(sheet.height, lessThan(300));
    expect(sheet.bottom, 844);
    expect(action.width, greaterThanOrEqualTo(340));
    expect(action.height, greaterThanOrEqualTo(48));
    expect(sheet.bottom - action.bottom, lessThanOrEqualTo(24));
    final semantics = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();
    expect(repo.sessions, isEmpty);
    expect(find.text('AI Tutor'), findsOneWidget);
    expect(find.text('Add API key'), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatCloseButton).hitTestable(), findsOneWidget);
    for (final key in [
      AppKeys.aiChatNewSessionButton,
      AppKeys.aiChatClearButton,
      AppKeys.aiChatModelLabel,
      AppKeys.aiChatInputField,
      AppKeys.aiChatSendButton,
      AppKeys.aiChatSuggestion('explain'),
    ]) {
      expect(find.byKey(key), findsNothing);
    }
  });

  testWidgets('empty session offers starter prompts and disables send', (
    tester,
  ) async {
    final service = AiService(await settings(apiKey: 'sk-test'));
    await pumpDrawer(tester, service: service);

    expect(find.byKey(AppKeys.aiChatEmptyState), findsOneWidget);
    for (final id in [
      'hint',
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

  testWidgets('prompt cards pair up and keep long-press previews', (
    tester,
  ) async {
    final service = AiService(await settings(apiKey: 'test'));
    addTearDown(service.dispose);
    await pumpDrawer(
      tester,
      service: service,
      surface: const Size(390, 844),
      dark: true,
      answer: const UserAnswer(
        responses: ['A'],
        isCorrect: false,
        answeredAt: 1,
      ),
    );
    Rect card(String id) =>
        tester.getRect(find.byKey(AppKeys.aiChatSuggestion(id)));
    final featured = card('explain');
    final mistake = card('mistake');
    final why = card('why_answer');
    expect(featured.left, why.left);
    expect(featured.right, lessThan(mistake.left));
    expect(featured.top, mistake.top);
    expect(featured.bottom, mistake.bottom);
    expect(mistake.bottom, lessThan(why.top));
    expect(mistake.height, greaterThanOrEqualTo(48));
    expect(
      find.descendant(
        of: find.byKey(AppKeys.aiChatSuggestion('explain')),
        matching: find.byType(Icon),
      ),
      findsOneWidget,
    );
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Explain it'), findsOneWidget);
    expect(find.bySemanticsLabel('Explain this question'), findsOneWidget);
    await tester.longPress(find.byKey(AppKeys.aiChatSuggestion('mistake')));
    await tester.pumpAndSettle();
    expect(find.text('I answered A. Where did I go wrong?'), findsOneWidget);
    expect(find.byKey(AppKeys.confirmationDialog), findsNothing);
  });

  testWidgets('quick prompt customization updates the drawer without sending', (
    tester,
  ) async {
    final config = await settings(apiKey: 'test');
    final service = AiService(config);
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    final chat = AiChatController(_question, repo, service);
    addTearDown(chat.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: config,
        child: localizedApp(Scaffold(body: AiChatDrawer(controller: chat))),
      ),
    );
    await tester.pumpAndSettle();
    await config.setAiQuickPrompts([
      for (final prompt in config.aiQuickPrompts)
        prompt.copyWith(enabled: prompt.id != 'explain'),
    ]);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.aiChatSuggestion('explain')), findsNothing);
    expect(
      tester.widget(find.byKey(AppKeys.aiChatSuggestion('hint'))),
      isA<FilledButton>(),
    );

    await config.setAiQuickPrompts([
      for (final prompt in config.aiQuickPrompts)
        prompt.copyWith(enabled: false),
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Edit'), findsNothing);
    expect(find.byKey(AppKeys.aiChatInputField).hitTestable(), findsOneWidget);
    expect(repo.messages, isEmpty);
    await config.resetAiQuickPrompts();
    await tester.pumpAndSettle();
    expect(find.text('Explain it'), findsOneWidget);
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
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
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

  testWidgets('custom prompts send the configured message only after consent', (
    tester,
  ) async {
    final config = await settings(apiKey: 'test');
    final prompt = AiQuickPrompt.custom(
      label: 'Practice more',
      prompt: 'Give me another example.',
    );
    await config.setAiQuickPrompts([prompt, ...config.aiQuickPrompts]);
    final service = AiService(
      config,
      client: MockClient((_) async => http.Response('data: [DONE]\n\n', 200)),
    );
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);
    final shortcut = find.byKey(AppKeys.aiChatSuggestion(prompt.id));
    expect(tester.widget(shortcut), isA<FilledButton>());
    expect(find.text('Practice more'), findsOneWidget);
    await tester.tap(shortcut);
    await tester.pumpAndSettle();
    expect(repo.messages, isEmpty);
    await allowSharing(tester);
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();
    expect(repo.messages.first.text, 'Give me another example.');
  });

  testWidgets('consent precedes history and network and can be withdrawn', (
    tester,
  ) async {
    final config = await settings(apiKey: 'stored-key');
    await config.setAiBaseUrl('https://gateway.example.test:8443/private/path');
    final requests = <http.Request>[];
    final service = AiService(
      config,
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('${sse('OK')}data: [DONE]\n\n', 200);
      }),
    );
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);
    final input = find.byKey(AppKeys.aiChatInputField);
    final send = find.byKey(AppKeys.aiChatSendButton);
    const draft = '  My unsent question  ';
    await tester.enterText(input, draft);
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.textContaining('Custom Gateway'), findsOneWidget);
    expect(
      find.textContaining('https://gateway.example.test:8443'),
      findsOneWidget,
    );
    expect(find.textContaining('private/path'), findsNothing);
    expect(find.textContaining('stored-key'), findsNothing);
    expect(find.textContaining('chat’s history'), findsOneWidget);
    expect(requests, isEmpty);
    expect(repo.messages, isEmpty);
    await tester.tap(find.byKey(AppKeys.dialogCancelButton));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, draft);
    expect(repo.messages, isEmpty);
    expect(requests, isEmpty);

    await tester.tap(send);
    await allowSharing(tester);
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();
    expect(requests.single.url.origin, 'https://gateway.example.test:8443');
    expect(requests.single.followRedirects, isFalse);
    expect(repo.messages.first.text, draft.trim());
    await tester.tap(find.byKey(AppKeys.aiConsentRevoke));
    await tester.pumpAndSettle();
    expect(service.canSendToTutor, isFalse);
    expect(find.byKey(AppKeys.aiConsentRevoke), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Still private');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.confirmationDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, 'Still private');
    expect(requests, hasLength(1));
    expect(repo.messages, hasLength(2));
  });

  testWidgets('a retry cannot send history to a new or changed recipient', (
    tester,
  ) async {
    final config = await settings(apiKey: 'stored-key');
    var requests = 0;
    final service = AiService(
      config,
      client: MockClient((_) async {
        requests++;
        return http.Response('unavailable', 503);
      }),
    );
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);
    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
    await pumpUntil(tester, () => repo.messages.length == 2);
    await tester.pumpAndSettle();
    await config.setAiBaseUrl('https://second.example.test');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.aiConsentRevoke), findsNothing);
    await tester.tap(find.byKey(AppKeys.aiChatRetryButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('https://second.example.test'), findsOneWidget);
    await config.setAiBaseUrl('https://third.example.test');
    await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(repo.messages, hasLength(2));
    expect(repo.messages.last.isInterrupted, isTrue);
    expect(service.canSendToTutor, isFalse);
  });

  testWidgets('a change during a local write cannot redirect a pending turn', (
    tester,
  ) async {
    final config = await settings(apiKey: 'stored-key');
    var requests = 0;
    final service = AiService(
      config,
      client: MockClient((_) async {
        requests++;
        return http.Response('unexpected', 400);
      }),
    );
    addTearDown(service.dispose);
    final chat = AiChatController(_question, MemoryChatRepository(), service);
    addTearDown(chat.dispose);
    await pumpDrawer(tester, service: service, controller: chat);
    final l10n = tester.element(find.byKey(AppKeys.aiChatDrawer)).l10n;
    expect(await chat.send(l10n, text: 'Not approved'), isFalse);
    expect(chat.messages, isEmpty);
    expect(service.allowSharing(service.recipient!), isTrue);
    final write = chat.send(l10n, text: 'Approved');
    final update = config.setAiBaseUrl('https://changed.example.test');
    await update;
    await write;
    await tester.pumpAndSettle();
    expect(requests, 0);
    expect(chat.messages.last.isInterrupted, isTrue);
    expect(chat.messages.last.text, l10n.aiConsentChanged);
  });

  testWidgets('adding a key returns to this question without sending', (
    tester,
  ) async {
    final config = await settings();
    final repo = MemoryChatRepository();
    final service = AiService(config);
    final controller = AiChatController(_question, repo, service);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: config,
        child: localizedApp(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AiChatDrawer(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.aiChatOpenSettingsButton));
    await tester.pumpAndSettle();
    final field = find.byKey(AppKeys.aiApiKeyField);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'test-only');
    // Pop before the debounced secure-store write completes.
    Navigator.of(tester.element(field)).pop();
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.aiChatInputField), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatSuggestion('hint')), findsOneWidget);
    expect(repo.sessions.single.questionId, _question.id);
    expect(repo.messages, isEmpty);
    await config.setAiApiKey('');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.aiChatOpenSettingsButton), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatInputField), findsNothing);
    expect(repo.sessions, hasLength(1));
  });

  testWidgets('without a key previous replies stay readable and deletable', (
    tester,
  ) async {
    final repo = MemoryChatRepository();
    final original = await repo.createSession(_question.id);
    await repo.saveMessage(
      ChatMessage(
        sessionId: original.id,
        isUser: false,
        text: 'Saved explanation',
        timestamp: 1,
      ),
    );
    await repo.saveMessage(
      ChatMessage(
        sessionId: original.id,
        isUser: false,
        isInterrupted: true,
        text: 'Connection lost',
        timestamp: 2,
      ),
    );
    final empty = await repo.createSession(_question.id);
    await pumpDrawer(
      tester,
      service: AiService(await settings()),
      repo: repo,
      surface: const Size(390, 844),
    );
    expect(find.textContaining('Saved explanation'), findsOneWidget);
    expect(find.byKey(AppKeys.aiChatInputField), findsNothing);
    expect(find.byKey(AppKeys.aiChatNewSessionButton), findsNothing);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsNothing);
    expect(find.byKey(AppKeys.aiChatOpenSettingsButton), findsOneWidget);
    expect(
      tester.getSize(find.byKey(AppKeys.aiChatDrawer)).height,
      closeTo(844 * .72, .1),
    );
    await tester.tap(find.byKey(AppKeys.aiChatClearButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.dialogConfirmButton));
    await tester.pumpAndSettle();
    expect(repo.sessions.single.id, empty.id);
    expect(find.byKey(AppKeys.aiChatClearButton), findsNothing);
    expect(find.byKey(AppKeys.aiChatOpenSettingsButton), findsOneWidget);
    expect(
      tester.getSize(find.byKey(AppKeys.aiChatDrawer)).height,
      lessThan(300),
    );
  });

  test('hiding answers also hides inline cloze solutions', () async {
    final config = await settings();
    await config.setAiContextIncludeAnswer(false);
    final service = AiService(config);
    addTearDown(service.dispose);
    expect(
      service.buildQuestionContext(clozeQuestion),
      isNot(contains('mitochondria')),
    );
  });

  for (final (id, question, correct) in [
    ('simpler', _question, true),
    ('mistake', _question, false),
    ('missed', multiSelectQuestion, false),
  ]) {
    testWidgets('offers $id for a graded response without auto-sending', (
      tester,
    ) async {
      final service = AiService(await settings(apiKey: 'test'));
      final repo = MemoryChatRepository();
      final chat = AiChatController(question, repo, service);
      addTearDown(service.dispose);
      addTearDown(chat.dispose);
      await pumpDrawer(
        tester,
        service: service,
        controller: chat,
        answer: UserAnswer(
          questionId: question.id,
          bookId: question.bookId,
          responses: [correct ? 'B' : 'A'],
          isCorrect: correct,
          answeredAt: 1,
        ),
      );
      final explain = find.byKey(AppKeys.aiChatSuggestion('explain'));
      final contextual = find.byKey(AppKeys.aiChatSuggestion(id));
      expect(
        tester.getTopLeft(explain).dx,
        lessThan(tester.getTopLeft(contextual).dx),
      );
      expect(find.byKey(AppKeys.aiChatSuggestion('hint')), findsNothing);
      expect(repo.messages, isEmpty);
    });
  }

  testWidgets('passage prompt respects the context preference', (tester) async {
    final config = await settings(apiKey: 'test');
    final service = AiService(config);
    final chat = AiChatController(
      _question.copyWith(parentContent: 'Passage'),
      MemoryChatRepository(),
      service,
    );
    addTearDown(service.dispose);
    addTearDown(chat.dispose);
    await pumpDrawer(tester, service: service, controller: chat);
    expect(find.byKey(AppKeys.aiChatSuggestion('evidence')), findsOneWidget);
    await config.setAiContextIncludeStem(false);
    await pumpDrawer(tester, service: service, controller: chat);
    expect(find.byKey(AppKeys.aiChatSuggestion('evidence')), findsNothing);
  });

  testWidgets('completed replies have no regeneration action', (tester) async {
    final service = AiService(await settings(apiKey: 'test'));
    final repo = MemoryChatRepository();
    addTearDown(service.dispose);
    final session = await repo.createSession(_question.id);
    await repo.saveMessage(
      ChatMessage(
        sessionId: session.id,
        text: 'My prompt',
        isUser: true,
        timestamp: 1,
      ),
    );
    await repo.saveMessage(
      ChatMessage(
        sessionId: session.id,
        text: 'Old reply',
        isUser: false,
        timestamp: 2,
      ),
    );
    await pumpDrawer(tester, service: service, repo: repo);
    expect(find.text('Old reply'), findsOneWidget);
    expect(find.text('Regenerate'), findsNothing);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsNothing);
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
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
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
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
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
    await repoSettings.setAiModel('deepseek-reasoner'); // a reasoning preset
    final service = AiService(repoSettings, client: client);
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    await pumpDrawer(tester, service: service, repo: repo);

    Finder status(String label) => find.descendant(
      of: find.byKey(AppKeys.aiChatTurnStatus),
      matching: find.text(label),
    );

    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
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
    expect(find.text('Regenerate'), findsNothing);
    expect(find.byKey(AppKeys.aiChatRetryButton), findsNothing);
    unawaited(body.close());
  });

  testWidgets('stop during the user write prevents a late request', (
    tester,
  ) async {
    var requests = 0;
    final service = AiService(
      await settings(apiKey: 'sk-test'),
      client: MockClient((_) async {
        requests++;
        return http.Response('data: [DONE]\n\n', 200);
      }),
    );
    addTearDown(service.dispose);
    final chat = AiChatController(_question, MemoryChatRepository(), service);
    addTearDown(chat.dispose);
    await pumpDrawer(tester, service: service, controller: chat);
    final l10n = tester.element(find.byKey(AppKeys.aiChatDrawer)).l10n;
    expect(service.allowSharing(service.recipient!), isTrue);
    final sending = chat.send(l10n, text: 'Hello');
    await chat.stop();
    await sending;
    await tester.pumpAndSettle();
    expect(chat.busy, isFalse);
    expect(chat.messages.single.text, 'Hello');
    expect(requests, 0);
  });

  testWidgets(
    'turns survive sheet dismissal and complete on their own questions',
    (tester) async {
      final first = StreamController<List<int>>();
      final second = StreamController<List<int>>();
      var requests = 0;
      final service = AiService(
        await settings(apiKey: 'sk-test'),
        client: MockClient.streaming(
          (request, _) async => http.StreamedResponse(
            requests++ == 0 ? first.stream : second.stream,
            200,
          ),
        ),
      );
      addTearDown(service.dispose);
      final repo = MemoryChatRepository();
      final a = AiChatController(_question, repo, service);
      final b = AiChatController(_question.copyWith(id: 8), repo, service);
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      await pumpDrawer(tester, service: service, controller: a);
      await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
      await allowSharing(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      first.add(utf8.encode(sse('第一')));
      await pumpUntil(tester, () => a.delta == '第一');
      await pumpDrawer(tester, service: service, controller: b);
      expect(find.textContaining('第一'), findsNothing);
      await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpDrawer(tester, service: service, controller: a);
      expect(find.byKey(AppKeys.aiChatLiveReply), findsOneWidget);
      expect(find.textContaining('第一'), findsOneWidget);
      expect(find.byKey(AppKeys.aiChatCancelButton), findsOneWidget);
      second.add(utf8.encode(sse('第二题')));
      unawaited(second.close());
      await pumpUntil(tester, () => !b.busy);
      expect(find.textContaining('第二题'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      first.add(utf8.encode(sse('题')));
      unawaited(first.close());
      await pumpUntil(tester, () => !a.busy);
      await pumpDrawer(tester, service: service, controller: a);
      expect(find.textContaining('第一题'), findsOneWidget);
      expect(requests, 2);
      expect((await repo.getChatHistory(a.sessionId!)).map((m) => m.text), [
        'Explain this question',
        '第一题',
      ]);
      expect((await repo.getChatHistory(b.sessionId!)).map((m) => m.text), [
        'Explain this question',
        '第二题',
      ]);
    },
  );

  testWidgets('leaving practice saves a stopped partial only once', (
    tester,
  ) async {
    final body = StreamController<List<int>>();
    final service = AiService(
      await settings(apiKey: 'sk-test'),
      client: MockClient.streaming(
        (request, _) async => http.StreamedResponse(body.stream, 200),
      ),
    );
    addTearDown(service.dispose);
    final repo = MemoryChatRepository();
    final chat = AiChatController(_question, repo, service);
    await pumpDrawer(tester, service: service, controller: chat);
    await tester.tap(find.byKey(AppKeys.aiChatSuggestion('explain')));
    await allowSharing(tester);
    body.add(utf8.encode(sse('Partial')));
    await pumpUntil(tester, () => chat.delta == 'Partial');
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
    body.add(utf8.encode(sse('late')));
    unawaited(body.close());
    await tester.pumpAndSettle();
    expect(repo.messages.map((m) => m.text), [
      'Explain this question',
      'Partial (Stopped)',
    ]);
  });

  testWidgets(
    'Chinese emphasis, line breaks, code and math coexist in a reply',
    (tester) async {
      final service = AiService(await settings(apiKey: 'sk-test'));
      final repo = MemoryChatRepository();
      final session = await repo.createSession(_question.id);
      await repo.saveMessage(
        ChatMessage(
          sessionId: session.id,
          isUser: false,
          timestamp: 1,
          text:
              '答案是**「偶数」**因为\n四可以被二整除。\n\n'
              r'- **公式：**这里有 $2+2$。'
              '\n\n'
              '`**「示例」**`',
        ),
      );
      await pumpDrawer(
        tester,
        service: service,
        repo: repo,
        locale: const Locale('zh'),
        textScale: 2,
        surface: compactPhoneSize,
      );
      expect(find.textContaining('答案是「偶数」因为\n四可以'), findsOneWidget);
      expect(find.textContaining('公式：这里有'), findsOneWidget);
      expect(find.byType(Math), findsOneWidget);
      expect(find.textContaining('**「示例」**'), findsOneWidget);
    },
  );

  group('large text on a compact phone (ADR-0010)', () {
    for (final locale in const [Locale('en'), Locale('zh')]) {
      final variant = '${locale.languageCode} @ ${maxSupportedTextScale}x';

      testWidgets('sharing disclosure and withdrawal fit ($variant)', (
        tester,
      ) async {
        final service = AiService(
          await settings(apiKey: 'test'),
          client: MockClient(
            (_) async => http.Response('${sse('OK')}data: [DONE]\n\n', 200),
          ),
        );
        addTearDown(service.dispose);
        final repo = MemoryChatRepository();
        await pumpDrawer(
          tester,
          service: service,
          repo: repo,
          locale: locale,
          textScale: maxSupportedTextScale,
          surface: compactPhoneSize,
        );
        final input = find.byKey(AppKeys.aiChatInputField);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.enterText(input, 'Hi');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(AppKeys.aiChatSendButton));
        await tester.pumpAndSettle();
        for (final key in [
          AppKeys.dialogCancelButton,
          AppKeys.dialogConfirmButton,
        ]) {
          final button = find.byKey(key).hitTestable();
          expect(tester.getSize(button).shortestSide, greaterThanOrEqualTo(48));
        }
        tester.view.viewInsets = const FakeViewPadding();
        await allowSharing(tester);
        await pumpUntil(tester, () => repo.messages.length == 2);
        await tester.pumpAndSettle();
        final lock = find.byKey(AppKeys.aiConsentRevoke).hitTestable();
        expect(tester.getSize(lock).shortestSide, greaterThanOrEqualTo(48));
      });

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
        final explain = find.byKey(AppKeys.aiChatSuggestion('explain'));
        final hint = find.byKey(AppKeys.aiChatSuggestion('hint'));
        expect(
          tester.getRect(explain).bottom,
          lessThan(tester.getRect(hint).top),
        );
        final last = find.byKey(AppKeys.aiChatSuggestion('key_concept'));
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(last.hitTestable()).height,
          greaterThanOrEqualTo(48),
        );
      });

      testWidgets('keyboard leaves room for chat and large text ($variant)', (
        tester,
      ) async {
        final repo = MemoryChatRepository();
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
        final repo = MemoryChatRepository();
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
        final setupButton = find.byKey(AppKeys.aiChatOpenSettingsButton);
        await tester.ensureVisible(setupButton);
        await tester.pumpAndSettle();
        expect(setupButton.hitTestable(), findsOneWidget);
        expect(tester.getSize(setupButton).height, greaterThanOrEqualTo(48));
        expect(find.byKey(AppKeys.aiChatInputField), findsNothing);
        final handle = tester.ensureSemantics();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  });

  testWidgets('drawer meets touch-target, labelling, and contrast guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final service = AiService(await settings(apiKey: 'sk-test'));
    final repo = MemoryChatRepository();
    await repo.createSession(_question.id, 'Explain');
    await pumpDrawer(tester, service: service, repo: repo);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
