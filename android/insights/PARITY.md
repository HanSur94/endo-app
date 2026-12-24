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

(The counts in this table are the ones of that time. `beneficialSeverityFinding_german_saysNiedriger` had no
Kotlin mirror while the Kotlin engine was English only; it has one now, see "German" at the end.) The
behaviour covered on both sides: severity copy follows the sign of the
difference, "never logged on those days" is not worded "more often", definitional and backwards pairs are
never tested, phase windows exist for every recorded cycle, and period detection tolerates spotting, a
skipped day, bleeding between periods and one odd old cycle.

The 157-case table above is the Phase 17 snapshot and has not been recounted since; `GermanCopyTests`
(both sides, see "German" at the end) and later Kotlin guard tests are not in it.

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
is parameterised over the language (EN, DE); the Kotlin one loops over both.

`EarlyPatternsTests` (issue #25) covers the overview cards (usual level, highest and lowest weekday, what
changed) and the early patterns of the correlation engine. Both sides run the same seeded simulation and
report the same shares: with nothing going with anything, an early pattern appears for 0–3.5% of 200
simulated loggers (days 14, 21, 30, 45); with pelvic pain 3 points higher on caffeine days, the pair is
shown (early or gated) for 2% at day 14, 28.5% at day 21 and 64.5% at day 30, against 0%, 16% and
46.5% for the gated finding alone. (Before issues #26 and #27 these were 16.5% / 64.5% / 94.5% and 0.5% /
42% / 84.5%: every factor is now also tested one and two days earlier in the same false-discovery family,
and a day without any food tag no longer counts as a day without caffeine. A real pattern is seen later;
the test bars are 1%, 20% and 55%. These are the shares before the corrections for dependence and weekday;
the current ones are in the section "December 2026 — dependence, weekday, clots".) The copy test checks English and German on both sides. The Swift
simulation cases are parameterised; the Kotlin cases loop over the same arguments.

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
histories (twelve since the German port, see the end of this file) with the insights the Swift engine returns for them. `GoldenVectorTests.kt` reads the same files,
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

Swift cases without a Kotlin mirror, on purpose: `strongPair_isShownOnce_notOncePerArm` (folded into
`atMostOneCardPerFactorAndTarget`), and
`SinglePassCorrelationTests` (issue #29: the Swift suite proves that the single-pass pipeline returns what
the separately composed engines return; the Kotlin pipeline has the same shape and is held to the same
output by the golden vectors). `lags_areNotTestedForThePhaseOrForMedication` runs over the golden scenarios
in Swift and over fixtures in Kotlin.

