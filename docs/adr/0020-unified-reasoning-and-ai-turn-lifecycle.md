# ADR-0020: Unified Reasoning Setting and AI Turn Lifecycle

- **Status**: Accepted
- **Proposed amendment** [ADR-0025: Replace tutor replies after a successful retry](0025-tutor-reply-replacement.md)
- **Date**: 2026-12-01
- **Deciders**: Engineering Team

---

## 1. Context

The AI Tutor exposed reasoning as a **Reasoning / Thinking Mode** switch plus an **Effort** picker (`ai_thinking_mode`, `ai_reasoning_effort`). Each protocol interpreted the pair differently:

| Protocol | Switch off | Switch on |
| :--- | :--- | :--- |
| Gemini SSE | No `thinkingConfig`; the model applies its default reasoning | `thinkingBudget` 1024 / 4096 / 8192 |
| Responses API | No `reasoning`, except ids containing `o1`, `o3`, or `reasoner`, which were forced to `medium` | `reasoning.effort` |
| Chat Completions | `reasoning_effort` still sent if an effort had ever been chosen | `reasoning_effort` |

Three user-visible defects followed:

1. **"Off" never turned reasoning off.** Gemini 3+/4, GPT-5+, and DeepSeek reasoners always reason. With no parameter, they use their default, which is usually the deepest level. A reasoning model with the switch off was therefore the slowest configuration. Because Gemini sends no bytes while it reasons with thoughts suppressed, the request could exceed the 20-second response-header timeout from [ADR-0008](0008-ai-tutor-runtime-and-network-lifecycle.md).
2. **Provider failures were hidden.** The chat drawer mapped every `AiRequestException` to a generic "request failed" string, discarding the HTTP status and provider message that `AiService` had already extracted and redacted.
3. **The turn lifecycle had gaps.** These were: an empty response left the user's message unanswered with no feedback; Responses API reasoning text was appended to the visible answer; error texts were resent to the model as assistant turns; a reply could be saved into a session the user had switched to; and Stop waited for the `async*` generator's next `yield`, so it hung for up to the 120-second idle timeout while the model reasoned silently.

---

## 2. Decision

### 2.1 One reasoning setting

- `AiReasoning` (`auto`, `low`, `medium`, `high`) in `ai_provider_catalog.dart` replaces the switch and effort pair. It is stored under `ai_reasoning` and in each `AiConnectionProfile` as `reasoning`.
- `auto` sends no level, so the model decides. The UI labels it **Auto**, not "Off", because the client cannot disable reasoning on models that always reason.
- `AiModelDef.reasoningLevels` declares the explicit levels each preset accepts. DeepSeek on OpenCode Go accepts `low` and `high` only. `AiProviderCatalog.reasoningChoicesFor` drives the settings selector, and `effectiveReasoning` downgrades a level the current model rejects to `auto` before a request is built.
- `AiProviderCatalog.supportsReasoning` is the single source for "does this model reason". Preset metadata is authoritative. Custom ids use a token-aware heuristic (`o1`/`o3`/`o4` must be whole tokens).
- Reasoning parameters are sent only to reasoning models: `thinkingBudget` (Gemini SSE), `reasoning.effort` (Responses API), and `reasoning_effort` (Chat Completions).
- For reasoning models, Gemini requests set `includeThoughts: true` so the response starts and stays alive during reasoning. The parser reports thought parts as progress and never keeps their text.

### 2.2 Migration

- `SettingsRepository.create` folds the legacy keys into `ai_reasoning` once and deletes them. An enabled switch keeps its effort (default `medium`); a disabled switch becomes `auto`.
- `AiConnectionProfile.fromMap` maps legacy profile fields the same way, and the next profile save rewrites them in the new shape.

### 2.3 Typed stream events

- `AiService.streamChatEvents` emits `AiResponseStarted`, `AiReasoningProgress`, and `AiTextDelta`. An `AiStreamFailure` inside a 200 response (Gemini `error`, Responses `error` or `response.failed`, Chat Completions `error`) is raised as `AiRequestException`. `streamChat` remains a text-only view of the same stream.
- Responses `*.done` events are ignored because they repeat text already streamed as deltas.
- The stream is built on a `StreamController`. Cancelling it cancels the response-body subscription and closes the production client immediately, so Stop releases the connection even while the model is silent.
- Messages flagged `isInterrupted` are never sent back to the model.

### 2.4 Drawer turn lifecycle

`AiChatDrawer` tracks one in-flight turn as a phase:

| Phase | Shown as | Entered when |
| :--- | :--- | :--- |
| `connecting` | `Connecting…` | The request is sent |
| `reasoning` | `Reasoning…` | The response starts for a reasoning model, or reasoning progress arrives |
| `writing` | `Writing…` / streamed text | The response starts for a non-reasoning model, or the first text arrives |
| `idle` | Composer ready | The turn finishes, fails, or is stopped |

- The turn's session id is captured at send time. New session, delete, and session switching are disabled until the turn ends.
- **Success** saves the answer. **Failure** keeps any partial answer as a normal reply, followed by an interrupted message holding the localized reason (`aiRequestFailedDetail` includes the provider's HTTP status and message). **An empty completion** is reported as `aiEmptyResponse`. **Retry**, offered on the last interrupted message, deletes everything after the last user message and resends it.
- **Stop**, or closing the drawer mid-answer, saves the partial text as a normal reply with the `(Stopped)` suffix. A stop before any text saves nothing.
- Without an API key, the empty state shows **Set up the AI Tutor** with a button to `AiTutorSettingsScreen`, and the composer is disabled.

### 2.5 Settings page

- The provider/model summary card and `SettingsStatusPill` are removed. The page opens on **Connection**.
- **Model & Reasoning** shows one **Reasoning** row (`AppKeys.aiReasoningSelector`) for reasoning models only.

---

## 3. Consequences

### Positive

- The same setting means the same thing on every provider, and the UI never offers a level the upstream rejects.
- Provider errors are actionable in the chat itself, and every failure path ends in a visible, retryable state.
- Stop is immediate and releases the network request.
- Tests cover the mapping, migration, and lifecycle: `test/unit/ai_reasoning_test.dart` and `test/widget/ai_chat_drawer_test.dart`.

### Negative / Trade-offs

- `includeThoughts: true` downloads Gemini thought summaries that are then discarded. This costs bandwidth but no extra tokens.
- `auto` can still be slow on deep-reasoning models. The timeout message now suggests choosing a lower level.
- Messages stopped before this change are still flagged `isInterrupted`, so they render as errors and are excluded from history.
- Error messages from `AiService` now read `HTTP <status>: <provider message>`, and the localized prefix comes from the UI.

---

## 4. Alternatives Considered

- **Keep an "Off" option and send a zero budget or `none` effort.** Rejected: most current presets reject it or ignore it, and the result would differ by provider.
- **Raise the 20-second response-header timeout instead of streaming thoughts.** Rejected as the only fix: it lengthens the wait before a real network failure is reported, and it still gives the user no sign that the model is working.
- **Show the reasoning text in the chat.** Rejected: it is long, provider-specific, and not part of the answer the tutor should save.

---

## 5. Related

- [ADR-0008: AI Tutor Runtime, Network Timeouts, and Stream Lifecycle](0008-ai-tutor-runtime-and-network-lifecycle.md)
- [ADR-0013: Relay Channel Affinity and the OpenCode Go Provider](0013-relay-channel-affinity-and-opencode-go.md)
- [How to Configure AI Providers](../how-to/configure-custom-ai-provider.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
