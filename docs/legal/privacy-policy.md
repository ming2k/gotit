# GotIt Privacy Policy

> Draft for review before publication.

This policy takes effect on the day GotIt first becomes publicly available
on Google Play or the App Store, whichever comes first.

## 1. Who We Are

This policy covers the GotIt study app for Android and iOS. The individual
developer named on the app's store listing publishes GotIt. For privacy
questions or a data request, email [me@hihusky.com](mailto:me@hihusky.com).

## 2. Data Stored on Your Device

GotIt saves the following data on your device to display questions, resume
practice, calculate progress and keep your settings:

- Imported question banks and package images.
- Practice rounds, drafts, answers, test papers, results and starred questions.
- AI Tutor conversation history.
- Application preferences.

GotIt uses private app storage, including a SQLite database. It does not
require a GotIt account or sync your library with a GotIt server. Android
cloud backup and device-to-device transfer are disabled for the app.
Displaying a remote image in a question or chat can contact the image host.
The host receives the image request and the network address used to make it.

## 3. AI Providers

AI Tutor is optional. You can use all practice and test features without
configuring AI. To use the tutor, choose a provider and enter your own API
key under **Settings → AI Tutor**.

Before sending your first message in a practice or test review screen,
GotIt shows the provider and service address and asks for your permission.
Entering an API key alone does not grant permission to share study content.
If you agree, the provider receives your message, the conversation history,
tutor instructions, the question details enabled in Settings and your answer
and result when available. The service uses these to generate a response.
GotIt sends the request directly to the service you configure.

You can withdraw permission at any time by tapping the lock in the chat.
GotIt will ask again before sending another message. Leaving the practice
or test review screen or changing the provider, model or service address
also ends permission.

The provider handles data it already received according to its own policies.
Contact the provider to request deletion of copies it holds.

GotIt stores saved API keys in the device's secure storage and uses them
to authenticate messages and connection tests with the configured service.
To remove a saved key, select the provider under **Settings → AI Tutor**
and clear the API key field.

## 4. Diagnostics

GotIt keeps a size-limited log on your device to help investigate errors.
GotIt does not automatically upload crash reports or send them to Sentry.
It records error details, stack traces, app version, platform and database
schema version. Older entries rotate out as the log grows. You can export
diagnostics from **Settings → Data & Storage**. Review the log before sharing it.

If you choose to share a diagnostic log, you select the recipient using
the system share sheet. You can cancel before sending.

## 5. Backups

You can export one question bank with **Export bank and progress** or your
whole library with **Export Library Backup**. Both archives include the
selected content and its personal data, including answers, drafts, test
records and AI Tutor conversations. The archive is unencrypted.

Use the system share sheet to save or share the file. GotIt does not upload
the archive itself. The destination you choose controls its copy. Keep the
file private. Saved API keys and app settings are excluded.

## 6. Data Deletion

Your study records stay on your device until you remove them. Deleting a
question bank keeps submitted test papers and their images so you can still
review them. Delete these separately from **Test History**.

**Settings → Data & Storage → Reset All Data** clears local banks, test
history, answers, conversations and package assets. It leaves app preferences,
saved API keys and diagnostic logs in place. Remove exported files from
the destinations where you saved them. Resetting does not remove copies
already received by an AI service.

## 7. Who GotIt Is For

GotIt is designed for adults and teenagers aged 13 and older who are
preparing for exams or studying independently. We do not target children
under 13.

If you choose to use AI Tutor, check your provider’s age and parental
permission requirements before connecting. You can practice and take
tests without connecting an AI service.

## 8. Changes

We may update this policy when GotIt’s data practices change. We will state
when each revised policy takes effect.
