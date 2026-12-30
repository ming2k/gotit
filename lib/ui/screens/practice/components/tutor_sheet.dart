import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../data/database/app_database.dart';
import '../../../../data/models/question.dart';
import '../../../../data/models/user_answer.dart';
import '../../../../data/repositories/chat_repository.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../domain/services/ai_service.dart';
import '../../../../platform/app_capabilities.dart';
import '../ai_chat_controller.dart';
import 'ai_chat_drawer.dart';

/// Owns per-question [AiChatController] instances and opens [AiChatDrawer]
/// consistently across practice and test review screens.
class TutorSheetHost {
  TutorSheetHost({
    required AppDatabase database,
    required SettingsRepository settings,
  }) : _realTutor = (
         service: AiService(settings),
         repository: ChatRepository(database),
       );

  final PracticeTutor _realTutor;
  PracticeTutor? _alternateTutor;
  final _chats = <(int, bool), AiChatController>{};

  void open(
    BuildContext context, {
    required Question question,
    UserAnswer? answer,
    bool preview = false,
    bool fromKeyboard = false,
  }) {
    final factory = context.read<AppEnvironment?>()?.practiceTutorFactory;
    final settings = context.read<SettingsRepository>();
    final keyboard =
        fromKeyboard || context.read<AppCapabilities>().desktopWindow;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ListenableBuilder(
        listenable: settings,
        builder: (_, _) {
          // A key can be added or removed from the sheet's settings route.
          // Never reuse a controller or its drafts across storage backends.
          final alternate = factory != null && factory.enabled(settings);
          final tutor = alternate
              ? (_alternateTutor ??= factory.create(settings))
              : _realTutor;
          final chat = _chats.putIfAbsent((
            question.id,
            alternate,
          ), () => AiChatController(question, tutor.repository, tutor.service));
          return AiChatDrawer(
            key: ObjectKey(chat),
            controller: chat,
            answer: answer,
            preview: preview,
            autofocusComposer: keyboard,
          );
        },
      ),
    );
  }

  void dispose() {
    for (final chat in _chats.values) {
      chat.dispose();
    }
    _realTutor.service.dispose();
    _alternateTutor?.service.dispose();
  }
}
