# ADR-0007: Secret Storage and Credential Lifecycle

- **Status**: Accepted
- **Date**: 2026-11-09
- **Deciders**: Engineering Team

---

## 1. Context

The pre-production implementation claimed hardware-backed credential protection but did not enforce it:

- `SettingsRepository.setAiApiKey` wrote the API key to `SharedPreferences` and then wrote a second copy to `flutter_secure_storage`.
- `SettingsRepository.create` copied the secure-storage value back into `SharedPreferences`.
- `ai_connection_profiles` serialized every provider's API key into a plaintext JSON preference.
- `SecretsStorage` used a 500 ms timeout and swallowed every exception, so a failed keystore write silently degraded to plaintext.
- Android `allowBackup` was left at its default, allowing application preferences to enter platform backups.

A single plaintext preference read therefore exposed all configured provider credentials. This is a production blocker and contradicts the project's own `[INV-SEC-01]` invariant.

---

## 2. Decision

### 2.1 One source of truth

- Introduce a `SecretStore` port in the data layer with a production `FlutterSecureSecretStore` adapter and an in-memory test adapter.
- The secure store is the **only** persistent source of API keys. `SharedPreferences` must never contain a secret.
- Keys are namespaced per provider: `ai.api_key.<providerId>`. The active provider's key is cached in memory for synchronous UI and request construction, and refreshed whenever the active provider changes.
- `AiConnectionProfile` contains only non-secret connection metadata (`baseUrl`, `protocol`, `selectedModel`, `projectId`, `location`, `thinkingMode`, `reasoningEffort`). The `apiKey` field is removed from the model and from its JSON encoding.

### 2.2 Clean break from legacy plaintext

- On startup, the repository unconditionally removes the legacy `ai_api_key` and `ai_connection_profiles` preferences. Legacy keys are **not** migrated: migrating them would preserve the plaintext exposure and silently bless an insecure format.
- Users of pre-production builds re-enter credentials once. Production users configure keys through the settings UI after installation.
- The profile JSON is rewritten in the new secret-free shape on first save; no compatibility reader is kept.

### 2.3 Fail closed

- Secure-storage read, write, and delete failures throw a typed `SecretStoreException`; they are never swallowed.
- Saving a key shows an explicit error and leaves the previous in-memory key unchanged. The application must not fall back to preferences, logs, or any other store.
- API keys are never included in exception messages, crash reports, analytics, or debug output.
- The API-key input remains obscured and gains an explicit "Clear key" action.

### 2.4 Platform hardening

- Android sets `android:allowBackup="false"` and provides explicit data-extraction rules that exclude all application data from cloud backup and device transfer.
- iOS uses `KeychainAccessibility.first_unlock_this_device`, preventing credential migration to another device through iCloud Keychain.
- The secure-storage adapter uses platform defaults for encryption (Android KeyStore-backed AES-GCM, iOS Keychain) without custom crypto.

---

## 3. Consequences

### Positive

- A preference dump, adb backup, or cloud backup no longer exposes provider credentials.
- There is exactly one code path for reading and writing secrets, making audits meaningful.
- Failures are visible to the user instead of silently downgrading security.

### Negative / Trade-offs

- `SettingsRepository.create()` becomes an I/O boundary that can fail; the startup failure screen offers retry and an explicit "Continue without AI" path backed by `UnavailableSecretStore`. That path never pretends a key was saved: reads return no credential and writes fail loudly.
- Pre-production users lose their saved keys once.
- Per-provider key management adds a small amount of asynchronous state to provider switching.

---

## 4. Alternatives Considered

- **Encrypt preferences with a key stored in the keystore.** Rejected: it reimplements `flutter_secure_storage`, adds a second crypto layer, and still requires careful backup exclusion.
- **Keep the plaintext copy as a fallback when secure storage fails.** Rejected: a fallback that silently weakens the security invariant is worse than an explicit error.
- **Migrate existing plaintext keys into secure storage automatically.** Rejected for this clean break: the migration would need to read the insecure data, and the project has no production users to protect. A one-time re-entry is the safer and simpler contract.

---

## 5. Related

- [Architecture Overview](../explanation/architecture-overview.md)
- [Manual Testing Guide](../dev/guides/manual-testing.md)
- [ADR-0009: Release Engineering, Crash Reporting, and Distribution](0009-release-engineering-and-crash-reporting.md)
