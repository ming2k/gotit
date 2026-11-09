# ADR-0008: AI Tutor Runtime, Network Timeouts, and Stream Lifecycle

- **Status**: Accepted
- **Date**: 2026-11-09
- **Deciders**: Engineering Team

---

## 1. Context

The AI Tutor is a long-lived streaming feature that performs user-initiated network requests with user-supplied credentials and sends question content, answers, explanations, and conversation history to a third-party provider.

The pre-production implementation had no explicit runtime ownership:

- `PracticeScreen` created a new `AiService` and `http.Client` every time the chat drawer opened, and never disposed either.
- `AiService.streamChat` called `http.Client.send` without a connection timeout. A stalled TCP connection left the drawer in a permanent loading state.
- Cancelling the Dart stream subscription did not guarantee that the underlying HTTP request was closed.
- Errors were persisted as chat messages, but the service had no typed failure model and no request-level cancellation.
- API keys were passed through settings without a single, auditable credential boundary.

---

## 2. Decision

### 2.1 Ownership

- `PracticeScreen` owns exactly one `AiService` for its lifetime and passes it to the chat drawer. The service is disposed with the screen.
- `AiService` owns its `http.Client`; callers may inject a client for tests but never create one per request.
- The chat drawer owns only the active stream subscription and cancels it on close, stop, or replacement.

### 2.2 Timeouts and cancellation

- Connection and response-header timeout: **20 seconds**.
- Stream idle timeout: **120 seconds** without a token. A slow model may take time to produce its first token, so the timeout measures inactivity, not total generation time.
- Cancellation closes the underlying request stream and marks the partial assistant message `isInterrupted: true`.
- Every failure is mapped to a user-visible, localized error state. The drawer never remains in an indefinite spinner.

### 2.3 Credential boundary

- `AiService` reads the API key from `SettingsRepository`'s in-memory secure-store cache. It never reads preferences or environment variables.
- Authorization headers and API keys are redacted from all error messages and crash reports.
- The service refuses to start when no key is configured and returns a typed `AiConfigurationException` rather than a generic `Exception`.

### 2.4 Observability and tests

- Network failures are reported through the crash/error reporter with provider, protocol, endpoint host, HTTP status, and duration. Prompt text, question content, and credentials are never reported.
- Unit tests use `MockClient` to cover: successful SSE parsing, non-200 responses, connection timeout, idle timeout, cancellation, and redaction.

---

## 3. Consequences

### Positive

- No socket or client leak when opening and closing the tutor repeatedly.
- Predictable failure behavior on flaky networks.
- Credentials and study content are not accidentally copied into diagnostics.
- The service is testable without a live provider.

### Negative / Trade-offs

- A 120-second idle timeout is a product trade-off; extremely slow reasoning models may be cut off. It is configurable in one place.
- Ownership moves up to the screen, so widget tests must construct the service explicitly.

---

## 4. Alternatives Considered

- **Create a client per request and rely on the garbage collector.** Rejected: it leaks sockets during rapid open/close cycles and makes timeout policy inconsistent.
- **Use a single global `AiService`.** Rejected: it hides ownership, makes disposal ambiguous, and couples unrelated screens to one credential cache.
- **No idle timeout because models can be slow.** Rejected: an unbounded request is indistinguishable from a hung app to the user.

---

## 5. Related

- [Architecture Overview](../explanation/architecture-overview.md)
- [How to Configure AI Providers](../how-to/configure-custom-ai-provider.md)
- [ADR-0007: Secret Storage and Credential Lifecycle](0007-secret-storage-and-credential-lifecycle.md)
