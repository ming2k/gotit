import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/chat_message.dart';
import 'package:gotit/data/repositories/chat_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/app_harness.dart';
import '../support/sqlite.dart';

void main() {
  final harness = AppHarness();
  setUpAll(useFfiSqlite);
  setUp(() async {
    await harness.setUp();
    await harness.seedChemistryBook();
  });
  tearDown(harness.tearDown);

  test(
    'history-only mode ignores empty sessions and other questions',
    () async {
      final repo = ChatRepository(harness.appDb);
      final saved = await repo.createSession(1);
      final unrelated = await repo.createSession(2);
      for (final session in [saved, unrelated]) {
        await repo.saveMessage(
          ChatMessage(
            sessionId: session.id,
            text: 'Saved',
            isUser: true,
            timestamp: 1,
          ),
        );
      }
      await repo.createSession(1);
      expect(await repo.getChatSessions(1), hasLength(2));
      final sessions = await repo.getChatSessions(1, withMessagesOnly: true);
      expect(sessions.single.id, saved.id);
    },
  );

  test(
    'failed regeneration preserves the old reply and other sessions',
    () async {
      final repo = ChatRepository(harness.appDb);
      final session = await repo.createSession(1);
      final other = await repo.createSession(2);
      final prompt = await repo.saveMessage(
        ChatMessage(
          sessionId: session.id,
          text: 'prompt',
          isUser: true,
          timestamp: 1,
        ),
      );
      final old = await repo.saveMessage(
        prompt.copyWith(id: 0, text: 'original', isUser: false, timestamp: 2),
      );
      final unrelated = await repo.saveMessage(
        old.copyWith(id: 0, sessionId: other.id),
      );
      final replacement = old.copyWith(
        id: 0,
        text: 'replacement',
        timestamp: 3,
      );
      Future<List<ChatMessage>> replace() => repo.saveReply(
        session.id,
        [replacement],
        replaceIds: {old.id, prompt.id, unrelated.id},
      );
      await harness.db.execute('''
      CREATE TRIGGER fail_reply BEFORE INSERT ON ai_chat_history BEGIN
        SELECT RAISE(ABORT, 'simulated write failure');
      END
    ''');
      await expectLater(replace(), throwsA(isA<DatabaseException>()));
      expect((await repo.getChatHistory(session.id)).map((m) => m.text), [
        'prompt',
        'original',
      ]);
      await harness.db.execute('DROP TRIGGER fail_reply');
      await replace();
      expect((await repo.getChatHistory(session.id)).map((m) => m.text), [
        'prompt',
        'replacement',
      ]);
      expect((await repo.getChatHistory(other.id)).single.id, unrelated.id);
    },
  );
}
