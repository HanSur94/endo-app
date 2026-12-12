---
phase: quick-261212-deu
plan: 1
type: quick
---

# Quick 261212-deu: German on iOS

A user of Open Endo 1.0.1 asked for the app in German. This task makes the iOS app German when the device
(or the app's own language setting in iOS) is German. English stays the default and is unchanged.

It is an early slice of the v2.1 Multilingual milestone (phases 27–33), cut to one platform and one
language so it can ship before that milestone. Where it differs from the roadmap is listed under
"Deviations" in the SUMMARY.

## Scope

In: every user-facing text of the iOS app — screens, insight sentences, the PDF report, reminders, the
Apple Health permission texts — and the tests that keep German complete and within the copy policy.

Out: Android German, French and Spanish, an in-app language chooser, the App Store listing.

## Design

- **String catalog.** `Sources/EndoApp/Resources/Localizable.xcstrings`, keyed by the English text. SwiftUI
  literals localize on their own; every other string goes through `String(localized:)`. Where one English
  text needs two German forms, the call site gets its own key with `defaultValue`. `InfoPlist.xcstrings`
  carries the two HealthKit usage texts.
- **Extraction.** `SWIFT_EMIT_LOC_STRINGS` makes the compiler list the strings each file uses;
  `scripts/l10n-sync.sh` runs `xcstringstool sync`, which adds new keys and marks unused ones stale.
- **Insight engine.** `EndoInsights` has no bundle to localize from and must stay Foundation-only, so it
  carries its German next to its English (`loc(_:de:)`) and picks by `InsightLanguage`. The app sets the
  language once at launch. English output stays byte-identical.
- **Honesty gate in German.** The gate's English substring lists misfire on German ("Muster" contains
  "must") and miss German claims. In German the gate applies a copy of `l10n/claims-policy.de.json`; a test
  holds the copy equal to the file, term by term.
- **Audits.** Both catalogs are registered COPY sources in `L10nSourceRegistry` (iOS and the Android mirror),
  so the existing claims and register scans read every German string. A disclaimer has to name what the app
  does not do; such entries are taken out of the claims scan by a marked comment, and the list is pinned.
- **Insight cache.** The cached insights are sentences. The cache is keyed and gated by language so a
  language switch never shows the other language's sentences.
- **Legal texts.** Consent, privacy policy and disclaimer are translated as a draft and marked in the catalog
  for review before release.

## Tasks

1. Package: `InsightLanguage`, German wording in all engines and labels, German gate, tests.
2. App: route every string through the catalog, grammar helpers (`AppLanguage.midSentence`, `asTitle`),
   locale-aware numbers, language-aware insight cache.
3. Catalog: German for every key; Info.plist usage texts.
4. Tests: catalog completeness, format-argument parity, glossary, pinned exceptions, package/app parity.
5. Registry: both catalogs on iOS and Android.
6. Verify in the Simulator in German, light and dark; run unit and UI tests.

## Done when

- English unit and UI tests pass unchanged.
- No key lacks German; no German string breaks the German claims policy, the register rules or the glossary
  outside the pinned exceptions.
- The app reads German end to end in the Simulator.
