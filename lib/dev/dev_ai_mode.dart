import '../core/config/app_environment.dart';
import 'simulated_tutor.dart';

enum DevAiMode {
  auto,
  mock,
  real;

  static DevAiMode parse(String? mode, {required bool legacyMock}) {
    if (mode == null) return legacyMock ? mock : auto;
    return switch (mode) {
      'auto' => auto,
      'mock' => mock,
      'real' => real,
      _ => throw ArgumentError('AI_MODE must be auto, mock or real.'),
    };
  }

  PracticeTutorFactory? get tutorFactory => this == real
      ? null
      : (
          enabled: (settings) =>
              this == mock || settings.aiApiKey.trim().isEmpty,
          create: (settings) => (
            service: SimulatedTutor(settings),
            repository: MemoryChatRepository(),
          ),
        );
}
