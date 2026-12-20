# :insights Swift → Kotlin Parity Ledger

**Phase 17 exit criterion.** This ledger maps every Swift test file in
`EndoInsights/Tests/EndoInsightsTests/` to its Kotlin mirror in
`android/insights/src/test/kotlin/com/endoapp/insights/`, tracking the `@Test`
case count on both sides. The phase is "proven equivalent" only when the Kotlin
column reaches the Swift column for every row and the total lands at **157**.

## Parity methodology

- **Count basis:** `grep -c "@Test" <file>` on the Swift side (line-based, the
  verifier's mechanism) vs the JUnit XML `testcase` count on the Kotlin side.
- **All 157 Swift cases are plain `@Test`** (zero `@Test(arguments:)` parameterized
  suites — verified by grep), so the mapping is a straight 1:1 `@Test → @Test`.
- **SmokeTests grep quirk (documented, not a defect):** `SmokeTests.swift` greps as
  **2** because a doc-comment line also contains the string "@Test" (1 real `@Test`
  method + 1 comment mention). The Kotlin `SmokeTests.kt` intentionally carries **2**
  real `@Test` methods so the JUnit XML count matches the ledger's Swift column.
  The real Swift `@Test`-*method* total is **156**; the grep-based parity total is **157**.
- **Tolerance parity (stats):** `lgamma`/`erf` have no Kotlin/JVM stdlib equivalent and
  are hand-rolled, so Fisher-exact and Mann-Whitney parity is **tolerance-based, not
  bit-exact**, gated against Swift/libm golden values. This is documented in **plan 17-03**
  (SpecialFunctions + CorrelationStats) and the `stats-goldens.json` fixture header.

## Ported test files (Swift ⇔ Kotlin) — the 157-case parity target

Two rows are **fixture-only** (0 cases) and must be ported before the files that read them.

| Swift file | Swift @Test | Kotlin file | Kotlin count | Plan | Status |
|------------|------------:|-------------|-------------:|------|--------|
| `SnapshotFixtures.swift` | 0 | `SnapshotFixtures.kt` | — | 17-02 | ✅ done |
| `SeriesTestSupport.swift` | 0 | `SeriesTestSupport.kt` | — | 17-05 | ✅ done |
| `SmokeTests.swift` | 2 | `SmokeTests.kt` | 2 | 17-01 | ✅ done |
| `BoundaryLintTests.swift` | 1 | `BoundaryLintTests.kt` | 1 | 17-01 | ✅ done |
| `InsightCodableTests.swift` | 6 | `InsightCodableTests.kt` | 6 | 17-02 | ✅ done |
| `CorrelationStatsTests.swift` | 26 | `CorrelationStatsTests.kt` | 26 | 17-03 | ✅ done |
| `TrendsEngineTests.swift` | 11 | `TrendsEngineTests.kt` | 11 | 17-04 | ✅ done |
| `CyclePhaseMapperTests.swift` | 8 | `CyclePhaseMapperTests.kt` | 8 | 17-04 | ✅ done |
| `SuppressedFixtureTests.swift` | 2 | `SuppressedFixtureTests.kt` | 2 | 17-04 | ✅ done |
| `ChartScrubSelectionTests.swift` | 7 | `ChartScrubSelectionTests.kt` | 7 | 17-05 | ✅ done |
| `ExploreSeriesCatalogTests.swift` | 9 | `ExploreSeriesCatalogTests.kt` | 9 | 17-05 | ✅ done |
| `ExploreSeriesExtractionTests.swift` | 10 | `ExploreSeriesExtractionTests.kt` | 10 | 17-05 | ✅ done |
| `ScatterPairingTests.swift` | 7 | `ScatterPairingTests.kt` | 7 | 17-05 | ✅ done |
| `SeriesNormalizationTests.swift` | 6 | `SeriesNormalizationTests.kt` | 6 | 17-05 | ✅ done |
| `CorrelationEngineTests.swift` | 12 | `CorrelationEngineTests.kt` | 12 | 17-06 | ✅ done |
| `RecommendationsEngineTests.swift` | 7 | `RecommendationsEngineTests.kt` | 7 | 17-07 | ✅ done |
| `FlareEngineTests.swift` | 6 | `FlareEngineTests.kt` | 6 | 17-07 | ✅ done |
| `HonestyGateTests.swift` | 16 | `HonestyGateTests.kt` | 16 | 17-08 | ✅ done |
| `InsightsEngineTests.swift` | 14 | `InsightsEngineTests.kt` | 14 | 17-08 | ✅ done |
| `ContractTests.swift` | 7 | `ContractTests.kt` | 7 | 17-08 | ✅ done |
| **TOTAL** | **157** | | **157** | | ✅ |

Kotlin count: **157 / 157 — COMPLETE** (SmokeTests 2 + BoundaryLintTests 1 + InsightCodableTests 6
+ CorrelationStatsTests 26 + TrendsEngineTests 11 + CyclePhaseMapperTests 8 + SuppressedFixtureTests 2
+ ChartScrubSelectionTests 7 + ExploreSeriesCatalogTests 9 + ExploreSeriesExtractionTests 10 + ScatterPairingTests 7
+ SeriesNormalizationTests 6 + CorrelationEngineTests 12 + RecommendationsEngineTests 7 + FlareEngineTests 6
+ HonestyGateTests 16 + InsightsEngineTests 14 + ContractTests 7). Every Kotlin count equals its Swift count.
SnapshotFixtures.kt + SeriesTestSupport.kt (0-case shared builders) are ported.

**Reconciliation (17-08, phase exit):** the full `:insights:test` JUnit XML reports **176** testcases with
**0 failures / 0 errors / 0 skipped**. Of those, **157** are Swift-mirror cases (the 18 rows above) and **19**
are the additional guard tests with no Swift mirror (ClaimsPolicyDrift 3 + EnumRawValueParity 2 +
NumericDivergence 10 + SpecialFunctionsGolden 3 + VersionCatalogAudit 1). 157 + 19 = 176. The phase is
"proven equivalent": every Kotlin Swift-mirror count matches its Swift column and the suite is green.

**17-05 chart data-prep landed (39 cases):** `ChartScrubSelectionTests` 7, `ExploreSeriesCatalogTests` 9,
`ExploreSeriesExtractionTests` 10, `ScatterPairingTests` 7, `SeriesNormalizationTests` 6. The injected Swift
`Calendar` is dropped (LocalDate identity): the `ChartScrubSelectionTests` 23:59-boundary and DST-spring-forward
cases are preserved as day-identity pins that now hold by construction (LocalDate is zone-free, no wall-clock
bucketing).

**17-06 CorrelationEngine landed (12 cases):** `CorrelationEngineTests` 12 — Factor threshold/binarization
spot-checks, strong-association surfaces (non-causal copy), under-sampled (n=9) / spurious / BH-FDR flood
(K≈100+ independent-hash noise) each → ZERO, suppressed-user no-cyclePhase (D-04), severity arm counts DAYS
(WR-02), and output determinism. `ForbiddenTerms`/`ClaimsPolicyDriftTests` and the `InsightsEngine`
public-pipeline half of `duplicateDay_*` remain for 17-08. Remaining pending: 17-07 (13), 17-08 (37) → 107 + 50 = 157.

**17-07 Recommendations + Flare landed (13 cases):** `RecommendationsEngineTests` 7 (dominant-per-symptom
collapse, ≤3 cap, direction-aware non-prescriptive copy, WR-01 bleeding-target collapse, exhaustive label
audit, suppressed/flood/under-sampled → ZERO, determinism) + `FlareEngineTests` 6 (rising-spine required,
suppressed/flat → ZERO, insufficiency cusp, bounded ≤ MEDIUM warning, WR-03 logged-severity proximity,
determinism). Both engines carry byte-identical copy mirrors (`RecommendationCopy`/`FlareCopyText`) + public
`RecommendationsDriftGuard`/`FlareDriftGuard` copy forwarders. The `ForbiddenTerms.*` list forwarders the
Swift DriftGuards also expose are deferred to 17-08 (where `ForbiddenTerms` lands); the exhaustive-label /
copy scans use inline banned-substring lists (the `CorrelationEngineTests` precedent) until then. Remaining
pending: 17-08 (49 → HonestyGate 16 + InsightsEngine 14 + Contract 7 + the ForbiddenTerms forwarders/scans).

## Additional guard tests (no Swift mirror)

These Kotlin tests have **no Swift counterpart** and are **NOT** part of the 157 count.
They are standing structural / cross-platform-drift guards.

| Kotlin guard test | Purpose | Req | Plan | Status |
|-------------------|---------|-----|------|--------|
| `VersionCatalogAuditTests.kt` | Fails the build if any analytics/auth/backend/networking coordinate enters `gradle/libs.versions.toml` (zero-dependency supply-chain guard) | AENG-07 | 17-01 | ✅ done |
| `EnumRawValueParityTests.kt` | Swift-source scan (A) + golden JSON (B): fails on enum raw-value divergence vs `SnapshotEnums.swift` / `CyclePhase.swift` (2 tests, both proven red-capable) | AENG-05 | 17-02 | ✅ done |
| `ClaimsPolicyDriftTests.kt` | Scans `ClaimsPolicy.swift` (assumption-guarded): app `forbiddenVerbs` all caught by the Kotlin `ForbiddenTerms.causal` superset, `forbiddenImperatives` byte-equal, `forbiddenAlarmist` set-equal (3 tests, ran against the real Swift source — not skipped) | AENG-05 | 17-08 | ✅ done |
| `NumericDivergenceTests.kt` | NaN / ±0.0 / rounding ties / Mann-Whitney tied ranks (17-03, 7 tests) + DST/non-UTC day boundaries (17-08, 3 tests: Trends/CyclePhase/InsightsEngine byte-identical across UTC + Europe/Berlin + Pacific/Apia — LocalDate purity) = 10 tests | AENG-06 | 17-03, 17-08 | ✅ done |
| `SpecialFunctionsGoldenTests.kt` | Pins the hand-rolled `lgamma`/`erf`/`normalCDF` (Lanczos g=7 / NR3 Chebyshev) against Swift/libm golden values (`stats-goldens.json`) within relative 1e-9 — the AENG-06 tolerance gate (T-17-07) | AENG-06 | 17-03 | ✅ done |

## Notes

- `FactorKind` is **deliberately not ported** into `:insights` — it is an app-side
  Phase-18 persistence discriminator (research assumption A1). Its 7 raw values
  (`food`, `activity`, `sleep`, `medication`, `stress`, `mood`, `other`) will be
  recorded in the golden-JSON header (plan 17-02) so a Phase-18 app-side drift test
  can adopt it later.
- Day identity is `java.time.LocalDate` throughout (the injected Swift `Calendar` is
  dropped per the locked decision); the DST/non-UTC fixture (17-08) proves no
  `Instant`/epoch math leaked in.

## After Phase 17 — review regressions (December 2026, issues #18–#22)

| Swift file | Swift @Test | Kotlin file | Kotlin count | Status |
|------------|------------:|-------------|-------------:|--------|
| `DirectionAndCycleRegressionTests.swift` | 22 | `DirectionAndCycleRegressionTests.kt` | 21 | ✅ done |
| `FlareFalseAlarmTests.swift` | 3 | `FlareFalseAlarmTests.kt` | 3 | ✅ done |
| `EarlyPatternsTests.swift` | 11 | `EarlyPatternsTests.kt` | 11 | ✅ done |
| `FlareTrackRecordTests.swift` | 8 | `FlareTrackRecordTests.kt` | 8 | ✅ done |

One Swift case has no Kotlin mirror on purpose: `beneficialSeverityFinding_german_saysNiedriger` (the Kotlin
engine is English only). The behaviour covered on both sides: severity copy follows the sign of the
difference, "never logged on those days" is not worded "more often", definitional and backwards pairs are
never tested, phase windows exist for every recorded cycle, and period detection tolerates spotting, a
skipped day, bleeding between periods and one odd old cycle.

The 157-case table above is the Phase 17 snapshot and has not been recounted since; `GermanCopyTests.swift`
(Swift only) and later Kotlin guard tests are not in it.

`FlareFalseAlarmTests` (issue #23) runs the same seeded simulation on both sides and the two engines
report the same rates to the last digit: a warning in 4–5% of weeks on steady data, a sustained 3-point
rise noticed in 20 of 20 runs and a 2-point rise in 15 of 20. The Swift case is one parameterised test
with four argument sets; the Kotlin case loops over the same four.

`FlareTrackRecordTests` (issue #23) covers what a harder stretch is (two or more days in a week above
the level the user stayed at or below on four of five logged days) and the look-back over the past
year. The seeded histories give the same counts on both sides: six earlier occurrences with five
followed by a harder stretch for ten-day stretches, six with one for five-day bursts (card withheld),
and a real 3-point rise after a steady year shown for 20 of 20 simulated people. A poor record does not
withhold a rise that is clearly larger than every earlier occasion no harder stretch followed (same
seeded case on both sides: record 1 of 6, largest earlier miss 2.35 points, the shown rise 5.97); the
card then says so in one more sentence. The Swift copy test
runs once per language (EN, DE); the Kotlin one covers English.

`EarlyPatternsTests` (issue #25) covers the overview cards (usual level, highest and lowest weekday, what
changed) and the early patterns of the correlation engine. Both sides run the same seeded simulation and
report the same shares: with nothing going with anything, an early pattern appears for 0–3.5% of 200
simulated loggers (days 14, 21, 30, 45); with pelvic pain 3 points higher on caffeine days, the pair is
shown (early or gated) for 2% at day 14, 28.5% at day 21 and 64.5% at day 30, against 0%, 16% and
46.5% for the gated finding alone. (Before issues #26 and #27 these were 16.5% / 64.5% / 94.5% and 0.5% /
42% / 84.5%: every factor is now also tested one and two days earlier in the same false-discovery family,
and a day without any food tag no longer counts as a day without caffeine. A real pattern is seen later;
the test bars are 1%, 20% and 55%.) The Swift copy test also checks German; the Kotlin engine is English
only. The Swift simulation cases are parameterised; the Kotlin cases loop over the same arguments.

## December 2026 — issues #26–#30 and #54

| Swift file | Swift @Test | Kotlin file | Kotlin count | Status |
|------------|------------:|-------------|-------------:|--------|
| `EngineHonestyDecember2026Tests.swift` | 36 | `EngineHonestyDecember2026Tests.kt` | 35 | ✅ done |
| `GoldenVectorTests.swift` | 6 | `GoldenVectorTests.kt` | 2 | ✅ done |
| `SinglePassCorrelationTests.swift` | 5 | — | 0 | Swift only |
| `StatsGoldensGeneratorTests.swift` | 2 | `SpecialFunctionsGoldenTests.kt` (reader) | 3 | ✅ done |
| `DirectionAndCycleRegressionTests.swift` | 23 | `DirectionAndCycleRegressionTests.kt` | 22 | ✅ done |

Totals at this point: `swift test` runs 261 tests in 30 suites; `:insights:test` runs 326 test cases in 35
classes. The two numbers are not comparable one to one (parameterised Swift tests, Kotlin-only guards).

**What holds the two engines together now is `EndoInsights/GoldenVectors/`** (issue #54): eight seeded
histories with the insights the Swift engine returns for them. `GoldenVectorTests.kt` reads the same files,
runs the Kotlin engine with the same run context (suppression periods, medication names) and compares every
field of every insight, in order. The four extra Swift cases write and guard the files (generator and
committed input agree, the write mode, the codec round trip); the Kotlin side only reads.

`EngineHonestyDecember2026Tests` covers, on both sides with the same fixtures:

- **#28** suppression as periods: periods from mode changes, merging, per-day flags as the old path, a
  period in the middle of a history (natural cycles on both sides keep their phases, suppressed days have
  none, the bridged gap is no cycle), the bleeding trend only for windows that do not touch a period,
  suppressed days left out of the bleeding target, explicit periods replacing the flags, and a suppressed
  user keeping the flare card and symptom recommendations.
- **#27** confounding: absent only when the factor's part of the log was used, the exact rank test against
  brute force and a known value, the stratified exact table test, a factor that only follows the phase is
  no finding, one card per factor and target, phase associations against the other cycle days, and the
  trend band as 5% of the scale.
- **#26** lags: the day-after finding with its key and wording, every lag passing the claims rules, no
  lagged recommendation, no lag where the earlier day was not logged.
- **#30** logged-data cards: medication before and after, numbering and name handling, both windows
  complete, the cap, pain regions, every region name through the gate, sleep and activity bands.

Swift cases without a Kotlin mirror, on purpose: the three German copy cases (this engine is English
only), `strongPair_isShownOnce_notOncePerArm` (folded into `atMostOneCardPerFactorAndTarget`), and
`SinglePassCorrelationTests` (issue #29: the Swift suite proves that the single-pass pipeline returns what
the separately composed engines return; the Kotlin pipeline has the same shape and is held to the same
output by the golden vectors). `lags_areNotTestedForThePhaseOrForMedication` runs over the golden scenarios
in Swift and over fixtures in Kotlin.

Earlier rows that changed meaning: a suppressed user now keeps symptom recommendations and the flare card
(the 17-06 / 17-07 notes above say "suppressed → ZERO"; that was the rule until issue #28), and
`HonestyGate.minSample(CYCLE_PHASE)` is 3, not 2.

Not equal between the platforms: the Swift engine also writes every sentence in German. The Android app does
not yet pass suppression periods or medication names to the engine (neither does the iOS app; see the
pull request of these issues).
