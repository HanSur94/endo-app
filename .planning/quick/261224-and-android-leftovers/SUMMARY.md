---
phase: quick-261224-and
plan: 1
status: complete
subsystem: android
tags: [android, home, settings, terminology, plurals, l10n, docs]
---

# Quick 261224-and Summary: Android leftovers (#51)

## What changed

- **How the app refers to things.** Settings has the word for bleeding (bleeding, period, menstruation), and
  optional pronouns and display name, as on iOS. The word is used in the check-in and day-editor header, the
  Home history and the welcome sentence. Pronouns and name are stored but shown nowhere, also as on iOS. Own
  preferences file; it can hold a name, so it is kept out of Android backup and device transfer.
- **Settings.** A "Home screen" section: affirmation switch, companion picker, progress screen.
- **Home.** Like iOS after PR 66: greeting and date, cycle card with chip and decorative ring, one check-in
  card with the detailed editor as a link, week, affirmation, insight teaser, history with a summary per day,
  30 days at a time, edit and delete by touch and hold. No quick-log tiles: iOS removed them.
- **Cycle estimate.** No window when it would span more than 14 days; the estimate starts over after an ended
  "no natural cycle" period. The PDF report follows the same rule.
- **Date.** "Today" is read again when the app comes to the front. Before, an app left open over midnight
  showed, and logged to, the day before.
- **Plurals.** Four counted texts are `<plurals>`, chosen by the rules of the language of the text. Both string
  audits (Kotlin and Swift) read every item. The Swift reader is the only change on the iOS side.
- **Docs.** README, website, roadmap, store and release notes: the code has German, dark mode, companions and
  days in a row; the 1.1.0 APK does not.

## Verified

- On the Mac mini, by CI of this branch: `:insights:test`, `:app:testDebugUnitTest`, `:app:lintDebug`,
  `:app:assembleDebug`, the iOS unit tests (they include `L10nAuditTests`), and the three docs checks.
- Red check of the plural audit, local, not committed: "geheilt" in one German plural item made
  `registeredStrings_passPolicy` fail and name `home_history_symptoms#other`.
- Emulator tests (`:app:connectedDebugAndroidTest`, API 34) on the Mac mini.
- `:app:assembleRelease` (R8, unsigned), local.

## Not verified

- Nobody has seen any of this on a device or a screen. The new Home, dark mode, German line lengths, large
  text and TalkBack need a look. The emulator tests cover storage and the PDF, not these screens.
- The new German texts have the iOS wording; no native review of the German as a whole (as in 261219-and).

## Left open

- Two English sentences differ from iOS, because the Android claims check forbids "take" and "start":
  "A moment for today" and "No days logged yet. “Log today” adds the first one."
- Seven texts with a number have no singular form, as on iOS: `insights_seen_across`, `explore_scatter_caption`,
  `explore_scatter_summary`, `explore_scatter_cell_days`, `explore_event_lane_summary`,
  `companion_requirement_total`, `companion_requirement_streak`.
- Still iOS only: iCloud sync, app lock and app-switcher cover, CSV export, erase all data, the list of
  "no natural cycle" periods, the A4 / US Letter choice (Android is US Letter), the feedback screen, Shortcuts
  and Siri actions, "Log now" on the reminder, the review prompt, iPad layouts, and the strongest-first
  Insights screen. Seen while porting, not a full audit.
