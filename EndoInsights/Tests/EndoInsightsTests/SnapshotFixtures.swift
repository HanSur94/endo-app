// EndoInsights — synthetic `[DaySnapshot]` fixture DSL for the TrendsEngine suite (Phase 5, D-11).
//
// Lifts the fixed-UTC-calendar + fixed-anchor + day-offset builder from `CycleMathTests.swift` so
// day-bucketing is timezone-stable in CI and `today` is injected (no `Date.now` anywhere). Every
// builder returns in-memory `[DaySnapshot]` value types — NO `ModelContainer`, NO SwiftData (the SC1
// separation the package tests are the proof of). The keystone is `suppressedNoBleedingFixture` (SC3):
// months of suppressed, no-bleeding days that must yield NO bleeding/cycle Insight.
import Testing
import Foundation
@testable import EndoInsights

/// Shared fixture helpers for the TrendsEngine suites.
enum Fixtures {

    // A fixed, deterministic calendar (UTC) so day-bucketing is timezone-stable in CI.
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// A fixed anchor: 2025-01-01 00:00:00 UTC (matches `CycleMathTests`).
    static let anchor = Date(timeIntervalSince1970: 1_735_689_600)

    /// `anchor + offset` days, at start-of-day in the fixed calendar.
    static func day(_ offset: Int) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: anchor)!)
    }

    /// A single-day `DaySnapshot` builder defaulting EVERY field to absent/nil/empty.
    ///
    /// Pass `offset` (days from `anchor`) and only the signals under test; everything else stays
    /// honestly unlogged (`nil`/`[]`/`false`).
    static func snapshot(
        offset: Int,
        symptoms: [SymptomPoint] = [],
        pain: [PainPoint] = [],
        flow: FlowIntensity? = nil,
        clots: Bool = false,
        foodTags: [FoodTag] = [],
        activityType: ActivityType? = nil,
        activityMinutes: Double? = nil,
        activityIntensity: ActivityIntensity? = nil,
        sleepHours: Double? = nil,
        sleepQuality: SleepQuality? = nil,
        medicationsTaken: [UUID] = [],
        tookPRN: Bool = false,
        stress: Int? = nil,
        mood: Int? = nil,
        hasNote: Bool = false,
        suppressed: Bool = false
    ) -> DaySnapshot {
        DaySnapshot(
            day: day(offset),
            symptoms: symptoms,
            pain: pain,
            flow: flow,
            clots: clots,
            foodTags: foodTags,
            activityType: activityType,
            activityMinutes: activityMinutes,
            activityIntensity: activityIntensity,
            sleepHours: sleepHours,
            sleepQuality: sleepQuality,
            medicationsTaken: medicationsTaken,
            tookPRN: tookPRN,
            stress: stress,
            mood: mood,
            hasNote: hasNote,
            suppressed: suppressed
        )
    }

    // MARK: SC3 — the suppressed / no-bleeding-for-months keystone fixture.

    /// Months of `suppressed == true`, `flow == nil` days ending at `today` (offset 0).
    ///
    /// Every day carries SOME log (a logged symptom + stress) so the days exist in the stream, but
    /// NO bleeding is ever logged and `suppressed` is always true. `TrendsEngine.trends` over this MUST
    /// emit no bleeding-frequency Insight and no `.cyclePhase` Insight (gate: `!suppressed && bleedingDayCount >= 1`).
    ///
    /// - Parameter monthsBack: how many ~30-day months of history to synthesize (default 4).
    static func suppressedNoBleedingFixture(monthsBack: Int = 4) -> [DaySnapshot] {
        let totalDays = monthsBack * 30
        return (0..<totalDays).map { i in
            snapshot(
                offset: -i,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 4)],
                stress: 5,
                suppressed: true
            )
        }
    }

    // MARK: A regular symptom fixture clearing the threshold, with a recent-vs-prior delta.

    /// A symptom logged densely enough to clear the threshold in 7/30/90 windows, with a HIGHER recent
    /// severity than the immediately-prior window so `direction == .up` is testable.
    ///
    /// Recent 7-day window (offsets 0…-6): severity 6. Prior 7-day window (offsets -7…-13): severity 2.
    /// Earlier days (-14…-89): severity 3 to populate last30/last90/allTime.
    static func risingPelvicPainFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0...6 {   // recent 7-day window — high severity
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 6)]))
        }
        for i in 7...13 {  // immediately-prior 7-day window — low severity
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)]))
        }
        for i in 14...89 { // earlier history — mid severity (populates last30/last90/allTime)
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]))
        }
        return days
    }

    // MARK: Phase-12 flare fixtures (INST-06 — the honesty/absence contract for FlareEngine).

    /// A RISING-WITH-EVIDENCE flare fixture: ≥21 consecutive logged days of a dominant symptom
    /// (`pelvicPain`) whose RECENT days carry a HIGHER severity than the prior days — a clear rising
    /// severity spine over a substantial personal history (clears the `minSample(.flare) == 21` floor).
    /// Extends the `risingPelvicPainFixture` shape to ≥21 RECENT days so it is past the 21 floor.
    ///
    /// 30 consecutive days, offsets 0…-29: the recent 10 days (0…-9) at severity 7 (the rising spine),
    /// the prior 20 days (-10…-29) at severity 3 (the calmer baseline). A `FlareEngine` composing a recent
    /// rising-severity trend over ≥21 days of evidence SHOULD surface exactly ONE bounded (≤ .medium) flare
    /// warning. Deterministic; absence elsewhere is honest.
    static func risingFlareFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0...9 {    // recent rising spine — high severity (≥ 21-day floor is cleared by the full span)
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)]))
        }
        for i in 10...29 {  // prior calmer baseline — low severity (so the recent rise is real, not flat)
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]))
        }
        return days
    }

    /// A FLAT / NO-RISE flare fixture: ≥21 consecutive logged days of a dominant symptom at a STEADY
    /// severity with NO recent rise. Substantial history (clears the 21-day floor) but no rising spine, so a
    /// `FlareEngine` MUST yield ZERO flare warning (absence is the honest answer — never fabricate a warning
    /// from a flat history). 30 days, offsets 0…-29, ALL at severity 4.
    static func flatNoRiseFixture() -> [DaySnapshot] {
        (0...29).map { snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 4)]) }
    }

    /// An UNDER-EVIDENCE rising flare fixture: a recent rise IS present, but FEWER than 21 logged days of
    /// history — below the `minSample(.flare) == 21` floor. A `FlareEngine` MUST therefore yield EITHER an
    /// empty result OR a single honest `isInsufficiencyNotice` card (the A3 cusp case) — NEVER a non-notice
    /// flare warning (insufficient evidence is not a warning). 14 days, offsets 0…-13: the recent 5 days
    /// (0…-4) at severity 7, the prior 9 days (-5…-13) at severity 3 — the SAME rising shape as
    /// `risingFlareFixture` but truncated below the evidence floor.
    static func risingButUnderEvidenceFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0...4 {    // recent rising spine — high severity
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)]))
        }
        for i in 5...13 {   // prior calmer baseline — low severity (total 14 days < 21 floor)
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]))
        }
        return days
    }

    // MARK: A sub-threshold fixture (< minLoggedDays) for the not-enough-data case.

    /// Exactly TWO logged days of a symptom — below the `minLoggedDays` (3) threshold in every window.
    static func subThresholdFixture() -> [DaySnapshot] {
        [
            snapshot(offset: 0, symptoms: [SymptomPoint(type: .fatigue, severity: 5)]),
            snapshot(offset: -2, symptoms: [SymptomPoint(type: .fatigue, severity: 5)]),
        ]
    }

    // MARK: A logged-0-vs-unlogged-nil pair for the honesty mean test (absence ≠ 0).

    /// Three days each logging stress 0 → mean stress 0.
    static func loggedZeroStressFixture() -> [DaySnapshot] {
        (0...2).map { snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)], stress: 0) }
    }

    /// Three days logging stress 4, plus three days that NEVER log stress (nil) but DO log a symptom so
    /// the days exist. The nil days must NOT pull the stress mean toward 0 (excluded from the denominator).
    static func unloggedStressFixture() -> [DaySnapshot] {
        var days = (0...2).map { snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)], stress: 4) }
        days += (3...5).map { snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)], stress: nil) }
        return days
    }

    /// A fixture with one in-window bleeding day and NO suppression — the bleeding trend SHOULD emit.
    static func bleedingFixture() -> [DaySnapshot] {
        [
            snapshot(offset: 0, flow: .medium),
            snapshot(offset: -1, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]),
            snapshot(offset: -2, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]),
        ]
    }

    // MARK: Phase-6 cycle fixtures (INST-02 — estimated phase mapping + honesty gates).

    /// A REGULAR cycle: 4 period runs at tight, equal start-to-start gaps (~28 days, spread 0) so
    /// `phaseConfidence` resolves `.medium`. `today` is injected at offset 0 (the last period start);
    /// the current cycle's estimated phase windows lie in the FUTURE (offsets +1…+27) relative to it.
    ///
    /// Starts at offsets -84, -56, -28, 0 (gaps 28/28/28 → spread 0). The current run bleeds on
    /// offsets 0,1,2 (menstrual). Per-phase symptom logs are placed on the estimated future windows
    /// (band = max(2, 0/2) = 2, M = 28, ovCenter = +14):
    ///   • luteal  (offsets +17…+27): pelvicPain logged on several days → a luteal association emits.
    ///   • follicular (offsets +3…+11): fatigue logged → a follicular association emits.
    static func regularCycleFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        // Four regular period runs (the current run is offsets 0,1,2).
        for start in [-84, -56, -28, 0] {
            for d in 0...2 { days.append(snapshot(offset: start + d, flow: .medium)) }
        }
        // Luteal-window symptom logs (offsets +17…+21): pelvic pain co-occurrence.
        for off in 17...21 {
            days.append(snapshot(offset: off, symptoms: [SymptomPoint(type: .pelvicPain, severity: 5)]))
        }
        // Follicular-window symptom logs (offsets +4…+7): fatigue co-occurrence.
        for off in 4...7 {
            days.append(snapshot(offset: off, symptoms: [SymptomPoint(type: .fatigue, severity: 4)]))
        }
        return days
    }

    /// An IRREGULAR cycle: starts at offsets 0, -20, -65 → gaps 20, 45 → spread 25 > 9 (Pitfall 3).
    /// MUST yield ZERO `.cyclePhase` insights (the irregular gate, D-03). Symptom logs are present so
    /// the only reason for emptiness is the spread gate, not absent data.
    static func irregularCycleFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for start in [0, -20, -65] {
            for d in 0...1 { days.append(snapshot(offset: start - d, flow: .medium)) }
        }
        // Symptom logs across the span — present, but must still emit nothing (spread > 9).
        for off in stride(from: -1, through: -64, by: 7) {
            days.append(snapshot(offset: off, symptoms: [SymptomPoint(type: .pelvicPain, severity: 5)]))
        }
        return days
    }

    /// An UNDER-SAMPLED cycle: a SINGLE period run (only one start → fewer than 2 start-to-start gaps).
    /// MUST yield ZERO `.cyclePhase` insights (no phantom phase from one bleed).
    static func underSampledCycleFixture() -> [DaySnapshot] {
        var days = (0...2).map { snapshot(offset: -$0, flow: .medium) }
        days += (3...9).map { snapshot(offset: -$0, symptoms: [SymptomPoint(type: .pelvicPain, severity: 5)]) }
        return days
    }

    // MARK: Phase-7 correlation fixtures (INST-03 — surfaced/withheld/suppressed/deterministic).

    /// The day offset of entry `i` in a 40-day fixture whose two halves (0..<20 and 20..<40) take turns: one
    /// day with the factor, one without. Twenty days in a row with the factor followed by twenty without
    /// would be ONE change over time, which the engine no longer takes for a finding (issue #27).
    static func inTurns(_ i: Int) -> Int { i < 20 ? -2 * i : -(2 * (i - 20) + 1) }

    /// A STRONG, well-sampled severity association: ~40 days. On ~20 dairy days `pelvicPain` severity is
    /// ~7; on ~20 non-dairy (but logged) days `pelvicPain` severity is ~2 → a large Cliff's δ over n=40 →
    /// ONE `.correlation` should surface at `.medium`/`.high`, `sampleSize ≥ 20`, signalKey
    /// `correlation.food.dairy.symptom.pelvicPain`, with non-causal copy. Dairy days log a food tag so the
    /// non-dairy days are honestly `.absent` for `food.dairy` (a day-with-any-log, A7), not unobserved.
    static func strongAssociationFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<20 {   // dairy days, high pelvic-pain severity
            days.append(snapshot(
                offset: inTurns(i),
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)],
                foodTags: [.dairy]
            ))
        }
        for i in 20..<40 {  // non-dairy days (a DIFFERENT food logged so the day exists), low severity
            days.append(snapshot(
                offset: inTurns(i),
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)],
                foodTags: [.caffeine]
            ))
        }
        return days
    }

    /// Phase-11 (INST-05): a STRONG, well-sampled BENEFICIAL association — the factor's PRESENT group has
    /// LOWER symptom severity (meanDiff < 0), the mirror image of `strongAssociationFixture` (which is the
    /// AGGRAVATING case: dairy PRESENT → HIGHER pelvic-pain severity). ~40 days: on ~20 days an ACTIVITY is
    /// logged (`activityType: .walking`) WITH pelvicPain severity ~2; on ~20 other logged days NO activity
    /// (a different food log so the day exists) WITH pelvicPain severity ~7. The chosen factor is
    /// `Factor.activityPresent` — `state(of:)` cleanly splits present (activity logged) vs absent
    /// (day-with-any-log, no activity), yielding a large |δ| BENEFICIAL finding (present-group severity is
    /// LOWER → meanDiff < 0 → `RecommendationDirection.beneficial`). Deterministic; absence is honest
    /// `.absent` (a day with SOME log), never `.unobserved` (A7). Flipping this fixture's effect vs
    /// `strongAssociationFixture` MUST flip the recommendation template (Pitfall 1).
    static func beneficialAssociationFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<20 {   // ACTIVITY days, LOW pelvic-pain severity → beneficial (present-group fares better)
            days.append(snapshot(
                offset: inTurns(i),
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)],
                activityType: .walking,
                activityMinutes: 30
            ))
        }
        for i in 20..<40 {  // NO-activity days (a food logged so the day exists / is honestly absent), HIGH severity
            days.append(snapshot(
                offset: inTurns(i),
                symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)],
                foodTags: [.caffeine]
            ))
        }
        return days
    }

    /// An UNDER-SAMPLED association: the SAME strong shape but only 9 paired days total (< minSample) →
    /// ZERO correlations. 5 dairy + 4 non-dairy days = 9 paired days, dropped by the sample floor.
    static func underSampledAssociationFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<5 {
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)], foodTags: [.dairy]))
        }
        for i in 5..<9 {
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 2)], foodTags: [.caffeine]))
        }
        return days
    }

    /// A SPURIOUS association: ~30 days where dairy and `pelvicPain` severity are assigned INDEPENDENTLY —
    /// dairy on EVEN offsets, a high-vs-low severity keyed off a DIFFERENT period (offset % 3) → near-zero
    /// Cliff's δ → fails the medium-effect floor → ZERO correlations. Deterministic (no RNG).
    static func spuriousAssociationFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<30 {
            let hasDairy = (i % 2 == 0)                 // dairy on even offsets
            let severity = (i % 3 == 0) ? 6 : 3         // severity keyed off an INDEPENDENT period
            days.append(snapshot(
                offset: -i,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)],
                foodTags: hasDairy ? [.dairy] : [.caffeine]
            ))
        }
        return days
    }

    /// A MULTIPLE-COMPARISON FLOOD: ~60 days where every factor and symptom is present at a deterministic
    /// ~50% rate, each driven by an INDEPENDENT per-(signal, day) hash so no two signals are correlated by
    /// construction (small modular toggles like `i%2` vs `i%3` are NOT independent — they overlap on a
    /// fixed lattice and manufacture spurious associations). This yields ≥100 tested pairs of pure noise →
    /// BH-FDR (q=0.10) MUST crush ALL of them → ZERO correlations surfaced (the load-bearing test). Fully
    /// deterministic (a fixed splitmix-style integer hash, NO RNG) so the output stays `Equatable`-stable.
    static func multipleComparisonFloodFixture() -> [DaySnapshot] {
        // A deterministic, well-mixed bit for signal `salt` on day `i` — ~50% on, independent across salts.
        func bit(_ salt: UInt64, _ i: Int) -> Bool {
            var x = UInt64(bitPattern: Int64(i)) &+ salt &* 0x9E37_79B9_7F4A_7C15
            x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
            x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
            x = x ^ (x >> 31)
            return (x & 1) == 1
        }

        return (0..<60).map { i in
            var foods: [FoodTag] = []
            if bit(1, i) { foods.append(.dairy) }
            if bit(2, i) { foods.append(.glutenWheat) }
            if bit(3, i) { foods.append(.caffeine) }
            if foods.isEmpty { foods = [.largeMeal] }   // keep the day a logged food day (honest absent)

            var symptoms: [SymptomPoint] = []
            if bit(11, i) { symptoms.append(SymptomPoint(type: .pelvicPain, severity: bit(21, i) ? 5 : 2)) }
            if bit(12, i) { symptoms.append(SymptomPoint(type: .fatigue, severity: bit(22, i) ? 5 : 2)) }
            if bit(13, i) { symptoms.append(SymptomPoint(type: .headache, severity: bit(23, i) ? 5 : 2)) }
            if symptoms.isEmpty { symptoms = [SymptomPoint(type: .other, severity: 1)] }

            return snapshot(
                offset: -i,
                symptoms: symptoms,
                foodTags: foods,
                sleepQuality: bit(31, i) ? .poor : .good,
                tookPRN: bit(32, i),
                stress: bit(33, i) ? 8 : 3,
                mood: bit(34, i) ? 1 : 4
            )
        }
    }

    /// A SUPPRESSED user with a real non-cyclic co-occurrence: the `suppressedNoBleedingFixture` days, but
    /// extended so ~half log dairy + high pelvic-pain severity and ~half log a different food + low
    /// severity. Because every day is `suppressed`, `CyclePhaseMapper` yields NO windows → NO
    /// `factor.cyclePhase.*` pair is ever tested (D-04 by construction). Non-phase correlations (dairy ↔
    /// pelvic pain) MAY still surface — suppression only kills the cycle-phase factor.
    static func suppressedUserCorrelationFixture(monthsBack: Int = 2) -> [DaySnapshot] {
        let totalDays = monthsBack * 30
        return (0..<totalDays).map { i in
            let hasDairy = (i % 2 == 0)
            let severity = hasDairy ? 7 : 2
            return snapshot(
                offset: -i,
                symptoms: [SymptomPoint(type: .pelvicPain, severity: severity)],
                foodTags: hasDairy ? [.dairy] : [.caffeine],
                suppressed: true
            )
        }
    }

    /// Phase 11 (WR-01): TWO different factors both correlating with the SAME `bleeding` presence target,
    /// so the per-target collapse (`dominantPerSymptom`) MUST fold them into ONE bleeding recommendation —
    /// the bug being that a fixed `suffix(2)` grouping key pulled the trailing FACTOR fragment into the key
    /// (`dairy.bleeding` vs `poor.bleeding`) and kept them as two separate groups. ~40 days: on ~20 days
    /// BOTH dairy is logged AND sleep is poor AND bleeding is logged (`flow != nil`); on ~20 other logged
    /// days NEITHER (a different food, good sleep, no flow). Both `food.dairy` and `sleep.poor` therefore
    /// have a large positive risk-difference vs the SAME `bleeding` target (an AGGRAVATING presence finding:
    /// bleeding logged MORE often on factor-present days). After the fix, the two findings share the key
    /// `bleeding` and collapse to a SINGLE recommendation. Deterministic; absence is honest `.absent`
    /// (a day with SOME log), never `.unobserved` (A7).
    static func twoFactorsSameBleedingTargetFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for i in 0..<20 {   // dairy + poor sleep + bleeding present
            days.append(snapshot(
                offset: inTurns(i),
                flow: .medium,
                foodTags: [.dairy],
                sleepQuality: .poor
            ))
        }
        for i in 20..<40 {  // a different food + good sleep + NO bleeding (day still logged → honest absent)
            days.append(snapshot(
                offset: inTurns(i),
                foodTags: [.caffeine],
                sleepQuality: .good
            ))
        }
        return days
    }

    /// WR-05: a SHORT but REGULAR cycle whose estimated phase windows OVERLAP. Starts at offsets
    /// -48, -32, -16, 0 → gaps 16/16/16 (spread 0, count 3 → `phaseConfidence == .medium`, so it clears
    /// the confidence/regularity gates). With median 16 and a 5-day current bleed (offsets 0…4): band = 2,
    /// nextStart = +16, ovCenter = +2, ovLower = 0, ovUpper = +4 — so the menstrual window [0…4] and the
    /// ovulatory window [0…4] OVERLAP. The mapper MUST treat this as too short to phase-map honestly and
    /// yield ZERO `.cyclePhase` insights (overlap days must NOT be attributed by array order). Symptom logs
    /// are placed inside the (overlapping) windows so the ONLY reason for emptiness is the overlap guard.
    static func shortOverlappingCycleFixture() -> [DaySnapshot] {
        var days: [DaySnapshot] = []
        for start in [-48, -32, -16, 0] {
            for d in 0...4 { days.append(snapshot(offset: start + d, flow: .medium)) }
        }
        // Symptom logs in the overlap region (offsets 0…4) — present, but must still emit nothing.
        for off in 0...4 {
            days.append(snapshot(offset: off, symptoms: [SymptomPoint(type: .pelvicPain, severity: 5)]))
        }
        return days
    }

    // MARK: Phase-12 WR-03 — cycle-phase proximity must count logged-SEVERITY days, not bare presence.

    /// A flare fixture exercising Signal C (cycle-phase proximity) where the dominant rising symptom's
    /// HISTORICAL higher-symptom-phase days can be toggled between logged-WITH-severity and
    /// logged-present-WITHOUT-severity. WR-03 makes proximity count only logged-SEVERITY days (the SAME
    /// basis as the rising spine + the 21-day evidence floor), so a phase whose extra symptom days are
    /// severity-NIL must NOT be counted as "more active" than one whose days carry severity. This fixture
    /// lets a test pin that: the severity-nil variant can NEVER yield a HIGHER confidence than the
    /// severity-logged variant.
    ///
    /// Construction:
    ///   • A regular bleeding cadence (4 period starts, gap 28 → spread 0 → phaseConfidence resolves) so
    ///     `CyclePhaseMapper.phaseWindows` produces non-overlapping windows projected forward from the last
    ///     start (offset 0).
    ///   • A rising-severity `pelvicPain` spine over the most recent days (≥21 logged-severity days), so a
    ///     warning surfaces and the dominant symptom is `pelvicPain`.
    ///   • Extra historical `pelvicPain` days placed in the projected windows; their `severity` is the
    ///     toggled parameter. When severity is nil, WR-03 must not count them toward the higher-symptom
    ///     phase.
    ///
    /// - Parameter extraHigherPhaseDays: when `true`, adds extra historical `pelvicPain` days in the
    ///   projected phase windows logged present-WITHOUT-severity (`severity: nil`). WR-03 makes proximity
    ///   count only logged-SEVERITY days, so these severity-nil days must be INVISIBLE to Signal C — the
    ///   engine output must be byte-identical whether or not they are present.
    static func flareProximityFixture(extraHigherPhaseDays: Bool) -> [DaySnapshot] {
        var days: [DaySnapshot] = []

        // Regular period runs (gap 28, spread 0) so the phase windows resolve. Last start at offset 0.
        for start in [-84, -56, -28, 0] {
            for d in 0...2 { days.append(snapshot(offset: start + d, flow: .medium)) }
        }

        // Rising-severity pelvicPain spine over a substantial recent history (≥21 logged-severity days):
        // recent days high, prior days lower → direction == .up and the dominant symptom is pelvicPain.
        for i in 0...11 {   // recent rising spine — high severity
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 7)]))
        }
        for i in 12...35 {  // prior calmer baseline — lower severity (so the recent rise is real)
            days.append(snapshot(offset: -i, symptoms: [SymptomPoint(type: .pelvicPain, severity: 3)]))
        }

        // Extra historical pelvicPain days in the projected future windows (offsets +5…+25), logged
        // present-WITHOUT-severity. Under WR-03 these are NOT counted toward the higher-symptom phase, so
        // the engine output must be identical to the fixture WITHOUT them. (If proximity counted bare
        // presence — the pre-WR-03 behavior — these days WOULD shift the per-phase argmax and could change
        // the confidence, which is exactly the over-permissiveness WR-03 removes.)
        if extraHigherPhaseDays {
            for off in stride(from: 5, through: 25, by: 1) {
                days.append(snapshot(offset: off, symptoms: [SymptomPoint(type: .pelvicPain, severity: nil)]))
            }
        }

        return days
    }
}
