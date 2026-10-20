# How to Configure AI Tutor Providers

This guide explains how to connect **GotIt**'s in-quiz AI companion to official providers (Google Gemini, OpenAI) or custom self-hosted relays and proxies.

---

## 1. Supported Provider Schemes

GotIt natively supports two streaming wire protocols without intermediate middleware:

| Scheme Name | Wire Protocol | Custom Base URL Required | Default Endpoint |
| :--- | :--- | :--- | :--- |
| **Estuary (Google Gemini)** | Gemini SSE | Yes | Custom host root (e.g. `https://ai.hihusky.com`) |
| **Estuary (Chat Completions)**| OpenAI SSE | Yes | Custom host root (e.g. `https://ai.hihusky.com`) |
| **Google Gemini (Official)** | Gemini SSE | No | `https://generativelanguage.googleapis.com` |
| **OpenAI (Official)** | OpenAI SSE | No | `https://api.openai.com` |
| **Custom (Chat Completions)** | OpenAI SSE | Yes | User-provided relay (e.g. `https://relay.example.com`) |

---

## 2. Configuration Steps

1. Open **GotIt** and navigate to the **Settings** tab.
2. Scroll to the **AI Tutor Configuration** section.
3. Select your desired **Provider Scheme**:
   - If using Google AI Studio, choose `Google Gemini (Official)`.
   - If using an official OpenAI API key, choose `OpenAI (Official)`.
   - If using a private reverse proxy or gateway, choose `Custom (Chat Completions)` or `Estuary`.
4. Choose the active **Model** from the dropdown (e.g. `gemini-2.5-flash`, `gpt-4o`, `deepseek-chat`).
5. If using a custom scheme, enter the **Base URL** (e.g. `https://relay.example.com`). Do not append `/v1/chat/completions`; the app appends the standard protocol path automatically.
6. Enter your **API Key**. The key is automatically sealed into hardware secure storage (`flutter_secure_storage`).
7. (Optional) Customize the **System Prompt** or toggle which question components (stem, choices, answer, explanation) are injected into the tutor context.

---

## 3. Testing the Connection

1. Return to **Library** and open any question in **Practice** mode.
2. Tap the **Ask AI** chip located in the question's explanation box, or tap the floating amber AI Tutor button.
3. Type `"Please explain this question step-by-step."` and tap send.
4. The assistant should stream tokens in real time.
