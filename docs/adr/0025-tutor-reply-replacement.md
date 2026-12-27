# ADR-0025: Replace tutor replies after a successful retry

- **Status** Proposed, pending maintainer ratification under the [governance charter](../governance.md)
- **Date** 2026-12-28
- **Would amend** [ADR-0020 §2.4](0020-unified-reasoning-and-ai-turn-lifecycle.md#24-drawer-turn-lifecycle)

## Context

Stopping before the first token leaves a prompt without an answer. Stopping later preserves a partial reply. Retrying a failed turn previously deleted the old answer before the next request started. A failed network request or database write could therefore destroy useful work.

## Proposed decision

### Setup and saved conversations

The [companion drawer](0001-native-flutter-architecture.md#decision) reserves 72% of the viewport for starter prompts and conversations. With no configured provider and no saved messages, show a content-sized setup sheet. Opening it creates no session. With saved messages, show the existing conversations and a way to add a key. Hide sending, retry and new-session controls until setup succeeds. The drawer observes configuration changes because secure storage may complete a write after the settings route closes. Returning from setup sends no request.

### Prompt and reply lifetime

The drawer offers **Regenerate** for the latest prompt or normal reply, including a stopped one, and **Retry** for a failed turn. Both reuse the most recent user message. The request includes history through that message only. No button automatically sends a new request when the drawer reopens.

[The controller](../../lib/ui/screens/practice/ai_chat_controller.dart) owns one turn per question across drawer mounts. It keeps the old reply readable while streaming. A successful replacement removes the prior replies to that prompt. A failure retains previous text and reports a retryable error. [ChatRepository](../../lib/data/repositories/chat_repository.dart) deletes the selected assistant rows and inserts the new reply in one transaction, constrained to the same session. Stopping a request never deletes a prior answer.

The drawer chooses starter prompts from the question and the submitted practice response. A learner can read the exact prompt, including any response, before choosing to send it. Unsubmitted drafts stay local. Preview ignores the learner's previous answer. The passage suggestion follows the stem preference. The service uses the displayed cloze stem so disabling answer context also hides solutions embedded in blank markers. A request for a hint cannot guarantee the provider will withhold the answer.

## Alternatives and consequences

- Deleting first simplifies the UI but loses useful text if a retry fails.
- A fixed-height empty drawer can reuse all chat controls. It occupies most of the practice page before a learner can send a prompt, and creates empty sessions even if the learner dismisses setup.
- Keeping every successful variation needs a way to choose which reply to include in subsequent context. Replacing the latest reply keeps the existing linear history and database schema.
- Injecting a learner's response into every request would make it harder to predict what a provider receives. Offering an explicit suggestion keeps the decision with the learner.

[Drawer tests](../../test/widget/ai_chat_drawer_test.dart) verify the setup layout, returning from settings, reading history without a key, prompt selection and retry behavior. [SQLite tests](../../test/unit/chat_reply_test.dart) verify filtering empty sessions and preserving prior replies when a replacement fails.
