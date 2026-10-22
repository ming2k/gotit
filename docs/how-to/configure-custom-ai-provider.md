# How to Configure AI Tutor Providers

This guide explains how to configure **GotIt**'s in-quiz AI companion with official providers (Google Gemini, OpenAI, DeepSeek), custom reverse proxies, or the Estuary gateway.

---

## 1. Decoupled Provider & Protocol Architecture

GotIt separates **Provider** (service authority and credentials), **Protocol** (wire communication format), and **Model** (reasoning engine) into distinct lifecycle boundaries:

| Provider | Supported Protocols | Default Protocol | Custom Base URL Required | Default Endpoint |
| :--- | :--- | :--- | :--- | :--- |
| **Estuary** | Responses API, Gemini SSE | Responses API | Yes | `https://ai.hihusky.com` |
| **DeepSeek** | Responses API | Responses API | No | `https://api.deepseek.com` |
| **Google Gemini** | Gemini SSE | Gemini SSE | No | `https://generativelanguage.googleapis.com` |
| **OpenAI** | Responses API | Responses API | No | `https://api.openai.com` |
| **Custom Gateway** | Responses API, Gemini SSE | Responses API | Yes | User-provided reverse proxy / relay |

---

## 2. Configuration Steps

1. Open **GotIt**, navigate to the **Settings** tab, and tap the **AI Tutor** tile.
2. Review the **AI Tutor Status Banner**, which summarizes the active provider, model, and hardware key sealing status.
3. Select your desired **Provider Gateway**:
   - Choose `Estuary` to use the primary gateway.
   - Choose `DeepSeek` to connect directly via modern Responses API protocol with an official DeepSeek API key.
   - Choose `Google Gemini` if using a Google AI Studio API key directly.
   - Choose `OpenAI` to connect directly via modern Responses API with an official OpenAI API key.
   - Choose `Custom Gateway` if connecting to private relays, Ollama, or third-party proxies.
4. If using a multi-protocol provider (`Estuary` or `Custom Gateway`), select the **Wire Protocol**:
   - `OpenAI (Responses API)` sends modern Responses requests to `{Base URL}/v1/responses`.
   - `Google Gemini (Native SSE)` sends requests to `{Base URL}/v1beta/models/...:streamGenerateContent`.
5. Select or enter the **Model**:
   - Choose a curated preset (e.g. `gemini-3.8-flash-tiered`, `gpt-4o`, `deepseek-chat`, `deepseek-reasoner`).
   - Or choose `Custom Model...` to enter any arbitrary model identifier (e.g. `deepseek-v3`, `claude-3-7-sonnet`).
6. If the provider uses a custom host, verify or enter the **Custom Base URL** (e.g. `https://relay.example.com`). Do not append protocol paths; the service appends standard paths automatically.
7. Enter your **API Key**. The key is sealed into platform hardware secure storage (`Android KeyStore` / `iOS Keychain`).
8. Tap **Test AI Gateway Connection** to verify latency and authentication.
9. (Optional) Customize the **System Persona** or toggle prompt context inclusions (question stem, choices, answer, explanation).

---

## 3. Testing the Connection

1. Return to the **Library** and open any question in **Practice** mode.
2. Tap the floating **AI Tutor** companion button or the **Ask AI** chip.
3. Type `"Please explain this question step-by-step."` and tap send.
4. The assistant streams tokens in real time according to the configured wire protocol.
