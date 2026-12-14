# How to Configure AI Tutor Providers

This guide explains how to configure **GotIt**'s in-quiz AI companion with official providers (Google AI Studio, OpenAI, DeepSeek), the OpenCode Go subscription relay, custom reverse proxies, or the Estuary gateway.

---

## 1. Decoupled Provider & Protocol Architecture

GotIt separates **Provider** (service authority and credentials), **Protocol** (wire communication format), and **Model** (reasoning engine) into distinct lifecycle boundaries:

| Provider | Supported Protocols | Default Protocol | Custom Base URL Required | Default Endpoint |
| :--- | :--- | :--- | :--- | :--- |
| **Estuary** | Responses API, Gemini SSE | Responses API | Yes | `https://ai.hihusky.com` |
| **DeepSeek** | Responses API | Responses API | No | `https://api.deepseek.com` |
| **OpenCode Go** | OpenAI Chat Completions | OpenAI Chat Completions | No | `https://opencode.ai/zen/go/v1` |
| **Google AI Studio** | Native SSE, OpenAI Chat Completions | Native SSE | No | `https://generativelanguage.googleapis.com` |
| **OpenAI** | Responses API | Responses API | No | `https://api.openai.com` |
| **Custom Gateway** | Responses API, Native SSE, OpenAI Chat Completions | Responses API | Yes | User-provided reverse proxy / relay |

---

## 2. Configuration Steps

1. Open **GotIt**, navigate to the **Settings** tab, and tap the **AI Tutor** tile.
2. Review the **AI Tutor Status Banner**, which summarizes the active provider, model, and hardware key sealing status.
3. Select your desired **Provider Gateway**:
   - Choose `Estuary` to use the primary gateway.
   - Choose `DeepSeek` to connect directly via modern Responses API protocol with an official DeepSeek API key.
   - Choose `OpenCode Go` to use an OpenCode Go subscription key against the `https://opencode.ai/zen/go/v1` relay.
   - Choose `Google AI Studio` if using an API key from Google AI Studio (`aistudio.google.com`).
   - Choose `OpenAI` to connect directly via modern Responses API with an official OpenAI API key.
   - Choose `Custom Gateway` if connecting to private relays, Ollama, or third-party proxies.
4. If using a multi-protocol provider (`Google AI Studio`, `Estuary`, or `Custom Gateway`), select the **Wire Protocol**:
   - `Google AI Studio (Native SSE)` sends native requests to `{Base URL}/v1beta/models/...:streamGenerateContent` with native top-level `system_instruction`, strict alternating role contents, and the unified **Reasoning** level mapped to a thinking budget (see [ADR-0020](../adr/0020-unified-reasoning-and-ai-turn-lifecycle.md)).
   - `OpenAI (Chat Completions)` connects via standard completions (e.g. Google AI Studio's `/v1beta/openai/chat/completions` or custom proxy `/v1/chat/completions`).
   - `OpenAI (Responses API)` sends modern Responses requests to `{Base URL}/v1/responses`.
5. Select or enter the **Model**:
   - For Google AI Studio: Choose from `gemini-4-hydrogen`, `gemini-4-neon`, `gemini-4-carbon`, `gemini-4-argon`, `gemini-3.8-flash`, `gemini-3.6-flash`, `gemini-3.5-flash-lite`.
   - For DeepSeek: Choose from `deepseek-flash` or `deepseek-v4-pro`.
   - For OpenAI: Choose from `gpt-6.2-sol`, `gpt-6.2-astra`, `gpt-6.1-terra`, `gpt-6-luna`.
   - Or choose `Custom Model...` to enter any arbitrary model identifier (e.g. `deepseek-flash`, `gpt-6-luna`). Model IDs with or without the `models/` prefix are automatically normalized.
6. If the provider uses a custom host, verify or enter the **Custom Base URL** (e.g. `https://relay.example.com`). Do not append protocol paths; the service appends standard paths automatically.
7. Enter your **API Key**. The key is stored only in platform hardware secure storage (`Android KeyStore` / `iOS Keychain`) and is never written to preferences, logs, backups, or crash reports. Pre-production builds that stored keys in preferences must re-enter them once; legacy plaintext keys are deleted at startup. For Google AI Studio, paste your `AIzaSy...` key generated from [Google AI Studio](https://aistudio.google.com/).
8. Tap **Test AI Gateway Connection** to verify latency and authentication.
9. (Optional) Customize the **System Persona** or toggle prompt context inclusions (question stem, choices, answer, explanation).

---

### 2.1 Credential Lifecycle

- Each provider has an independent secure-store namespace (`ai.api_key.<providerId>`); switching providers never exposes another provider's key.
- Android backups and device-to-device transfer are disabled for the application, and the iOS Keychain item is `first_unlock_this_device`, so credentials do not migrate through iCloud.
- If secure storage is unavailable, saving or loading a key fails with an explicit error. The app never falls back to plaintext.
- Clearing a key deletes it from the secure store immediately.

See [ADR-0007](../adr/0007-secret-storage-and-credential-lifecycle.md) for the full decision.

### 2.2 Google AI Studio Setup Details

1. Visit [Google AI Studio](https://aistudio.google.com/) and sign in with your Google account.
2. Click **Get API key** and generate a key for your project.
3. In GotIt **AI Tutor Settings**, select provider `Google AI Studio`.
4. Choose your preferred wire protocol:
   - **Google AI Studio (Native SSE)** (Recommended): Direct native streaming to Google's Generative Language API (`https://generativelanguage.googleapis.com`). Supports native system instructions, thinking budget configuration, and safety filters.
   - **OpenAI (Chat Completions)**: Automatically routes to Google AI Studio's OpenAI compatibility gateway (`/v1beta/openai/chat/completions`).
5. Paste your API key into the **API Key** field and tap **Test AI Gateway Connection**.

### 2.3 OpenCode Go Setup Details

1. Subscribe to OpenCode Go at [opencode.ai/go](https://opencode.ai/go) and copy the subscription API key from your account.
2. In GotIt **AI Tutor Settings**, select provider `OpenCode Go`.
3. Select a model: `DeepSeek V4.1 Flash` (default, lowest cost), `DeepSeek V4 Pro`, `GLM-5.3`, `GLM-5.3 Flash`, `Qwen3.8 Flash`, `Qwen3.8 Max`, or `Kimi K3`. Any other id the relay serves can be entered through `Custom Model...`.
4. Paste the subscription key into the **API Key** field and tap **Test AI Gateway Connection**.

OpenCode Go requires a stable `x-opencode-session` identifier on every request so the relay can pin the conversation to one upstream backend. GotIt generates a per-session identifier inside `AiService` and attaches `x-opencode-session`, `x-opencode-client`, and a per-request `x-opencode-request` through the provider's channel affinity, so the setting is automatic. A new practice session starts a fresh affinity; no identifier is persisted or exposed to the user. See [ADR-0013](../adr/0013-relay-channel-affinity-and-opencode-go.md) for the design rationale.

---

## 3. Testing the Connection

1. Return to the **Library** and open any question in **Practice** mode.
2. Tap the floating **AI Tutor** companion button or the **Ask AI** chip.
3. Type `"Please explain this question step-by-step."` and tap send.
4. The assistant streams tokens in real time according to the configured wire protocol.
