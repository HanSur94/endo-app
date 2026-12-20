---
phase: quick-261219-iui
plan: 1
status: code-complete-not-verified-on-simulator
subsystem: ios-ui
tags: [home, accessibility, pdf-report, app-lock, feedback, ipad, app-intents]
key-files:
  created:
    - Sources/EndoApp/DesignSystem/BloomLayout.swift
    - Sources/EndoApp/Features/Home/Greeting.swift
    - Sources/EndoApp/Features/Report/ReportPageSize.swift
    - Sources/EndoApp/Privacy/AppLock.swift
    - Sources/EndoApp/Privacy/PrivacyShield.swift
    - Sources/EndoApp/Privacy/StoreFileProtection.swift
    - Sources/EndoApp/Features/Settings/AppLockSection.swift
    - Sources/EndoApp/Features/Feedback/Feedback.swift
    - Sources/EndoApp/Features/Feedback/FeedbackView.swift
    - Sources/EndoApp/Intents/QuickLog.swift
    - Sources/EndoApp/Intents/LoggingIntents.swift
    - Sources/EndoApp/Resources/AppShortcuts.xcstrings
  modified:
    - Sources/EndoApp/Features/Home/HomeView.swift
    - Sources/EndoApp/Domain/CycleMath.swift
    - Sources/EndoApp/Features/Report/ReportPDFRenderer.swift
    - Sources/EndoApp/App/AppGate.swift
    - Sources/EndoApp/App/AppDependencies.swift
    - Sources/EndoApp/Features/Settings/SettingsView.swift
---

# Quick 261219-iui Summary: iOS UI and privacy

Issues #44, #43, #48, #42, #47, #49 and a first slice of #46, on `fix/ios-ui-privacy` (on top of
`fix/ios-data-sync`).

## State: written and compiled, not run

Xcode on the build machine was updated while this work was in progress and its simulator support
stopped loading before a single test of this branch had run. What was possible without a simulator:

- `xcodegen generate`, then `build-for-testing` (Debug) and `build` (Release) for
  `generic/platform=iOS Simulator`: both succeed (app, unit tests and UI tests compile).
- `scripts/l10n-sync.sh`: no new, missing or stale key. `scripts/sync-privacy.sh --check`: in sync.
- The App Intents metadata of the build lists both intents and the four phrases, and the German
  phrases are compiled into the app.

Not done, and required before this is merged: the unit tests, the UI tests, and looking at the changed
screens (light and dark, English and German, largest text size, iPad in both orientations and Split
View). In particular nobody has yet seen: whether the hidden tab bar plus sidebar works on iPad, the
cover window in the app switcher, the report chart after the flip.

## What changed

- **Home (#44).** One primary button; window withheld above 14 days (`CycleMath.maxUsefulWindowDays`,
  `CycleSummary.estimateWithheld`); row menu with confirmation; `Greeting.at(_:)`.
- **Accessibility (#43).** `bloomFont(size:relativeTo:)`; `SeverityControl.stepped/spokenValue` and an
  adjustable action; `selectionOutline`; high-contrast variants of the muted colours;
  `AdaptiveChoiceStack` for the mood row.
- **Report (#48).** `ReportPageSize` (region decides, the user's choice wins);
  `ReportPDFRenderer.drawFlipped`; `renderWithLayout` returns the frames the tests check.
- **Privacy (#42).** `AppLock` + `DeviceAuthenticating`; `PrivacyShield` (cover window) and
  `PrivacyGate`; `PrivacyServices` keeps one lock per launch across store reopens;
  `StoreFileProtection`; `ReportTempFiles`.
- **Feedback (#47).** `FeedbackChannel.resolve(contactEmail:)`, `FeedbackMessage`,
  `ReviewPromptPolicy`; Settings row and screen.
- **iPad (#49).** `BloomLayout` rules; sidebar in `AppGate`; two columns in Insights and Explore.
- **Quick logging (#46, first slice).** `QuickLog`, `LogTodayIntent`, `LogPainLevelIntent`,
  `OpenEndoShortcuts`, `ReminderCategory`.

## Decisions

- **14 days.** A window is shown when its width is at most 14 days. With three or more cycle lengths
  that means their spread is at most 9 days, with two at most 5.
- **Not `complete` for the stores.** iCloud import runs while the phone is locked, and a store that
  cannot be opened at a background launch is treated as unreadable and set aside. The stores get
  `completeUntilFirstUserAuthentication`; the PDF gets `complete`.
- **Sidebar by hand, not `.sidebarAdaptable`.** The sidebar is always there at regular width, and the
  `TabView` with its state stays the same view.
- **Feedback address.** The constant in `PrivacyPolicyText` is still the placeholder; the app
  recognises it by its SHA-256 digest and offers the issue page instead. Setting the constant to the
  project mailbox switches e-mail feedback on.
- **No schema change.** All new settings are `UserDefaults` on the device.

## Left open

- #46: the Home Screen widget (widget extension, App Group, store moved into the group container) and
  "same as yesterday".
- #47: the project mailbox does not exist; the owner creates it and sets
  `PrivacyPolicyText.contactEmail` (and the address pinned in `PrivacyPolicyTests`, then
  `scripts/sync-privacy.sh`).
- #49: iPad store screenshots.
- Everything under "Not done" above.
