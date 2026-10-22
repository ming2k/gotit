import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

class FeedbackService {
  AudioPlayer? _player;
  int _streak = 0;

  bool soundEnabled = true;
  bool hapticEnabled = true;
  bool continuousFeedback = true;

  FeedbackService({
    AudioPlayer? player,
    this.soundEnabled = true,
    this.hapticEnabled = true,
    this.continuousFeedback = true,
  }) {
    _player = player;
  }

  AudioPlayer get player => _player ??= AudioPlayer();

  int get streak => _streak;

  void incrementStreak() {
    _streak++;
  }

  void resetStreak() {
    _streak = 0;
  }

  Future<void> playCorrect() async {
    if (soundEnabled) {
      final String soundFile;
      if (continuousFeedback) {
        if (_streak >= 6) {
          soundFile = 'audio/streak_ace.mp3';
        } else if (_streak >= 5) {
          soundFile = 'audio/streak_5.mp3';
        } else if (_streak >= 4) {
          soundFile = 'audio/streak_4.mp3';
        } else if (_streak >= 3) {
          soundFile = 'audio/streak_3.mp3';
        } else if (_streak >= 2) {
          soundFile = 'audio/streak_2.mp3';
        } else {
          soundFile = 'audio/streak_1.mp3';
        }
      } else {
        soundFile = 'audio/streak_1.mp3';
      }

      try {
        await player.stop();
        await player.play(AssetSource(soundFile));
      } catch (_) {
        // Fallback or ignore if sound is not supported on platform
      }
    }

    if (hapticEnabled) {
      try {
        await HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }

  Future<void> playWrong() async {
    if (soundEnabled) {
      try {
        await player.stop();
        await player.play(AssetSource('audio/wrong.mp3'));
      } catch (_) {}
    }

    if (hapticEnabled) {
      try {
        await HapticFeedback.heavyImpact();
      } catch (_) {}
    }
  }

  void dispose() {
    _player?.dispose();
  }
}
