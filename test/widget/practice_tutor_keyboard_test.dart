import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/config/app_environment.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/dev/dev_ai_mode.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  final harness = AppHarness();
  final input = find.byKey(AppKeys.aiChatInputField);
  setUpAll(useWidgetSqlite);
  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
  });
  tearDown(harness.tearDown);

  Future<void> start(WidgetTester tester, {DevAiMode mode = DevAiMode.auto}) =>
      harness.pump(
        tester,
        Provider.value(
          value: AppEnvironment.dev(
            demoSeederFactory: (_) => throw UnimplementedError(),
            practiceTutorFactory: mode.tutorFactory,
          ),
          child: const PracticeScreen(bookId: 1),
        ),
      );

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  bool focused(WidgetTester tester) =>
      tester.widget<TextField>(input).focusNode!.hasFocus;

  test('explicit AI_MODE wins over the legacy mock flag', () {
    expect(DevAiMode.parse(null, legacyMock: false), DevAiMode.auto);
    expect(DevAiMode.parse(null, legacyMock: true), DevAiMode.mock);
    expect(DevAiMode.parse('real', legacyMock: true), DevAiMode.real);
    expect(DevAiMode.parse('mock', legacyMock: false), DevAiMode.mock);
    expect(DevAiMode.parse('auto', legacyMock: true), DevAiMode.auto);
    expect(
      () => DevAiMode.parse('typo', legacyMock: false),
      throwsArgumentError,
    );
  });

  testWidgets('IME confirmation does not submit and slash works after blur', (
    tester,
  ) async {
    await start(tester);
    await press(tester, LogicalKeyboardKey.keyT);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'pin',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 0, end: 3),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byKey(AppKeys.aiChatCancelButton), findsNothing);
    expect(tester.widget<TextField>(input).controller!.text, 'pin');
    tester.widget<TextField>(input).focusNode!.unfocus();
    await tester.pumpAndSettle();
    expect(focused(tester), isFalse);
    await press(tester, LogicalKeyboardKey.slash);
    expect(focused(tester), isTrue);
    await harness.drain(tester);
  });

  testWidgets(
    'T restores draft, slash focuses, Escape steps out, Enter sends',
    (tester) async {
      await start(tester);
      await press(tester, LogicalKeyboardKey.keyT);
      expect(focused(tester), isTrue);
      await tester.enterText(input, 'draft');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(tester.widget<TextField>(input).controller!.text, 'draft\n');
      await press(tester, LogicalKeyboardKey.escape);
      expect(focused(tester), isFalse);
      await press(tester, LogicalKeyboardKey.slash);
      expect(focused(tester), isTrue);
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.escape);
      expect(input, findsNothing);
      await press(tester, LogicalKeyboardKey.keyT);
      expect(focused(tester), isTrue);
      expect(tester.widget<TextField>(input).controller!.text, 'draft\n');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byKey(AppKeys.aiChatCancelButton), findsOneWidget);
      expect(focused(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(input, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(focused(tester), isFalse);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.keyT);
      expect(focused(tester), isFalse);
      expect(await harness.db.query('ai_chat_sessions'), isEmpty);
      await harness.drain(tester);
    },
  );

  testWidgets(
    'touch does not autofocus and auto mode isolates drafts when key changes',
    (tester) async {
      await start(tester);
      await tester.tap(find.byKey(AppKeys.practiceAskAiButton));
      await tester.pumpAndSettle();
      expect(focused(tester), isFalse);
      expect(find.text('模拟流 · Offline'), findsOneWidget);
      await tester.enterText(input, 'offline');
      await harness.settings.setAiApiKey('test-only');
      await tester.pumpAndSettle();
      expect(find.text('模拟流 · Offline'), findsNothing);
      expect(tester.widget<TextField>(input).controller!.text, isEmpty);
      await tester.enterText(input, 'real');
      await harness.settings.setAiApiKey('');
      await tester.pumpAndSettle();
      expect(find.text('模拟流 · Offline'), findsOneWidget);
      expect(tester.widget<TextField>(input).controller!.text, 'offline');
      await harness.settings.setAiApiKey('test-only');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(input).controller!.text, 'real');
      await harness.drain(tester);
    },
  );

  testWidgets('forced real without credentials still shows setup', (
    tester,
  ) async {
    await start(tester, mode: DevAiMode.real);
    await press(tester, LogicalKeyboardKey.keyT);
    expect(find.byKey(AppKeys.aiChatOpenSettingsButton), findsOneWidget);
    expect(input, findsNothing);
    await harness.drain(tester);
  });

  testWidgets('forced mock ignores configured key', (tester) async {
    await harness.settings.setAiApiKey('test-only');
    await start(tester, mode: DevAiMode.mock);
    await press(tester, LogicalKeyboardKey.keyT);
    expect(find.text('模拟流 · Offline'), findsOneWidget);
    await harness.drain(tester);
  });
}
