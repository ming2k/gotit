# ADR-0010: Internationalization and Accessibility Baseline

- **Status**: Accepted
- **Date**: 2026-11-09
- **Deciders**: Engineering & Product Design Team

---

## 1. Context

The pre-production settings screen offered a Chinese language option, but the application had no localization delegates, no `supportedLocales`, no ARB resources, and no translated strings. Selecting Chinese changed nothing, and Material widgets continued to use English defaults. The language selector was therefore a broken promise rather than a feature.

Custom interactive widgets (choice cards, flashcards, cloze inputs, navigation tiles, and dialogs) also lacked explicit semantics, and no text-scaling or screen-reader pass existed.

---

## 2. Decision

### 2.1 Localization architecture

- Use Flutter's official `gen-l10n` pipeline with `flutter_localizations`, ARB files, and generated `AppLocalizations`.
- Ship **English (`en`)** and **Simplified Chinese (`zh`)** as first-class locales. English is the fallback.
- `MaterialApp` declares `localizationsDelegates`, `supportedLocales`, and a resolved locale derived from the user's `system` / `en` / `zh` setting.
- Every user-facing string in `lib/ui/` and domain-facing messages rendered by the UI comes from ARB. Hardcoded user-visible English strings are not permitted.
- Dates, times, and relative labels use the active locale through `intl`; no locale-independent English date strings remain.
- Translation keys are semantic and stable (`settingsDataResetTitle`, not `resetText2`).

### 2.2 Locale behavior

- `system` follows the device locale when it is English or Chinese; otherwise it falls back to English.
- Changing the language updates the UI immediately through the settings notifier and persists the choice.
- No right-to-left locales are claimed until a full RTL layout audit is complete.

### 2.3 Accessibility baseline

- Custom tappable widgets expose `Semantics` with a label, button/card role, enabled/selected state, and hint where needed.
- Decorative icons are excluded from semantics; informative icons carry labels.
- Minimum touch target is 48 × 48 logical pixels.
- The UI is verified at text scale factors 0.8, 1.0, 1.3, 1.6, and 2.0 on a 320 dp-wide viewport, with no clipped or overlapping content.
- Dialogs and bottom sheets keep confirm/cancel actions reachable at large text sizes.
- Accessibility checks are part of the manual release checklist and are covered by widget tests where semantics can be asserted.

---

## 3. Consequences

### Positive

- The language selector becomes truthful and usable.
- A single localization pipeline replaces ad-hoc strings and makes future locales additive.
- Screen-reader and large-text users can operate the core learning flow.

### Negative / Trade-offs

- The initial string migration touches nearly every screen.
- Chinese copy requires native review; machine translation is not accepted as final copy.
- Every new UI string adds a small ARB maintenance cost.

---

## 4. Alternatives Considered

- **Remove the Chinese option and ship English-only.** Rejected: the product explicitly targets Chinese-speaking learners and the selector already exists. Removing it would be a product regression rather than a production hardening.
- **Use a custom `Map<String, String>` lookup.** Rejected: it reimplements generated code, loses compile-time key checking, and does not integrate with Material/Cupertino delegates.
- **Add Arabic/RTL now.** Rejected: RTL requires a layout and iconography audit; claiming support without that audit would be worse than deferring it.

---

## 5. Related

- [Documentation Style Guide](../dev/documentation/style-guide.md)
- [Manual Testing Guide](../dev/manual-testing.md)
- [ADR-0002: Settings Information Architecture and Navigation Ergonomics](0002-settings-information-architecture-and-navigation.md)
