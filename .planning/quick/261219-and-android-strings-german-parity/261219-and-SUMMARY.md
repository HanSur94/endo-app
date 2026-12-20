---
phase: quick-261219-and
plan: 1
status: complete
subsystem: android
tags: [android, l10n, german, dark-mode, streaks, companions, insights-wiring]
---

# Quick 261219-and Summary: Android

## What changed

- **Strings and German (#52).** 501 string resources in English, German for all but three (two legal texts
  and a symbol). Per-app language through `locales_config.xml`. Dates, numbers and the insights engine follow
  the app language. The Kotlin engine writes German with the Swift wording, checked by twelve shared golden
  scenarios in both languages.
- **Dark mode (#51).** `BloomTheme` follows the system setting with the dark values of the iOS palette. New
  tokens `plumFill`, `onFill`, `heroStart`, `heroEnd`; fills behind white text moved off the text plum.
- **Home extras (#51).** "Your week", the progress screen with a month calendar, the daily affirmation with
  its Settings switch, and the 24 companions with the iOS ladder.
- **Engine wiring (#28, #30).** `EndoRepository.insightsContext()` passes suppression periods and medication
  names to the insights tab and the report; a day snapshot carries the mode of that day; the cache key
  includes periods, names and language.
- **Day keys (#36).** Android stores a day as a calendar-day number. No bug; a test proves it across time
  zones and daylight-saving changes.

## Verified

- `./gradlew :insights:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug --max-workers=2` and
  `swift test` in `EndoInsights`; numbers are in the pull request.
- Not run: any device or emulator. German rendering, dark mode and TalkBack need a check on a device.

## Left open

- German is a draft nobody has reviewed; German legal wording waits for #57.
- Still different from iOS (seen while porting, not a full audit): no setting for how the app refers to
  things (iOS "How OpenEndo refers to things"), no way from Settings to the companion picker or the progress
  screen (Home only), a simpler Home (no progress ring on the cycle card, no quick-log tiles, no insight
  teaser), no sync between devices (export and import of an encrypted file instead).
- Android has no `<plurals>` yet (singular and plural are two strings, as on iOS).
- The root README still says the Android port is English only.
