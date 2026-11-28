# ADR-0013: Relay Channel Affinity and the OpenCode Go Provider

- **Status**: Accepted
- **Date**: 2026-11-20
- **Deciders**: Engineering Team

---

## 1. Context

The AI Tutor previously exposed five providers (`Estuary`, `DeepSeek`, `Google AI Studio`, `OpenAI`, `Custom Gateway`) and three wire protocols. Authentication and payload shaping lived entirely in `AiProtocol`, which was sufficient while every provider accepted a plain `Authorization` header.

OpenCode Go is a subscription relay (`https://opencode.ai/zen/go/v1`) that serves DeepSeek, GLM, Qwen, and Kimi models at subscription rates. It speaks OpenAI Chat Completions, but it rejects every request that lacks a stable `x-opencode-session` identifier:

```json
{"error":{"type":"MissingSessionID","message":"Request is missing x-opencode-session and cannot be routed efficiently."}}
```

Three forces constrained the design:

1. The header is a property of the **channel**, not the wire format. Adding it to `AiProtocol.openai` would leak OpenCode routing into every OpenAI-compatible endpoint, including Google AI Studio and arbitrary custom gateways.
2. The header value must stay **stable across turns** of one conversation so the relay can pin the stream to one upstream backend, but it has no meaning after the conversation ends.
3. The subscription key must continue to use the existing per-provider secure-store namespace, redaction, and connection-test path.

---

## 2. Decision

### 2.1 Channel affinity is provider metadata

- Add `AiChannelAffinity` to the provider catalog with two values: `none` and `opencode`.
- `AiProviderDef.buildHeaders` composes the protocol's authentication headers with the affinity's routing headers. `AiProtocol` remains unaware of relay-specific headers.
- The `opencode` affinity attaches:
  - `x-opencode-session`: the stable conversation identity.
  - `x-opencode-client: cli`: the client class the relay expects.
  - `x-opencode-request`: a fresh identifier per HTTP request.

### 2.2 Session ownership stays inside `AiService`

- `AiService` generates a `ses_<random hex>` identifier when constructed and reuses it for every streaming request and connection test it performs.
- The identifier is never persisted, logged, or shown to the user. `PracticeScreen` owns one `AiService` per practice session, so resuming a later session naturally starts a fresh affinity; the full conversation is resent each turn, so affinity is an optimization rather than correctness state.
- An optional `sessionId` constructor parameter keeps tests deterministic without exposing the value in production settings.

### 2.3 The provider preset is declarative

- `opencode-go` declares a fixed base URL (`https://opencode.ai/zen/go/v1`), a single OpenAI Chat Completions protocol, and a curated model list headed by `deepseek-v4.1-flash`.
- Model capability metadata in `AiModelDef` is authoritative for the reasoning controls: a preset marked `isReasoning` shows the thinking toggle even when its id carries no `reasoner`/version marker. Arbitrary custom model ids fall back to the structural heuristic.
- Users can still enter any other id the relay serves through `Custom Model...`.

---

## 3. Consequences

### Positive

- OpenCode Go is selectable as a first-class provider with the same key storage, redaction, profile switching, and connection test as every other provider.
- Future relays that need routing headers can be added by declaring another affinity value instead of editing the protocol layer.
- No user-facing configuration, migration, or persisted state is required; existing provider profiles are untouched.
- Unit tests assert the exact endpoint, session header reuse across streaming and connection-test paths, and per-request identifier generation.

### Negative / Trade-offs

- Affinity state is in memory only, so a process restart always starts a new relay session. This is acceptable because the relay treats the identifier as a routing hint.
- The provider now mixes two responsibilities behind one method (`buildHeaders`): protocol authentication and channel routing. The split is explicit in the value types, but a future third affinity must keep the switch exhaustive.
- The `medium` reasoning chip is not part of every upstream ladder (DeepSeek on OpenCode Go advertises `low`/`high`/`max`); users who need an exact rung may need to adjust the effort selection.

---

## 4. Alternatives Considered

- **Hardcode `x-opencode-session` inside `AiProtocol.openai`.** Rejected: it would send OpenCode routing headers to OpenAI, Google AI Studio, and every custom gateway.
- **Expose a custom-header field in the Custom Gateway UI.** Rejected: it pushes a protocol detail onto users, cannot generate a stable per-conversation value, and bypasses the provider catalog's validation and tests.
- **Persist the session identifier in `SharedPreferences`.** Rejected: it adds a migration and a lifecycle question for a value that has no meaning outside the current conversation.
- **Generate a new session identifier per request.** Rejected: the relay documents that a missing or unstable session prevents efficient routing, defeating the purpose of the header.

---

## 5. Related

- [How to Configure AI Tutor Providers](../how-to/configure-custom-ai-provider.md)
- [Architecture Overview](../explanation/architecture-overview.md)
- [ADR-0008: AI Tutor Runtime, Network Timeouts, and Stream Lifecycle](0008-ai-tutor-runtime-and-network-lifecycle.md)
- [ADR-0007: Secret Storage and Credential Lifecycle](0007-secret-storage-and-credential-lifecycle.md)
