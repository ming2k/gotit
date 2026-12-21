import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/haptic_mode.dart';
import 'package:gotit/domain/services/feedback_service.dart';

void main() {
  late FeedbackService feedback;
  final pulses = <Pulse>[];
  final sounds = <String>[];
  setUp(() {
    pulses.clear();
    sounds.clear();
    feedback = FeedbackService(
      pulse: (pulse) async => pulses.add(pulse),
      playSound: (sound) async => sounds.add(sound),
    );
  });
  tearDown(() => feedback.dispose());

  testWidgets('streaks accent only 3, 6 and multiples of ten', (tester) async {
    for (var n = 1; n <= 20; n++) {
      pulses.clear();
      feedback.grade(correct: true);
      expect(pulses, hasLength(1));
      await tester.pump(const Duration(milliseconds: 69));
      expect(pulses, hasLength(1));
      await tester.pump(const Duration(milliseconds: 71));
      expect(pulses, switch (n) {
        3 => [Pulse.selection, Pulse.light],
        6 => [Pulse.selection, Pulse.medium],
        10 || 20 => [Pulse.selection, Pulse.light, Pulse.medium],
        _ => [Pulse.light],
      }, reason: 'streak $n');
    }
    expect(sounds.take(7), [
      for (var i = 1; i <= 5; i++) 'audio/streak_$i.mp3',
      'audio/streak_ace.mp3',
      'audio/streak_5.mp3',
    ]);
    expect(sounds.last, 'audio/milestone.mp3');
    feedback.grade(correct: false);
    expect(pulses.last, Pulse.selection);
    expect(sounds.last, 'audio/wrong.mp3');
    feedback.grade(correct: true);
    expect(sounds.last, 'audio/streak_1.mp3');
  });

  testWidgets('recovery wins over a milestone without stacking', (
    tester,
  ) async {
    for (var i = 0; i < 9; i++) {
      feedback.grade(correct: true);
    }
    pulses.clear();
    feedback.grade(correct: true, recovered: true);
    await tester.pump(const Duration(milliseconds: 200));
    expect(pulses, [Pulse.light, Pulse.medium]);
    expect(sounds.last, 'audio/recovered.mp3');
    expect(sounds, hasLength(10));
  });

  testWidgets('a new action, mode change or disposal cancels pending pulses', (
    tester,
  ) async {
    feedback.soundEnabled = false;
    feedback.grade(correct: true, recovered: true);
    feedback.selection();
    feedback.grade(correct: true, recovered: true);
    feedback.hapticMode = HapticMode.off;
    await tester.pump(const Duration(milliseconds: 150));
    expect(pulses, [Pulse.light, Pulse.selection, Pulse.light]);
    feedback.hapticMode = HapticMode.standard;
    feedback.grade(correct: true);
    feedback.dispose();
    await tester.pump(const Duration(milliseconds: 150));
    expect(pulses, hasLength(4));
    expect(sounds, isEmpty);
  });

  test('gentle and off respect independent audio settings', () {
    feedback
      ..continuousFeedback = false
      ..hapticMode = HapticMode.gentle
      ..selection()
      ..grade(correct: true)
      ..grade(correct: true)
      ..grade(correct: true)
      ..grade(correct: false)
      ..hapticMode = HapticMode.off
      ..selection()
      ..grade(correct: true);
    expect(pulses, [Pulse.light, Pulse.light, Pulse.light, Pulse.selection]);
    expect(sounds, [
      'audio/streak_1.mp3',
      'audio/streak_1.mp3',
      'audio/streak_1.mp3',
      'audio/wrong.mp3',
      'audio/streak_1.mp3',
    ]);
  });

  testWidgets('slow audio and unsupported haptics never block grading', (
    tester,
  ) async {
    final waiting = Completer<void>();
    final service = FeedbackService(
      pulse: (p) async {
        pulses.add(p);
        throw UnsupportedError('no motor');
      },
      playSound: (_) => waiting.future,
    );
    service.grade(correct: true, recovered: true);
    expect(pulses, [Pulse.light]);
    await tester.pump(const Duration(milliseconds: 70));
    expect(pulses, [Pulse.light, Pulse.medium]);
    waiting.complete();
    service.dispose();
  });
}
