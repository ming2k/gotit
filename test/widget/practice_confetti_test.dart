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

  // Start the tap on the test's fake clock so the 450 ms cleanup timer cannot
  // expire under CPU load while SQLite finishes on the real clock.
  Future<void> tapForBurst(WidgetTester tester, int burst) async {
    final emitter = find.byKey(AppKeys.practiceConfettiBurst(burst));
    await tester.tap(find.byKey(AppKeys.quizChoiceCard('A')).hitTestable());
    final wait = Stopwatch()..start();
    do {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (emitter.evaluate().isNotEmpty) break;
    } while (wait.elapsed < const Duration(seconds: 5));
    expect(emitter, findsOneWidget);
  }

  Future<void> answer(
    WidgetTester tester, {
    required String choice,
    bool confettiEnabled = true,
    bool disableAnimations = false,
  }) async {
    // Real SQLite I/O must run outside the test's fake-async zone.
    await tester.runAsync(
      () => harness.setUp(
        preferences: {
          SettingsRepository.keyConfettiEffect: confettiEnabled,
          SettingsRepository.keyAutoAdvance: false,
        },
      ),
    );
    await tester.runAsync(harness.seedChemistryBook);
    await harness.pump(
      tester,
      const PracticeScreen(bookId: 1),
      disableAnimations: disableAnimations,
    );
    if (confettiEnabled && !disableAnimations) {
      expect(confettiState(tester), ConfettiControllerState.stopped);
    } else {
      expect(find.byType(ConfettiWidget), findsNothing);
    }
    if (choice == 'A' && confettiEnabled && !disableAnimations) {
      await tapForBurst(tester, 1);
      return;
    }
    await harness.tapWithIo(
      tester,
      find.byKey(AppKeys.quizChoiceCard(choice)),
      settle: false,
    );
  }

  testWidgets('each correct answer gets one burst even in quick succession', (
    tester,
  ) async {
    final overlay = find.byKey(AppKeys.practiceConfetti);
    await answer(tester, choice: 'A');
    expect(confettiState(tester), ConfettiControllerState.playing);
    final first = tester.state(overlay);
    expect(tester.widget<ConfettiWidget>(overlay).emissionFrequency, 0);
    await tester.tap(find.byKey(AppKeys.practiceNextButton));
    await tester.pump();
    // Finish the page transition and let the scrollable accept taps again.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(tester.state(overlay), same(first));
    expect(confettiState(tester), isNot(ConfettiControllerState.playing));

    await tapForBurst(tester, 2);
    expect(tester.state(overlay), isNot(same(first)));
    expect(confettiState(tester), ConfettiControllerState.playing);
    expect(tester.widget<ConfettiWidget>(overlay).emissionFrequency, 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(confettiState(tester), isNot(ConfettiControllerState.playing));
    await harness.drain(tester);
  });

  testWidgets('stays still for a wrong answer', (tester) async {
    await answer(tester, choice: 'B');
    expect(confettiState(tester), ConfettiControllerState.stopped);
    await harness.drain(tester);
  });

  testWidgets('stays still when disabled in settings', (tester) async {
    await answer(tester, choice: 'A', confettiEnabled: false);
    expect(find.byType(ConfettiWidget), findsNothing);
    await harness.drain(tester);
  });

  testWidgets('stays still when the OS asks to reduce motion', (tester) async {
    await answer(tester, choice: 'A', disableAnimations: true);
    expect(find.byType(ConfettiWidget), findsNothing);
    await harness.drain(tester);
  });

  testWidgets(
    'decoration is clipped inside Next and ignores taps and semantics',
    (tester) async {
      await answer(tester, choice: 'A');
      final confetti = find.byKey(AppKeys.practiceConfetti);
      final next = find.byKey(AppKeys.practiceNextButton);
      final clip = find.byKey(AppKeys.practiceConfettiBurst(1));
      expect(find.ancestor(of: confetti, matching: next), findsOneWidget);
      expect(tester.widget<ClipRect>(clip).clipBehavior, isNot(Clip.none));
      final bounds = tester.getRect(clip);
      expect(bounds.width, lessThanOrEqualTo(40));
      expect(tester.getRect(next).intersect(bounds), bounds);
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

      // The button still responds while the decoration plays.
      await harness.tapWithIo(
        tester,
        find.byKey(AppKeys.practiceNextButton),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('2 / 2'), findsOneWidget);
      await harness.drain(tester);
    },
  );
}