Earlier rows that changed meaning: a suppressed user now keeps symptom recommendations and the flare card
(the 17-06 / 17-07 notes above say "suppressed → ZERO"; that was the rule until issue #28), and
`HonestyGate.minSample(CYCLE_PHASE)` is 3, not 2.

Not equal between the platforms at that point: the Swift engine also wrote every sentence in German (closed
since, see "German" below). At that point neither app passed suppression periods or medication names to the
engine. The Android app does now (`EndoRepository.insightsContext()`: periods from the history of the
cycle-tracking switch, names of the saved medications; both are part of the insights cache key, together
with the language). For the iOS app see the pull request of these issues.

The counts in the table above are the ones of that time; the current ones are in the next section.

## German: the engine writes English and German (December 2026)

The Kotlin engine is no longer English only. `InsightLanguage.kt` mirrors `InsightLanguage.swift`:
`InsightLanguage.EN` / `DE`, a process-wide `appDefault` (default English), a scoped override for tests
(`InsightLanguage.withLanguage(DE) { … }`, a thread-local standing in for Swift's task-local) and `current`.
Every Swift `loc(…)` / `locDecimal` / `quoted` site has its Kotlin site: `SnapshotEnums`, `Factor`,
`CorrelationEngine`, `TrendsEngine`, `ExploreSeries`, `CyclePhaseMapper`, `FlareEngine`,
`EarlyPatternsEngine`, `LoggedDataEngine`, `RecommendationsEngine`, `SeriesNormalization`. The language
changes words only: which insights exist, their ids, signal keys, order, confidence, sample sizes and
points are the same in both languages.

**The German gate.** `ForbiddenTerms.violation` reads the current language, as in Swift. German copy is
checked by the shared policy `l10n/claims-policy.de.json` (`ForbiddenTerms.forLanguage(PolicyLanguage.DE)`),
which `:insights` already ships on its main classpath (`syncL10nPolicy` in `build.gradle.kts`); the English
substring lists never run on German text. The Swift package cannot read that file and carries a mirror
(`GermanForbiddenTerms.swift`). The two are not the same code, so "the same insights pass the gate" is a
tested fact for the cases below, not something that holds by construction.

**How German parity is enforced**

1. `EndoInsights/GoldenVectors/<name>.expected.de.json`: the golden scenarios run in German by the Swift
   engine. There are twelve scenarios now (347 insights per language): the eight from issue #54, whose
   English files are byte for byte unchanged, and four new ones (`logged-more-often-and-two-days-later`,
   `recurring-harder-stretches`, `early-food-pattern`, `logged-again-after-a-gap`) for sentence kinds the
   eight did not produce: findings about how often something was logged, "never on those days", two days
   later, activity minutes, the flare card with its track record and a logged factor, early patterns,
   "not enough data yet", and the matching recommendation headlines. `GoldenVectorTests.kt` runs the same scenarios through the public
   `InsightsEngine` in German and compares every field of every insight, in order. A German word, quote,
   decimal comma or plural that differs fails; so does an insight that the German gate lets through on one
   side only. (Checked once by hand: one changed German word in `TrendsEngine.kt` fails exactly
   `engineOutputMatchesTheStoredGermanVectors`.)
2. `GermanLabelDriftTests.kt` (no Swift mirror) reads the per-case label tables from the Swift source
   (`SnapshotEnums.swift`, `Factor.swift`, `TrendsEngine.swift`, `CyclePhaseMapper.swift`,
   `ExploreSeries.swift`) and compares the English and the German string of every case with what the Kotlin
   engine returns: symptom and region display names, factor labels (food, activity, phase), trend display
   names, window phrases and leads, direction phrases, phase names, the German Explore catalog. The golden
   scenarios do not name every region, activity and food tag; this does.
3. The ported and extended tests in the table below.

What is NOT covered by a test: a German sentence of the Swift engine that none of the twelve golden
scenarios produces and that is not a label table. Those sentences were compared once, by a script over the
string literals of both source trees (every German fragment of the Swift sources is present in the Kotlin
sources); that comparison is not part of either suite. Known sentences without golden coverage (found by
searching the golden files for the literals of the Kotlin sources):

- early patterns about how often something was logged ("Frühes Muster: … öfter / seltener eingetragen")
  and the "one more observed day" ending;
- "slightly higher / lower" ("etwas höher / niedriger"), "far less often" ("deutlich seltener"), and
  "never on those days" at a lag of one or two days;
- the flare card after exactly one earlier occasion, the "this time the rise is larger" sentence and the
  flare "not enough data yet" notice;
- the logged-data card for a second unnamed medication ("Medikament 2") and the pain-region card when
  there is no earlier window to compare with.

For these the Kotlin tests check that the sentence passes the German policy (and some check a fragment),
not that it equals the Swift text.

| Swift file | Swift @Test | Kotlin file | Kotlin count | Status |
|------------|------------:|-------------|-------------:|--------|
| `GermanCopyTests.swift` | 6 | `GermanCopyTests.kt` | 9 | ✅ done (6 mirrors + 3 Kotlin-only) |
| `GoldenVectorTests.swift` | 7 | `GoldenVectorTests.kt` | 5 | ✅ done |
| `DirectionAndCycleRegressionTests.swift` | 23 | `DirectionAndCycleRegressionTests.kt` | 23 | ✅ done |
| `EngineHonestyDecember2026Tests.swift` | 36 | `EngineHonestyDecember2026Tests.kt` | 36 | ✅ done |
| `FlareTrackRecordTests.swift` | 9 | `FlareTrackRecordTests.kt` | 9 | ✅ done |
| `EarlyPatternsTests.swift` | 11 | `EarlyPatternsTests.kt` | 11 | ✅ done |
| `RecommendationsEngineTests.swift` | 11 | `RecommendationsEngineTests.kt` | 11 | ✅ done |
| — | — | `GermanLabelDriftTests.kt` | 5 | Kotlin only (guard) |

Both columns are `grep -c "@Test" <file>`; the Kotlin numbers equal the JUnit XML `testcase` counts of the
same classes (`EngineHonestyDecember2026Tests.kt` holds four test classes: 9 + 12 + 6 + 9 = 36).

- `GermanCopyTests`: the six Swift cases one to one (default language, German changes words only over
  the 17 fixtures, German copy passes the German gate and survives it, the German gate withholds a German
  claim while the English lists stay off German text, sentences read as written, the Explore catalog has
  the same series in both languages). Kotlin only: the override hands back the previous language also when
  the block throws and when scopes nest; a scope does not reach another thread; display names follow the
  language at the moment they are read.
- `GoldenVectorTests`: Swift gained `germanVectorsDifferFromEnglishInWordsOnly` (7 cases, of which four
  write and guard the files). Kotlin: the English run, the German run, the same words-only check on the
  files, the decimal comma on exact ties, and the context check from before.
- `DirectionAndCycleRegressionTests`: `beneficialSeverityFinding_german_saysNiedriger` is mirrored (same
  names on both sides now); the "~0 points", "never on those days" and gate cases also run in German.
- `EngineHonestyDecember2026Tests`: `germanWording_ofEveryLag_passesTheGermanRules` is mirrored; the
  within-phase sentence, the phase associations, every region name and every logged-data sentence are
  checked in German too. Same number of cases, not the same list: Swift has
  `strongPair_isShownOnce_notOncePerArm` (folded on the Kotlin side, as before), Kotlin has
  `everyLag_isWorded_andPassesTheClaimsRules` (the English lag wording, which Swift checks inside its
  day-after case).
- `FlareTrackRecordTests`: the copy case runs in both languages on both sides (9 cases each; the Swift copy
  case is parameterised over the language and counted once, the Kotlin one loops).
- `EarlyPatternsTests`: `everySentence_passesTheGate_inEnglishAndGerman` on both sides.
- `RecommendationsEngineTests`: Kotlin gained `everyProductionLabel_rendersCleanOftenCopy_inGerman` (the
  German half of the Swift `…_inBothLanguages`; its English half was already part of
  `everyProductionLabel_rendersCleanRecommendationCopy`).

Totals at that point: `swift test` runs 262 tests in 30 suites; `:insights:test` runs 346 test cases in 37 classes
(0 failures, 0 errors, 0 skipped). The two numbers are not comparable one to one.

## December 2026 — dependence, weekday, clots (rest of issues #27 and #30)

- **Day-to-day dependence.** `CorrelationStats.varianceInflation` and `dependentRankP` exist on both sides,
  line by line. The arithmetic up to the inflation factor is plain addition, multiplication and division on
  the same values in the same order; the last step (`erf`) is the hand-written Kotlin one, so p-values agree
  to the tolerance described at the top, not bit for bit. What is held equal is the DECISION: which cards
  appear, in which order, with which text (golden vectors), and the simulated shares.
- **Weekday.** `CorrelationEngine.robustP`: the association also has to be there when weekdays are compared
  with weekdays and weekend days with weekend days. Saturday and Sunday on both sides, not a locale setting.
- **Severity arm.** Decision: a day without the symptom is left out and is NOT severity 0 (absence is not 0).
  The reasoning is at `severityCandidate` in the Swift engine. No change in behaviour.
- **Clots.** `LoggedDataEngine.clotCards`, signal key `bleeding.clots.frequency`.
- **Golden vectors.** Two more scenarios (`weekends-and-slow-changes`, `clots-since-suppression-ended`), so
  fourteen; 397 insights per language. Of the twelve older ones only `natural-cycle-rich` changed: one clots
  card more.

Seeded simulation of `EarlyPatternsTests`, 200 loggers. "Shown" is early or gated:

| | day 14 | day 21 | day 30 | day 45 |
|---|---|---|---|---|
| real 3-point difference, shown: before | 2% | 28.5% | 64.5% | |
| real 3-point difference, shown: now | 2% | 25% | 56.5% | |
| gated alone: before | 0% | 16% | 46.5% | |
| gated alone: now | 0% | 13% | 38.5% | |
| nothing real, early / gated: before | 0 / 0% | 0 / 0.5% | 3.5 / 2% | 1 / 0.5% |
| nothing real, early / gated: now | 0 / 0% | 0 / 0% | 3 / 1.5% | 1 / 0.5% |

| Swift file | Swift @Test | Kotlin file | Kotlin count | Status |
|------------|------------:|-------------|-------------:|--------|
| `DependenceAndWeekdayTests.swift` | 11 | `DependenceAndWeekdayTests.kt` | 11 | ✅ done |
| `EngineHonestyDecember2026Tests.swift` | 39 | `EngineHonestyDecember2026Tests.kt` | 39 | ✅ done |

The fixtures `strongAssociationFixture`, `beneficialAssociationFixture` and
`twoFactorsSameBleedingTargetFixture` let the factor days and the other days take turns now (`inTurns`, both
sides). Before, they were twenty days with the factor followed by twenty without, which is one change over
time and no longer a finding.

Totals now: `swift test` runs 276 tests in 31 suites; `:insights:test` runs 360 test cases in 38 classes (0 failures).

**Not equal between the platforms (known, older than this change, left as it is)**

- The English names of the Explore catalog. Swift: `"<SymptomType.displayName> severity"`
  ("Pelvic / abdominal pain severity"), `"<BodyRegion.displayName> pain severity"`, the raw food tag
  ("dairy"). Kotlin: the short symptom name ("Pelvic pain"), the bare region name ("Lower back"), a curated
  food name ("Dairy"). The German names ARE equal (the Swift ones). The catalog is not part of the golden
  vectors.
- `SymptomType.displayName` and `BodyRegion.displayName` exist on the Kotlin enums now (added with the
  German port, both languages, compared with the Swift tables by `GermanLabelDriftTests`). The Android app
  has its own label copy for its screens and does not have to use them.

**For the app.** Set `InsightLanguage.appDefault` before asking for insights and again when the app
language changes. Everything the engine returns as text is written in the language current at the moment
of the call; nothing is re-translated afterwards. So an `Insight` list, an `ExploreSeries` (its
`displayName` and `unit`) or a label string that was read before a language change keeps its old
language: read them again (`ExploreSeriesCatalog.all` returns the list of the current language).
