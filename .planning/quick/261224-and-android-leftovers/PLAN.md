---
slug: 261224-and-android-leftovers
date: 2026-12-24
issue: 51
branch: feat/android-leftovers
status: complete
---

# Android: the differences left open by 261219-and

Reference for behaviour and wording: the iOS code on `main` (`Sources/EndoApp`), not older notes.

## Tasks

1. **Plurals.** `progress_streak_line`, `progress_total_line` and the new count strings of the Home history
   become `<plurals>` (English and German: `one`, `other`). `AppStrings` gets a plural read. Both string
   audits (Kotlin `AndroidStringResources`, Swift `L10nSourceRegistry`) learn to read every `<item>`.
   The Swift file is an iOS test helper; the coordinator allowed this one edit. Separate commit, and
   proven with a forbidden German term in a plural item.
2. **How the app refers to things.** `BleedingTerm` (bleeding, period, menstruation) plus optional pronouns
   and display name, in an own Preferences DataStore. No Room change, not in the export file. The term is used
   where iOS uses it: check-in and day-editor section header, Home history, onboarding welcome sentence.
3. **Settings "Home screen".** Affirmation switch, "Choose a companion", "Your progress".
4. **Home.** What iOS shows after PR 66: greeting by time of day and today's date, cycle card with chip and
   decorative ring, one check-in card (primary button plus a text link to the detailed editor), week,
   affirmation, insight teaser, history with a summary per day, paging, and edit/delete. No quick-log tiles:
   iOS removed them. The estimated window is withheld above 14 days, and starts again after an ended
   "no natural cycle" period, as on iOS.
5. **Docs.** README, site and store/release notes match the code on `main`. Still not on Google Play, still no
   sync. What exists in the code but not in the published APK is said so.

## Constraints

No INTERNET permission, no analytics, no new dependency, no Room change, no change in `:insights`,
`EndoInsights`, legal texts, CHANGELOG, STATE.md or version numbers.

## Verification

Changed on the way: tests run on the Mac mini (CI of this branch), not on the development machine. Local only:
the plural red check as one test class, and `:app:assembleRelease`, which CI does not build.
