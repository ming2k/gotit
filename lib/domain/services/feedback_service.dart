import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import '../../data/models/haptic_mode.dart';

enum Pulse {
  selection(HapticFeedback.selectionClick),
  light(HapticFeedback.lightImpact),
  medium(HapticFeedback.mediumImpact);

  const Pulse(this.play);
  final Future<void> Function() play;
}

enum _Cue {
  wrong('wrong', [Pulse.selection]),
  correct('streak_1', [Pulse.light]),
  third('streak_3', [Pulse.selection, Pulse.light]),
  sixth('streak_ace', [Pulse.selection, Pulse.medium]),
  milestone('milestone', [Pulse.selection, Pulse.light, Pulse.medium]),
  recovered('recovered', [Pulse.light, Pulse.medium]);

  const _Cue(this.sound, this.pulses);
  final String sound;
  final List<Pulse> pulses;
}

class FeedbackService {
  FeedbackService({Future<void> Function(Pulse)? pulse, this._playSound})
    : _pulse = pulse ?? _systemPulse;

  static Future<void> _systemPulse(Pulse pulse) => pulse.play();
  final Future<void> Function(Pulse) _pulse;
  final Future<void> Function(String)? _playSound;
  AudioPlayer? _player;
  int _audioRequest = 0;
  Timer? _timer;
  bool _disposed = false;
  bool soundEnabled = true;
  bool continuousFeedback = true;
  HapticMode _mode = HapticMode.standard;

  set hapticMode(HapticMode value) {
    if (value != _mode) cancelPulses();
    _mode = value;
  }

  // Standalone selectors have no practice session or audio player.
  static void selectionClick() =>
      unawaited(_deliver(_systemPulse, Pulse.selection));

  void selection() {
    if (_disposed || _mode != HapticMode.standard) return;
    cancelPulses();
    unawaited(_send(Pulse.selection));
  }

  /// Plays feedback for a committed grade. Zero means a wrong answer.
  void grade({required int streak, bool recovered = false}) {
    assert(streak >= 0 && (!recovered || streak > 0));
    if (_disposed) return;
    final cue = switch (streak) {
      0 => _Cue.wrong,
      _ when recovered => _Cue.recovered,
      3 => _Cue.third,
      6 => _Cue.sixth,
      _ when streak % 10 == 0 => _Cue.milestone,
      _ => _Cue.correct,
    };
    _vibrate(cue);
    if (!soundEnabled) return;
    final sound = switch (cue) {
      _Cue.wrong || _Cue.recovered => cue.sound,
      _ when !continuousFeedback => 'streak_1',
      _Cue.correct => 'streak_${streak.clamp(1, 5)}',
      _ => cue.sound,
    };
    unawaited(_play('audio/$sound.mp3'));
  }

  void _vibrate(_Cue cue) {
    cancelPulses();
    if (_disposed || _mode == HapticMode.off) return;
    if (_mode == HapticMode.gentle) {
      unawaited(_send(cue == _Cue.wrong ? Pulse.selection : Pulse.light));
      return;
    }
    unawaited(_send(cue.pulses.first));
    if (cue.pulses.length == 1) return;
    var next = 1;
    _timer = Timer.periodic(const Duration(milliseconds: 70), (timer) {
      unawaited(_send(cue.pulses[next++]));
      if (next == cue.pulses.length) timer.cancel();
    });
  }

  void cancelPulses() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _send(Pulse pulse) => _deliver(_pulse, pulse);

  static Future<void> _deliver(
    Future<void> Function(Pulse) send,
    Pulse pulse,
  ) async {
    try {
      await send(pulse);
    } catch (_) {
      // Device feedback is optional and must never interrupt grading.
    }
  }

  Future<void> _play(String path) async {
    final request = ++_audioRequest;
    try {
      if (_playSound != null) {
        await _playSound(path);
        return;
      }
      final player = _player ??= AudioPlayer();
      await player.stop();
      if (!_disposed && request == _audioRequest && soundEnabled) {
        await player.play(AssetSource(path));
      }
    } catch (_) {
      // A missing audio backend must not delay navigation or haptics.
    }
  }

  void dispose() {
    _disposed = true;
    cancelPulses();
    unawaited(_player?.dispose());
  }
}
