---
phase: quick-261212-spo
plan: 1
status: complete
subsystem: ios-logging
tags: [activity, sports, health-import, android-parity]
key-files:
  created:
    - Sources/EndoApp/Features/DayLog/ActivityTypePicker.swift
  modified:
    - Sources/EndoApp/Domain/ActivityType.swift
    - Sources/EndoApp/Features/DayLog/DayLogEditorView.swift
    - Sources/EndoApp/Features/CheckIn/DailyCheckInView.swift
    - Sources/EndoApp/Health/HealthSampleMapping.swift
    - EndoInsights/Sources/EndoInsights/SnapshotEnums.swift
    - EndoInsights/Sources/EndoInsights/Factor.swift
    - android/insights/src/main/kotlin/com/endoapp/insights/SnapshotEnums.kt
    - android/insights/src/main/kotlin/com/endoapp/insights/Factor.kt
    - android/app/src/main/kotlin/com/endoapp/app/content/TrackingCopy.kt
    - android/app/src/main/kotlin/com/endoapp/app/domain/CatalogPresentation.kt
    - android/app/src/main/kotlin/com/endoapp/app/health/HealthRecordMapping.kt
---

# Quick 261212-spo Summary: more sports

Thirteen activity types were added on iOS and Android: running, cycling, swimming, hiking, pilates, pelvic
floor exercises, dancing, team sports, racket sports, martial arts, horse riding, skiing / snowboarding and
rowing / paddling. With the six that existed there are nineteen. The schema is unchanged.

## What changed

- **Picker (iOS).** The day editor and the check-in share one chip picker in a fixed display order,
  "Something else" last. Tapping the chosen chip again clears it. The display order is built from `allCases`,
  so a new case cannot be left out.
- **Apple Health.** Running, cycling, swimming, hiking, rowing / paddling, pilates, dancing, team, racket,
  martial-arts, equestrian and winter sports workouts now arrive as their own type. Before, most of them were
  stored as "cardio" and pilates as "yoga / stretching". Entries imported earlier keep the type they were
  stored with.
- **Android.** Same cases, labels and display order, and the Health Connect mapping for the types Health
  Connect knows. Horse riding has no Health Connect type and is manual-only there. Pelvic floor exercises are
  manual-only on both platforms.
- **Insights.** Each new type has its factor label in `EndoInsights` and in `android/insights`.

## Behaviour change to know about

A workout imported from Apple Health or Health Connect after this change can carry a more specific type than
the same kind of workout imported before. Insights treat the two as different factors. Nothing is rewritten.

## Verification

- iOS unit tests: `EndoAppTests` 387 passed, `EndoInsightsTests` 162 passed (run together with 261212-deu).
- Android: `:app:testDebugUnitTest` 521 run, 0 failed, 1 skipped; `:insights:test` 240 run, 0 failed.
- Simulator (iPhone 17 Pro, iOS 26.5): all nineteen chips shown in the day editor and the check-in, in English
  and German; choosing "Climbing / bouldering" shows the duration and intensity rows.
- UI tests: 37 of 41 pass; the four failures also fail on unchanged `origin/main` (details in the
  261212-deu SUMMARY). `LoggingFlowUITests` and `CheckInFlowUITests`, which use the picker, pass.
