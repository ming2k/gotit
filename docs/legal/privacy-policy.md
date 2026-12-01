# Privacy Policy Template

> **Status**: Template. Replace every bracketed placeholder and have the final
> text reviewed by counsel before publishing to an app store. This document
> describes the actual data behavior implemented by the application.

## 1. Who We Are

GotIt is published by **[Company Legal Name]**, located at **[Address]**.
Contact: **[privacy@example.com]**.

## 2. Data Stored on Your Device

GotIt is local-first. The following data is stored only on your device unless
you explicitly export it:

- Imported question banks and package images.
- Answer history, study sessions, test results, starred questions, and spaced-repetition schedules.
- AI Tutor conversation history.
- Application preferences.

This data is stored in the application's private SQLite database and documents
directory. Android cloud backup and device-to-device transfer are disabled. iOS
Keychain credentials use the `first_unlock_this_device` accessibility class.

## 3. AI Providers

When you use the AI Tutor, the question context you enable, your prompt, and the
conversation history are sent directly to the AI provider you configure
(OpenAI, Google AI Studio, DeepSeek, Estuary, or a custom gateway). The provider's
own privacy policy and terms apply. GotIt does not operate an intermediary
server and does not receive a copy of those requests.

API keys are stored only in the platform secure store (Android KeyStore / iOS
Keychain). They are never written to preferences, backups, logs, or crash reports.

## 4. Diagnostics

By default, GotIt writes a size-capped local diagnostic log on your device. It
contains error messages, stack traces, app version, platform, and database schema
version. It does not contain API keys, prompts, question content, or backup data.

If the build is configured with a Sentry DSN, crash reports may be sent to
Sentry. The same redaction rules apply. You can clear local diagnostics by
clearing application data.

## 5. Backups

Backups are created only when you tap **Export Library Backup**. The archive
contains your complete local library and is handed to the platform share sheet.
GotIt does not upload it. You are responsible for where you store or share it.

## 6. Data Deletion

**Settings → Data & Storage → Reset All Data** permanently deletes the local
database and package assets. Uninstalling the application also removes its
private data, subject to platform backup behavior (which is disabled for GotIt).

## 7. Children

GotIt is not directed at children under the age required by your jurisdiction.
Do not import content that you do not have the right to use.

## 8. Changes

We may update this policy when the application's data practices change. The
effective date will be updated with the release.

**Effective date**: [YYYY-MM-DD]
