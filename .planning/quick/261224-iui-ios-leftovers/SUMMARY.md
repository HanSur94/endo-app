---
phase: quick-261224-iui
plan: 1
status: complete
subsystem: ios-ui
tags: [accessibility, reminders, widget, app-group, ipad, store-screenshots]
issues: [43, 46, 49]
key-files:
  created:
    - Sources/Shared/WidgetSnapshot.swift
    - Sources/Shared/TodayWidgetView.swift
    - Sources/EndoAppWidget/EndoAppWidget.swift
    - Sources/EndoAppWidget/Info.plist
    - Sources/EndoAppWidget/EndoAppWidget.entitlements
    - Sources/EndoApp/Widget/WidgetPublisher.swift
    - Tests/EndoAppTests/WidgetTests.swift
  modified:
    - project.yml
    - Sources/EndoApp/DesignSystem/BloomLayout.swift
    - Sources/EndoApp/Intents/QuickLog.swift
    - Sources/EndoApp/App/EndoAppApp.swift
    - Sources/EndoApp/App/AppGate.swift
    - Sources/EndoApp/Features/Home/HomeView.swift
    - Sources/EndoApp/Features/Explore/ExploreView.swift
    - Sources/EndoApp/Features/Insights/InsightsView.swift
    - Tests/EndoAppUITests/StoreScreenshotTour.swift
    - docs/store/README.md
---

# Quick 261224-iui Summary: iOS leftovers of #43, #46 and #49

On `feat/ios-leftovers`.

## What changed

- **Cut-off sentence on Home (#43).** A hyphenated `Text` reports a width that is narrower than its own
  line breaks need, so it is laid out again at that width and loses its last line. `wrapsFully()`
  (`FullyWrappedLayout`) gives it the full width it was measured for. `fixedSize` could not help.
- **Check-in title (#43).** Cancel is an ✕ (still called "Cancel" / "Abbrechen" by VoiceOver) and the
  title is "Check-in" in both languages.
- **"Same as yesterday" on the reminder (#46).** `QuickLog.copyYesterday`: medication, sleep, activity;
  consent first; a category that has something today is left alone; the insights coordinator is told.
- **Widget (#46).** Small size only. The app writes `widget-snapshot.json` (last logged day, length of
  the run) into the App Group; the extension reads only that file and derives today's state from the day.
- **iPad (#49).** Explore scrolls controls and charts separately; the only card of an Insights category
  no longer fills half an empty row; titles keep clear of the window buttons of iPadOS 26; the day
  counts in the companion tiles are no longer cut off in German. Six store screenshots per language
  retaken; the tour makes the window fill the screen first.
- **Run of days (#36 rule).** Home, progress and companions count by the stored calendar day.

## Decisions

- **The store does not move.** `ModelConfiguration` would put it into the group container as soon as the
  app has an App Group; every configuration now says `groupContainer: .none`.
- **No file when nothing may be shown** (no consent, app lock on, nothing logged, data erased). The
  widget then shows a neutral "Log today".
- **The action needs an unlocked device**, and there is no confirmation notification after it.
- **As-needed pain relief is copied with the medication**, as the button in the check-in does. Removed
  medications are not copied.
- **The `openendo://` scheme is not registered**; only the widget uses the link.

## Verification

Test results with run links are in the pull request and the hand-over. Checked on this machine:

- Release build without signing for simulator and device, widget embedded; `scripts/l10n-sync.sh` finds
  no new, stale or untranslated key; `scripts/sync-privacy.sh --check` in sync.
- Upgrade from a build of the old `main` to an ad-hoc signed build with the entitlement: the entry is
  kept, the store stays in the app's own container, the group container holds only the snapshot.
- Seen on iPhone 17 Pro: Home and check-in in German up to the largest text size, the widget in German
  (light, dark, largest text size, app lock on), both reminder actions on a real banner.
- Seen on iPad Pro 13-inch in German with demo data: portrait and landscape in light, landscape and
  resized windows in dark, a narrow window in both.

## Not verified

- A real device, real signing, App Store or Xcode Cloud builds with the App Group.
- The widget on iPad and in English; the widget changing over at a real midnight (tested as logic only).
- The reminder action on a locked device.
- iPad full screen in portrait in dark; iPad at large text sizes; two apps side by side in Split View
  (narrow widths were checked by resizing the window).

## Left open

- Developer portal: register `group.app.openendo.ios`, enable App Groups for `app.openendo.ios`, register
  `app.openendo.ios.widget` with the same group, renew the provisioning profiles.
- `Sources/EndoAppWidget/Info.plist` carries its own version and build number: always change it together
  with the app's.
- The iPhone store screenshots still show the old check-in title and Cancel button.
- Seen, not changed: the header row of the symptom table in the PDF report is clipped at the bottom; the
  cycle ring on Home can overlap the end of a long line.
- `4d5cbd9` does not compile on its own (a hunk landed in the wrong commit); `315c8e0` puts it right.
