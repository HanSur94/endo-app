---
phase: quick-261212-deu
plan: 1
status: complete
subsystem: ios-localization
tags: [l10n, german, string-catalog, insights, copy-policy]
key-files:
  created:
    - Sources/EndoApp/Resources/Localizable.xcstrings
    - Sources/EndoApp/Resources/InfoPlist.xcstrings
    - Sources/EndoApp/Content/L10n/AppLanguage.swift
    - EndoInsights/Sources/EndoInsights/InsightLanguage.swift
    - EndoInsights/Sources/EndoInsights/GermanForbiddenTerms.swift
    - EndoInsights/Tests/EndoInsightsTests/GermanCopyTests.swift
    - Tests/EndoAppTests/L10nCatalogTests.swift
    - scripts/l10n-sync.sh
  modified:
    - project.yml
    - EndoInsights/Sources/EndoInsights/ForbiddenTerms.swift
    - EndoInsights/Sources/EndoInsights/TrendsEngine.swift
    - EndoInsights/Sources/EndoInsights/CorrelationEngine.swift
    - EndoInsights/Sources/EndoInsights/RecommendationsEngine.swift
    - EndoInsights/Sources/EndoInsights/FlareEngine.swift
    - EndoInsights/Sources/EndoInsights/CyclePhaseMapper.swift
    - EndoInsights/Sources/EndoInsights/ExploreSeries.swift
    - Sources/EndoApp/App/EndoAppApp.swift
    - Sources/EndoApp/Features/Insights/InsightsCoordinator.swift
    - Sources/EndoApp/Features/Insights/InsightFingerprint.swift
    - Tests/EndoAppTests/L10nSourceRegistry.swift
    - Tests/EndoAppTests/L10nAuditTests.swift
    - android/app/src/test/kotlin/com/endoapp/app/l10n/L10nSourceRegistry.kt
---

# Quick 261212-deu Summary: German on iOS

The iOS app is German when the device language, or the app's language in iOS Settings, is German. Every
other language gets English, as before. The catalog holds 460 keys; 457 have German and 3 have no words to
translate (an empty string, a bare number, a dash).

## What changed

- **Catalog.** `Localizable.xcstrings` (UI) and `InfoPlist.xcstrings` (the two HealthKit permission texts).
  About forty source files now route their text through `String(localized:)`. Sentences that had been built
  by joining fragments are whole sentences with arguments, so German can order them its own way.
- **Grammar.** `AppLanguage.midSentence(_:)` replaces `.lowercased()` where a label sits inside a sentence
  (German nouns keep their capital); `asTitle(_:)` replaces `.capitalized`.
- **Numbers.** Decimals follow the language ("8,5" / "8.5") in the app, the insight sentences and the PDF.
- **Insights.** `EndoInsights` writes German itself (`InsightLanguage`, set once at launch). In German the
  honesty gate applies the German claims rules instead of the English lists.
- **Cache.** Stored insights carry their language; after a language switch they are rebuilt, not shown.
- **Check-in sheet title** has its own key: "Täglicher Check-in" did not fit between the two bar buttons, so
  the German sheet title is "Check-in". The English title is unchanged.

## Tests added

- `L10nCatalogTests` (app): every key has German marked translated, nothing stale; German keeps the format
  arguments of the English; glossary conformance; the exceptions below are pinned; a control proves the
  checks can fail.
- `GermanInsightCopyTests` (app, same file): the package's German rules equal `claims-policy.de.json` term by
  term and agree with it on the policy's own fixtures; the package's German passes the claims and register
  audits; the sentences shared by package and catalog are identical; a symptom or body area has one German
  name in both.
- `GermanCopyTests` (package): English is byte-identical with German available; German changes wording only,
  never which insights survive; the German gate catches German claims.
- Both catalogs are registered in `L10nSourceRegistry` on iOS and Android, so the existing audits scan them.

## Pinned exceptions

- **Claims scan, 2 entries** (marked `l10n:legal-exempt` in the catalog): the disclaimer and the PDF footer.
  They state what the app does not do and cannot do so without the words the scan forbids. The English
  originals have the same standing.
- **Glossary, 2 entries:** "Insight" → "Einblick" (the glossary approves the plural; this label counts one),
  and one sentence where "period" means a span of time ("Zeitraum"), not menstruation.

## Deviations from the roadmap (phases 27–33)

- **No in-app language chooser.** The language follows iOS. iOS offers a per-app language once an app ships
  more than one, which covers the same need without new settings UI.
- **The engine renders per language** instead of emitting a language-neutral message contract for the app to
  render. It is the smaller change and keeps English byte-identical; the roadmap's contract can replace it
  when Android and further languages follow. The Kotlin engine is untouched and English-only.
- **One language, one platform.** French, Spanish and Android German remain with the milestone.

## Known limits

- **Legal texts are a draft.** Consent, privacy policy and disclaimer are translated but not reviewed; nine
  catalog entries carry the comment "Legal text: have it reviewed before release."
- **Reminders keep their language until rescheduled.** A notification's text is fixed when it is scheduled.
- **English numbers from 1,000 up are now grouped** ("1,234") where a count is interpolated into a localized
  string. No count in the app reaches that in normal use.
- **Two names for some symptoms.** Trend sentences say "Periodenschmerzen" and "Endo-Bauch / Verdauung" where
  lists say "Schmerzen während der Blutung" and "Blähbauch / Übelkeit / Darm". English has the same split
  ("Period pain" / "Pain during bleeding"); German mirrors it and does not resolve it.
- **App Store listing** (name, description, screenshots) is English only.

## Found, not changed

The trend chart in the PDF report is drawn upside down and over the symptom table on the iOS 26.5 Simulator.
The drawing code is unchanged from `main` and the fault is the same in English. It is outside this task.

## Verification

- iOS unit tests: `EndoAppTests` 387 passed, `EndoInsightsTests` 162 passed.
- Android: `:app:testDebugUnitTest` 521 run, 0 failed, 1 skipped; `:insights:test` 240 run, 0 failed.
- Simulator (iPhone 17 Pro, iOS 26.5, `-AppleLanguages (de)`), light and dark: consent, Home, check-in, day
  editor, Insights, Explore, Settings, report builder and PDF, privacy policy. One truncation found and fixed
  (check-in sheet title).
- UI tests (English, `EndoAppUITests`): 41 run, 37 passed, 4 failed. The same four fail on unchanged
  `origin/main` (`4993812`) on this Simulator, so they are not caused by this branch:
  `InsightsDashboardUITests.testFlare_rendersFirst`, `…testRecommendation_rendersAfterCorrelation`,
  `ScatterUITests.testCorrelationCardDeepLinkPrefillsScatter`, `…testSuppressedUserHasNoBleedingAxis`.
  The last one looks for the axis label "pelvicPain severity", which `8ca398e` renamed. The other three
  were not investigated. `LoggingFlowUITests` and `CheckInFlowUITests` pass with the chip picker.
