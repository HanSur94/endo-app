---
phase: quick-261219-ins
plan: 1
status: complete
subsystem: insights-engine
tags: [insights, correlation, suppression, golden-vectors, android-parity]
key-files:
  created:
    - EndoInsights/Sources/EndoInsights/Suppression.swift
    - EndoInsights/Sources/EndoInsights/LoggedDataEngine.swift
    - EndoInsights/GoldenVectors/README.md
    - EndoInsights/Tests/EndoInsightsTests/GoldenVectorTests.swift
    - EndoInsights/Tests/EndoInsightsTests/StatsGoldensGeneratorTests.swift
    - EndoInsights/Tests/EndoInsightsTests/EngineHonestyDecember2026Tests.swift
    - android/insights/src/main/kotlin/com/endoapp/insights/Suppression.kt
    - android/insights/src/main/kotlin/com/endoapp/insights/LoggedDataEngine.kt
    - android/insights/src/test/kotlin/com/endoapp/insights/GoldenVectorTests.kt
    - android/insights/src/test/kotlin/com/endoapp/insights/EngineHonestyDecember2026Tests.kt
  modified:
    - EndoInsights/Sources/EndoInsights/CorrelationEngine.swift
    - EndoInsights/Sources/EndoInsights/CorrelationStats.swift
    - EndoInsights/Sources/EndoInsights/CyclePhaseMapper.swift
    - EndoInsights/Sources/EndoInsights/InsightsEngine.swift
    - android/insights/src/main/kotlin/com/endoapp/insights/CorrelationEngine.kt
    - android/insights/src/main/kotlin/com/endoapp/insights/CorrelationStats.kt
    - android/insights/src/main/kotlin/com/endoapp/insights/CyclePhaseMapper.kt
    - android/insights/src/main/kotlin/com/endoapp/insights/InsightsEngine.kt
    - android/insights/PARITY.md
---

# Quick 261219-ins Summary: insights engine

Both engines changed together and return the same insights for eight shared seeded histories.

## What changed

- **Shared golden vectors (#54).** `EndoInsights/GoldenVectors/` holds inputs and expected insights as JSON.
  The Swift suite writes and checks them, the Kotlin suite reads the same files. `stats-goldens.json` now has
  a checked-in generator. The first run of the Kotlin suite against the vectors found a real difference: the
  Kotlin engine wrote 5.25 as "5.3", the Swift engine as "5.2". Fixed on the Kotlin side.
- **One pass (#29).** The surviving findings are computed once per run and handed to the recommendation and
  flare engines. Each pair is ranked once. Output unchanged, proven by a test that composes the engines the
  old way.
- **Suppression per period (#28, engine side).** `InsightsContext.suppression` takes date ranges; without it
  the per-day flag is read as before. A suppressed day is no period day, is in no phase window and is left
  out of the bleeding target. Symptom insights, recommendations and the flare card are no longer withheld.
- **Confounding (#27).** A factor is absent only on a day its part of the log was used. Pairs are compared
  within the estimated cycle phase. Small samples get exact tests. One card per factor and target. A phase
  association needs the symptom logged clearly more often in the phase than on the other cycle days. The
  trend band is 5% of the scale. The severity arm says it speaks about the days the symptom was logged.
- **Lags (#26).** The factor's state one and two days earlier is tested in the same false-discovery family,
  worded "the day after you logged …". Recommendations and the flare card use same-day findings only.
- **Unused data (#30).** Descriptive cards: severity before and after a medication was first logged, pain
  regions on x of the last 30 days, severity by sleep-hour and activity-minute bands. Names are put in after
  the claims scan.

## The price

More tests in one family and a stricter "absent" mean a real pattern is seen later. In the seeded
simulation (pelvic pain 3 points higher on caffeine days) the pair is shown for 2% of loggers at day 14,
28.5% at day 21 and 64.5% at day 30; before it was 16.5%, 64.5% and 94.5%. Chance findings stay at 0–3.5%.

## Left open

- The apps do not pass suppression periods or medication names yet (repository and cache key: data stream).
- No test that accounts for day-to-day dependence of the series, no weekday adjustment, no severity arm that
  counts unlogged days as zero, no card for clots.
