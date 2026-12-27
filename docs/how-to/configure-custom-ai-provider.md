# How to Configure AI Tutor Providers

## Choose a provider

GotIt selects **DeepSeek** by default. Choose the provider that issued your API key. For a private relay or reverse proxy, choose **Custom Gateway**.

| Provider | Default protocol | Other protocols | Base URL |
| :--- | :--- | :--- | :--- |
| **DeepSeek** | Responses API | — | `https://api.deepseek.com` |
| **OpenCode Go** | Chat Completions | — | `https://opencode.ai/zen/go/v1` |
| **Google AI Studio** | Gemini SSE | Chat Completions | `https://generativelanguage.googleapis.com` |
| **OpenAI** | Responses API | — | `https://api.openai.com` |
| **Custom Gateway** | Responses API | Gemini SSE, Chat Completions | Enter your gateway's URL |

## Set up the connection

1. Open **Settings → AI Tutor**.
2. Under **Connection**, tap **Provider** and select your service.
3. For **Google AI Studio** or **Custom Gateway**, tap **Protocol** to choose a format your service supports. Keep the default if it matches your service.
4. For **Custom Gateway**, enter the **Custom Base URL**, such as `https://relay.example.com`. GotIt appends the protocol path automatically.
5. Enter your **API Key**. GotIt stores each provider's key separately in the platform secure store. Switching providers restores the selected provider's key. Clear the field to delete that key.
6. Under **Model & Reasoning**, tap **Model** and choose a model your account can use. If it isn't listed, select **Custom Model...** and enter its exact ID.
7. Return to **Connection** and tap **Test AI Gateway Connection**. A successful test shows the response time. If the test fails, check that the key, protocol and model all match the selected provider.

### Custom Gateway

**Custom Gateway** has one saved key. When changing to a different gateway, clear the old key before editing the URL, then enter the new gateway's key.

For a base URL such as `https://relay.example.com`, match **Protocol** to the streaming path your gateway accepts.

| Protocol | Streaming path |
| :--- | :--- |
| OpenAI (Responses API) | `/v1/responses` |
| Google AI Studio (Native SSE) | `/v1beta/models/{model}:streamGenerateContent?alt=sse` |
| OpenAI (Chat Completions) | `/v1/chat/completions` |

### Google AI Studio

Generate a key in [Google AI Studio](https://aistudio.google.com/) under **Get API key**. Select **Google AI Studio (Native SSE)** for native Gemini requests or **OpenAI (Chat Completions)** for Google's OpenAI-compatible endpoint.

### OpenCode Go

Use the subscription key from your [OpenCode Go](https://opencode.ai/go) account. Select **OpenCode Go** so GotIt supplies the required session headers automatically. The default model is **DeepSeek V4.1 Flash**.

## Try the tutor in practice

1. Review **Tutor Prompt Context Inclusions** in **Settings → AI Tutor** to choose which parts of each question to send.
2. Open a question in **Practice** and tap **AI Tutor**.
   If you see **Add API key**, tap it to open the connection settings. Return to the same question after adding the key. You can still read previous conversations after removing a key.
3. Read the suggested prompts. Tapping one sends its text immediately. A suggestion about a mistake can include the answer you submitted. Unsubmitted practice drafts stay on the device.
4. To ask your own question, type it and tap **Send**. The reply appears as the provider streams it.
5. Tap **Stop** to interrupt a response. Any text already received stays in the conversation. Use **Regenerate** for another answer to the latest prompt or **Retry** after an error. The previous answer remains available until a replacement succeeds.
