import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/models/haptic_mode.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/domain/services/feedback_service.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:gotit/ui/screens/settings/practice_settings_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  setUpAll(useWidgetSqlite);
  final harness = AppHarness();
  tearDown(harness.tearDown);

  for (final locale in [const Locale('en'), const Locale('zh')]) {
    testWidgets('haptic modes at 2x on compact mobile ($locale)', (
      tester,
    ) async {
      await tester.runAsync(() => harness.setUp());
      expect(harness.settings.hapticMode, HapticMode.off);
      await harness.pump(
        tester,
        const PracticeSettingsScreen(),
        locale: locale,
        surface: const Size(320, 568),
        textScale: 2,
      );
      final tile = find.byKey(AppKeys.hapticModeTile);
      for (final mode in [
        HapticMode.gentle,
        HapticMode.standard,
        HapticMode.off,
      ]) {
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        final option = find.byKey(AppKeys.hapticOption(mode.name));
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(harness.settings.hapticMode, mode);
      }
    });
  }

  final pulses = <Pulse>[];
  final sounds = <String>[];
  Future<void> start(WidgetTester tester, {bool multi = false}) async {
    pulses.clear();
    sounds.clear();
    await tester.runAsync(() async {
      await harness.setUp(
        preferences: {
          SettingsRepository.keyHapticMode: HapticMode.standard.name,
          SettingsRepository.keySoundEffects: true,
          SettingsRepository.keyAutoAdvance: false,
        },
      );
      await harness.seedChemistryBook();
      if (multi) await harness.db.update('questions', {'answer': '["A","B"]'});
    });
    await harness.pump(
      tester,
      PracticeScreen(
        bookId: 1,
        feedbackService: FeedbackService(
          pulse: (p) async => pulses.add(p),
          playSound: (s) async => sounds.add(s),
        ),
      ),
    );
  }

  testWidgets(
    'single answer grades once and only a wrong retry earns recovery',
    (tester) async {
      await start(tester);
      Future<void> tap(Key key) =>
          harness.tapWithIo(tester, find.byKey(key).hitTestable());
      await tap(AppKeys.quizChoiceCard('B'));
      expect(pulses, [Pulse.selection]);
      await tap(AppKeys.practiceMoreMenu);
      await tap(AppKeys.practiceResetButton);
      await tap(AppKeys.quizChoiceCard('A'));
      expect(pulses, [Pulse.selection, Pulse.light, Pulse.medium]);
      await tap(AppKeys.practiceMoreMenu);
      await tap(AppKeys.practiceResetButton);
      await tap(AppKeys.quizChoiceCard('A'));
      expect(sounds, [
        'audio/wrong.mp3',
        'audio/recovered.mp3',
        'audio/streak_2.mp3',
      ]);
      expect(pulses.last, Pulse.light);
      await harness.drain(tester);
    },
  );

  testWidgets('star and multiple choice toggles never grade', (tester) async {
    await start(tester, multi: true);
    await harness.tapWithIo(tester, find.byKey(AppKeys.practiceStarButton));
    for (final key in ['A', 'A', 'B', 'A']) {
      await tester.tap(find.byKey(AppKeys.quizChoiceCard(key)).hitTestable());
      await tester.pumpAndSettle();
    }
    expect(pulses, List.filled(5, Pulse.selection));
    expect(sounds, isEmpty);
    await harness.tapWithIo(
      tester,
      find.byKey(AppKeys.choiceSubmitButton).hitTestable(),
    );
    expect(pulses, hasLength(6));
    expect(pulses.last, Pulse.light);
    expect(sounds, ['audio/streak_1.mp3']);
    await harness.drain(tester);
  });
}
