---
phase: quick-261224-ins
plan: 1
type: quick
---

# Quick 261224-ins: insights engine, what was left of #27 and #30

Follow-up of 261219-ins ("Left open"). Both engines: `EndoInsights/` (Swift) and `android/insights/` (Kotlin).

## Constraints

- Descriptive only; every sentence passes the claims rules in English and German.
- Deterministic, no dependencies, public API unchanged, same output from both engines.
- Chance findings must not go up; the seeded 3-point effect stays visible for about half of the loggers or
  more at day 30.

## Tasks

1. #27, dependence: seeded histories with day-to-day persistence and with a weekly rhythm as a yardstick,
   then the gentlest correction that brings their chance findings down.
2. #27, weekday: compare weekdays with weekdays and weekend days with weekend days, or check that the
   association survives that comparison.
3. #27, severity arm: decide about unlogged days as zero and write the decision down.
4. #30: a card for clots on bleeding days, respecting suppression.
5. Kotlin port, golden vectors through the generator, `PARITY.md`, golden README.

## Done when

- `swift test` in `EndoInsights`, `:insights:test`, `:app:testDebugUnitTest` and the iOS unit tests pass.
- The seeded simulation is re-run and reported before and after.
