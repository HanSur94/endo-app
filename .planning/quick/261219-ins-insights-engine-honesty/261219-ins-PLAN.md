---
phase: quick-261219-ins
plan: 1
type: quick
---

# Quick 261219-ins: insights engine — lags, confounding, suppression periods, unused data, shared vectors

GitHub issues #26, #27, #28 (engine side), #29, #30 and #54 (vectors and generator). Both engines:
`EndoInsights/` (Swift) and `android/insights/` (Kotlin).

## Constraints

- **Descriptive only.** No sentence says what a food, a medication, sleep or activity does. Every new sentence
  passes the forbidden-term scan, in English and in German on the Swift side.
- **No schema change, no workflow change.** SwiftData models, `Repository.swift` and `.github/workflows` belong
  to other work streams. The engine API grows additively; the apps compile unchanged.
- **Two engines, one behaviour.** A change counts as done when both engines return the same insights for the
  shared golden vectors.
- **Zero dependencies**, synthetic data only in fixtures.

## Tasks

1. #54: golden vectors (inputs and expected insights as JSON), read by both test suites; a checked-in
   generator for `stats-goldens.json`.
2. #29: the surviving correlation findings are computed once per run and handed to the recommendation and
   flare engines; one rank pass per pair; target arrays built once.
3. #28: suppression as periods (`InsightsContext.suppression`), the per-day flag as the old path; only cycle
   and bleeding outputs are gated, and only for the affected days.
4. #27: a factor is absent only when its part of the log was used; comparison within the estimated cycle
   phase; exact tests for small samples; one finding per factor and target; phase associations against the
   other cycle days; trend band scaled to the series range; severity-arm wording.
5. #26: the factor's state one and two days earlier, in the same false-discovery family.
6. #30: descriptive cards for medications (before and after the first logged day), pain regions, sleep
   hours and activity minutes.
7. Kotlin port of 2–6, `PARITY.md` with true numbers.

## Done when

- `swift test` in `EndoInsights`, the iOS app unit tests and
  `./gradlew :insights:test :app:testDebugUnitTest :app:lintDebug :app:assembleDebug` pass.
- Both engines match all golden vectors.
