---
phase: quick-261212-dar
plan: 1
type: quick
---

# Quick 261212-dar: user-feedback round — climbing, completed days, streaks, finer body map, feelings, affirmations, avatars

Eight requests from a user of Open Endo 1.0.1 (iOS):

1. Climbing as a sport.
2. See which days are completed.
3. Streaks.
4. Too few body areas.
5. Body areas more fine-grained.
6. More to log for the psyche (sad and so on).
7. Positive affirmations.
8. An avatar to choose, with more avatars to unlock (sheep, goat, cow, …).

## Constraints that shape the design

- **No schema change.** The store is CloudKit-synced and already in production; every item is built on the
  existing models. New enum cases are new raw strings in existing optional string columns; 1.0.x decodes an
  unknown raw defensively (`.other` / nil), so older installs keep working against newer synced data.
- **Enum parity.** `BodyRegion` and `ActivityType` are mirrored in `EndoInsights` (Swift) and in
  `android/insights` (Kotlin, guarded by `EnumRawValueParityTests` + a golden JSON). All three move together.
- **Copy policy.** New English copy passes the `ClaimsPolicy` substring scans (no medical-purpose verbs, no
  gendered tokens, nothing alarmist). Affirmations are first-person statements, never instructions or promises.
- **Honesty.** A "completed day" is a day with a `DayEntry` anchor — the same anchor the check-in and the day
  editor already write. Imported Apple Health samples never complete a day. Streaks and avatars are derived from
  that anchor at read time, so they follow iCloud sync and a deleted day for free. Nothing is stored for them
  except the chosen avatar and the affirmation switch (device-local `UserDefaults`).

## Tasks

1. **Enums.** `ActivityType.climbing` (+ HealthKit `.climbing` mapping, + correlation label). `BodyRegion` grows
   from 10 to 36 cases: left/right splits, head, neck, upper/mid back, ribs, upper/mid abdomen, groin, pelvic
   floor, flanks, sacrum, buttocks, thighs front/back, lower legs. The three coarse cases that are superseded by
   left/right pairs (`shoulder`, `hips`, `upperThighs`) stay decodable and stay visible wherever they are
   marked, but are no longer offered for new marks. Mirror in `EndoInsights` and in Kotlin.
2. **Body map.** Larger silhouette, 19 front / 14 back hotspots, list fallback grouped by side.
3. **Completed days + streaks.** `LoggingProgress` (pure, Foundation-only): logged-day set, current streak,
   longest streak, total. Home gets a week strip (tap a day to open it) and a "Your progress" screen with a
   month calendar.
4. **Feelings.** `EmotionTag` multi-select stored as `FactorReading` rows of a new `FactorKind.emotion`;
   `Repository.setEmotions`, `FactorDay.emotions`; sections in the check-in and the day editor.
5. **Affirmations.** A curated list, one per day (stable for the day, "show another" on tap), Home card,
   Settings switch.
6. **Avatars.** Sixteen animals; the first is available from the start, the rest unlock by total logged days or
   longest streak (never lost again). Picker screen, avatar in the Home header.
7. **Tests + verify.** Unit tests for the progress math, unlock rules, emotion round-trip, enum decode and a
   copy audit for all new strings. Build, run the unit suites, check the screens in the Simulator.

Out of scope here: feelings in the insights engine / Explore / PDF report, German UI copy (iOS ships English
until the v2.1 translation phases), and the Android UI for items 2–8 (Android gets the enum parity only).
