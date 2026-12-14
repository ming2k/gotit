import 'package:confetti/confetti.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/core/constants/app_keys.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/ui/screens/practice/practice_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

/// The confetti celebration is decorative: it plays only for a correct answer
/// when enabled in Practice & Feedback settings, never when the OS asks to
/// reduce motion (ADR-0010), and never blocks input or reaches assistive
/// technologies.
void main() {
  setUpAll(useFfiSqlite);

  final harness = AppHarness();
  tearDown(harness.tearDown);

  ConfettiControllerState confettiState(WidgetTester tester) => tester
      .widget<ConfettiWidget>(find.byKey(AppKeys.practiceConfetti))
      .confettiController
      .state;

  Future<void> answer(
    WidgetTester tester, {
    required String choice,
    bool confettiEnabled = true,
    bool disableAnimations = false,
  }) async {
    // Real SQLite I/O must run outside the test's fake-async zone.
    await tester.runAsync(
      () => harness.setUp(
        preferences: {SettingsRepository.keyConfettiEffect: confettiEnabled},
      ),
    );
    await tester.runAsync(harness.seedChemistryBook);
    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1),
      disableAnimations: disableAnimations,
    );
    expect(confettiState(tester), ConfettiControllerState.stopped);
    await harness.tapWithIo(
      tester,
      find.byKey(AppKeys.quizChoiceCard(choice)),
      settle: false,
    );
  }

  testWidgets('plays for a correct answer when enabled', (tester) async {
    await answer(tester, choice: 'A');
    expect(confettiState(tester), ConfettiControllerState.playing);
    await harness.drain(tester);
  });

  testWidgets('stays still for a wrong answer', (tester) async {
    await answer(tester, choice: 'B');
    expect(confettiState(tester), ConfettiControllerState.stopped);
    await harness.drain(tester);
  });

  testWidgets('stays still when disabled in settings', (tester) async {
    await answer(tester, choice: 'A', confettiEnabled: false);
    expect(confettiState(tester), ConfettiControllerState.stopped);
    await harness.drain(tester);
  });

  testWidgets('stays still when the OS asks to reduce motion', (tester) async {
    await answer(tester, choice: 'A', disableAnimations: true);
    expect(confettiState(tester), ConfettiControllerState.stopped);
    await harness.drain(tester);
  });

  testWidgets('overlay never intercepts taps or reaches semantics', (
    tester,
  ) async {
    await answer(tester, choice: 'A');
    final confetti = find.byKey(AppKeys.practiceConfetti);
    expect(
      find.ancestor(
        of: confetti,
        matching: find.byWidgetPredicate(
          (w) => w is IgnorePointer && w.ignoring,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: confetti,
        matching: find.byWidgetPredicate(
          (w) => w is ExcludeSemantics && w.excluding,
        ),
      ),
      findsOneWidget,
    );

    // The next button under the overlay still responds while it plays.
    await harness.tapWithIo(
      tester,
      find.byKey(AppKeys.practiceNextButton),
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2 / 2'), findsOneWidget);
    await harness.drain(tester);
  });
}
