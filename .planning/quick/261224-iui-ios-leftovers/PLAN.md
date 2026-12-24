---
phase: quick-261224-iui
plan: 1
type: execute
branch: feat/ios-leftovers
issues: [43, 46, 49]
autonomous: true
---

# Quick 261224-iui: what PR 66 left open on iOS

## Goal

Finish #43 (two truncations at the largest text size), #46 ("same as yesterday" on the reminder, Home
Screen widget) and #49 (iPad defects and store screenshots).

## Tasks

1. **#43** Reproduce at AX5 in German, find the cause of the cut-off sentence on Home, fix it there;
   give the check-in's title room between its two buttons.
2. **#46 same as yesterday** `QuickLog.copyYesterday`: medications, sleep, activity only; consent first;
   a category that already has something today (typed in or imported from Health) is left alone;
   nothing to copy means nothing is written. Second action on the reminder, run in the background.
3. **#46 widget** `WidgetSnapshot` (last logged day key, length of the run that ends there) as a file in
   `group.app.openendo.ios`. No file without consent, with the app lock on, or with nothing logged.
   Extension `EndoAppWidget` reads only that file; day state is derived from the day key.
4. **#49** Look at both orientations and narrow widths, fix defects, retake the iPad store screenshots.
5. Unit tests, UI tests, Release build, l10n sync, SUMMARY.

## Trap to avoid

`ModelConfiguration` defaults to `groupContainer: .automatic`: as soon as the app has an App Group
entitlement, SwiftData puts the default store into the group container. The store must stay where it is,
so every configuration without an explicit URL gets `groupContainer: .none`, and an upgrade from the
current version is checked with a build that really carries the entitlement.

## Not in scope

SwiftData model changes, legal texts, insights engine, Android, version numbers, CHANGELOG, STATE.
