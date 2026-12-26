import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';

import '../../../data/repositories/settings_repository.dart';
import '../../../domain/services/feedback_service.dart';

/// Keeps navigation, haptics and celebrations tied to the page being graded.
class PracticeFeedbackController {
  PracticeFeedbackController(this.service);

  final FeedbackService service;
  ConfettiController _confetti = ConfettiController(
    duration: const Duration(seconds: 2),
  );
  ConfettiController get confetti => _confetti;
  int _burst = 0;
  int get burst => _burst;
  Timer? _advance;
  Timer? _clearParticles;
  int _interactions = 0;
  int get interactions => _interactions;

  // Also invalidate a future timer if the user interacts during the save.
  void pause() {
    _interactions++;
    _advance?.cancel();
    _advance = null;
  }

  void leavePage() {
    pause();
    _stopBurst();
    service.cancelPulses();
  }

  void _stopBurst() {
    _clearParticles?.cancel();
    _clearParticles = null;
    if (_confetti.state == ConfettiControllerState.playing) {
      _confetti.stop(clearAllParticles: true);
    }
  }

  void grade({
    required bool correct,
    required bool recovered,
    required SettingsRepository settings,
    required bool reduceMotion,
    required VoidCallback? advance,
  }) {
    service.grade(correct: correct, recovered: recovered);
    if (!correct) return;
    if (settings.confettiEffect && !reduceMotion) {
      // A new burst needs a fresh emitter even if particles are still falling.
      _stopBurst();
      final previous = _confetti;
      _burst++;
      _confetti = ConfettiController(duration: previous.duration)..play();
      previous.dispose();
      // The controller duration only stops emission, not existing particles.
      _clearParticles = Timer(const Duration(milliseconds: 450), _stopBurst);
    }
    if (advance != null && settings.autoAdvance) {
      _advance?.cancel();
      _advance = Timer(const Duration(milliseconds: 900), advance);
    }
  }

  void dispose() {
    _advance?.cancel();
    _clearParticles?.cancel();
    _confetti.dispose();
    service.dispose();
  }
}
