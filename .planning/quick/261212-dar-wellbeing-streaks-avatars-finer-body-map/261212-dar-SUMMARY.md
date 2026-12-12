---
phase: quick-261212-dar
plan: 1
status: complete
subsystem: ios-logging-home
tags: [body-map, activity, feelings, streaks, affirmations, avatars, android-parity]
key-files:
  created:
    - Sources/EndoApp/Domain/EmotionTag.swift
    - Sources/EndoApp/Domain/LoggingProgress.swift
    - Sources/EndoApp/Domain/Avatar.swift
    - Sources/EndoApp/Content/Affirmations.swift
    - Sources/EndoApp/Features/DayLog/EmotionPicker.swift
    - Sources/EndoApp/Features/Wellbeing/AffirmationCard.swift
    - Sources/EndoApp/Features/Progress/AvatarViews.swift
    - Sources/EndoApp/Features/Progress/LoggingProgressView.swift
    - android/app/src/main/kotlin/com/endoapp/app/domain/CatalogPresentation.kt
  modified:
    - Sources/EndoApp/Domain/BodyRegion.swift
    - Sources/EndoApp/Domain/ActivityType.swift
    - Sources/EndoApp/Domain/FactorKind.swift
    - Sources/EndoApp/Domain/FactorDay.swift
    - Sources/EndoApp/Persistence/Repository.swift
    - Sources/EndoApp/Features/DayLog/BodyMapView.swift
    - Sources/EndoApp/Features/DayLog/DayLogEditorView.swift
    - Sources/EndoApp/Features/CheckIn/DailyCheckInView.swift
    - Sources/EndoApp/Features/Home/HomeView.swift
    - Sources/EndoApp/Features/Settings/SettingsView.swift
    - Sources/EndoApp/Health/HealthSampleMapping.swift
    - EndoInsights/Sources/EndoInsights/SnapshotEnums.swift
    - EndoInsights/Sources/EndoInsights/Factor.swift
    - android/insights/src/main/kotlin/com/endoapp/insights/SnapshotEnums.kt
    - android/app/src/main/kotlin/com/endoapp/app/ui/tracking/BodySilhouette.kt
---

# Quick 261212-dar Summary: user-feedback round on iOS

Eight requests from a user of Open Endo 1.0.1. All eight are built on iOS. Android got the enum parity the
drift tests require, plus the finer body map. Nothing changes the SwiftData schema (still V6).

## What each request became

| Request | Result |
|---------|--------|
| Climbing as a sport | `ActivityType.climbing` ("Climbing / bouldering"), appended after `.other`; pickers use `pickerOrder` so "Something else" stays last. HealthKit climbing workouts map to it. |
| Which day is completed | A logged day is a day with a `DayEntry` anchor (check-in or day editor). Home shows a "Your week" strip of the last 7 days; "Your progress" shows a month calendar. Tapping a day opens its editor. |
| Streaks | `LoggingProgress` derives current run, longest run and total days at read time. The current run counts back from today, or from yesterday while today is still open. Copy stays gentle: no loss wording, rest days named as fine. |
| Too few body areas / finer body | 26 areas appended to `BodyRegion` (36 in all, 33 offered). Front has 19 hotspots, back 14, left and right kept apart. The three coarse areas (`shoulder`, `hips`, `upperThighs`) stay readable and editable where already marked but are not offered for new marks. The map uses the full card width. |
| More to log for the psyche | 22 feelings in two groups ("Weighing on me", "Lifting me up"), many per day, in the check-in and the day editor. Stored as `FactorReading` rows with kind `emotion`. |
| Positive affirmations | 32 first-person lines, one per calendar day, on a Home card with "Show a different one". Can be turned off in Settings. |
| Avatars to choose and unlock | 17 illustrated companions (sheep from day one; goat, chick, cow, chicken, hamster, duck, rabbit, cat, dog, fawn, horse, red panda, hedgehog, fox, owl, koala), unlocked by total logged days or by longest run. An unlocked companion stays unlocked. |

## Two behaviour changes outside the literal list

- The check-in now reveals the body map for headache, pain during bleeding and pain during intimacy as well
  as pelvic and back/leg pain, since the map now has head, neck and pelvic-floor areas.
- "Done" on the pain-area sheet stores the severity the sheet shows. Before, a new mark that was never
  adjusted showed 6/10 but was dropped on "Done". Swiping the sheet away still leaves the area unmarked.

## Decisions

- Streaks and unlocks are derived, never stored, so a deleted day takes its count with it and there is
  nothing to migrate. Only display preferences live in `UserDefaults` (`avatar.selected`,
  `avatar.seenUnlockedCount`, `affirmations.enabled`).
- Unlocks by run use the longest run, so a missed day never takes a companion away.
- Feelings are excluded from `daySnapshots()`: the insights engine, Explore and the PDF report do not read
  them yet.
- New enum cases are appended, never reordered, on both platforms (raw values are the parity contract).
- Companions are bundled illustrations, drawn on a pen.dev board from one shared style prompt
  (`design/companions/README.md`, vector masters in `design/companions/svg`, PNG image sets in
  `Assets.xcassets/Companions`). Seven more animals (squirrel, pig, donkey, otter, alpaca, capybara,
  unicorn) are laid out on the board but have no artwork yet: the pen.dev plan's generation limit was
  reached. Their rungs on the ladder are kept free.
- UI copy is English, like the rest of iOS `main`, and written around the ClaimsPolicy substring scans.
  Companion names are audited with whole-word matching for the gendered list ("Sheep" contains "she").

## Android

Done by a delegated agent, reviewed here: the 26 areas and `CLIMBING` in `:insights` (enum, golden JSON,
factor label, Explore labels), labels in `TrackingCopy`, the body map with the iOS outline and the same
hotspot coordinates, tappable marked-area rows, picker order, Health Connect rock climbing → `climbing`.

- Android's copy audit also scans region labels for imperatives, so "Left shoulder" / "Right shoulder"
  (contains "should") are worded "Left collarbone / upper arm" / "Right collarbone / upper arm" there,
  following the existing `SHOULDER` → "Neck / collarbone" precedent. Explore labels in `:insights` keep the
  Swift wording.
- Not ported to Android: completed days, streaks, feelings, affirmations, companions. `FactorKind.emotion`
  is not mirrored in `insightsbridge/FactorKind.kt`.

## Verification

- `EndoAppTests`: 370 tests in 50 suites passed. `EndoInsightsTests`: 156 tests in 18 suites passed.
- `EndoAppUITests`: `CheckInFlowUITests` (4) and `LoggingFlowUITests` (4) passed; they cover the body map
  sheet whose "Done" behaviour changed.
- Simulator (iPhone 17 Pro, iOS 26.5, demo seed), dark and light: Home (companion badge, week strip, streak
  chip, affirmation card), check-in (climbing row, body map front and back, severity sheet, feelings chips,
  save), "Your progress", companion picker (select goat, locked cow ignored), Settings "Home screen" section.
- Android: `./gradlew :insights:test` 240 passed; `:app:testDebugUnitTest` 516 run, 0 failed, 1 skipped
  (pre-existing generator). No emulator or device run; instrumentation tests compiled only.

## Not done

- The rest of `EndoAppUITests` was not run.
- No App Store build or version bump.
- No German copy (waits for the v2.1 translation phases).
