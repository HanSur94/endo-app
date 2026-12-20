// EndoInsights — the .correlation producer (Phase 7, Plan 02, INST-03 / D-04..D-18 / SC1 / V7).
//
// THE MVP vertical slice that turns the proven Plan-01 math (`CorrelationStats`) into HONEST findings.
// Foundation ONLY — NO SwiftData/SwiftUI/UIKit (SC1; BoundaryLint is the proof). Pure: an INJECTED
// `today` + `calendar`, NO `Date.now`/`Date()`/`UUID()`/RNG/`print` (V7/D-16). Mirrors `CyclePhaseMapper`
// exactly: an `enum` namespace, one `static func insights(from:asOf:calendar:)` entry, `Equatable`
// `[Insight]` output — same snapshots + same injected `today` → an equal `[Insight]`.
//
// THE DELIVERABLE IS THE SUPPRESSION (D-18). The engine emits a `.correlation` Insight ONLY for the
// top-5 survivors that clear the three-AND hard gate (n ≥ minSample & each group ≥ 3, |δ|/|RD| ≥ the
// medium floor, AND passes BH-FDR q=0.10 over ALL tested pairs). An under-sampled / spurious /
// multiple-comparison-flood pair never clears the gate → it is NOT emitted (zero false positives). The
// cycle-phase factor derives ONLY from `CyclePhaseMapper.phaseWindows`, so a suppressed/irregular stream
// yields no phase windows → no `factor.cyclePhase.*` pair is ever tested (D-04 by construction).
//
// SINGLE SOURCE OF TRUTH: the per-pair sample floor reads `HonestyGate.minSample(for: .correlation)` —
// no second magic number. The gate (Plan 03) re-enforces it as a superset backstop. This engine does
// NOT touch `HonestyGate`/`InsightsEngine`.
import Foundation

enum CorrelationEngine {

    // MARK: - Tuning constants (named — no buried literals; 07-RESEARCH A4/A6/§6).

    /// Benjamini–Hochberg false-discovery-rate target, over the FULL candidate set (D-06, A4).
    static let fdrQ = 0.10
    /// The top-N strongest gate-eligible survivors emitted (D-10, A6) — caps the flood at the source.
    static let topN = 5

    // Cliff's-δ effect-magnitude floors (severity arm) — the locked Romano bands (07-RESEARCH §2A).
    private static let severityMediumFloor = 0.33
    private static let severityLargeFloor = 0.474
    // Risk-difference effect-magnitude floors (presence arm) — the locked RD bands (07-RESEARCH §2B).
    private static let presenceMediumFloor = 0.20
    private static let presenceLargeFloor = 0.35

    // MARK: - The single public entry point (mirrors CyclePhaseMapper.insights signature EXACTLY).

    /// - Parameters:
    ///   - snapshots: the per-day value snapshots (order-independent).
    ///   - today: injected reference date (never read from the clock inside) → deterministic.
    ///   - calendar: injected calendar for day-bucketing (defaults to `.current`).
    static func insights(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current
    ) -> [Insight] {
        // Phase 11 (D-01 "compose, never re-derive"): `insights(...)` and `scoredCandidates(...)` share
        // ONE private survivor pipeline (`pipeline`, via `analyze`). This entry maps the survivors to the public
        // `.correlation` `[Insight]` via `makeInsight()`; `scoredCandidates(...)` maps the SAME survivors
        // to typed `[CorrelationFinding]`. A finding exists iff the correlation insight exists, with
        // identical signalKey/confidence/pairedDays — the math runs once.
        analyze(from: rawSnapshots, asOf: today, calendar: calendar).insights
    }

    /// ONE run of the correlation pipeline, in both shapes its consumers need (GitHub issue #29).
    /// `InsightsEngine` calls this once per recompute and hands `findings` to `RecommendationsEngine`
    /// and `FlareEngine`, so the pair statistics are no longer computed three times.
    struct Analysis: Equatable {
        /// The `.correlation` insights: the gated findings, then the early patterns (issue #25).
        let insights: [Insight]
        /// The gated findings as typed values, same order. Early patterns are NOT in here: they are
        /// never re-framed as a recommendation and never count as an active factor for the flare card.
        let findings: [CorrelationFinding]

        static let empty = Analysis(insights: [], findings: [])
    }

    static func analyze(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current
    ) -> Analysis {
        let result = pipeline(from: rawSnapshots, asOf: today, calendar: calendar)
        // Issue #25: after the gated findings, the few EARLY patterns — pairs that are not there yet but
        // clear a looser, stated bar. Worded as early, at the lowest confidence.
        return Analysis(
            insights: result.survivors.map { $0.makeInsight() } + result.emerging.map { $0.makeEmergingInsight() },
            findings: result.survivors.map { $0.makeFinding() })
    }

    // MARK: - Early patterns (GitHub issue #25)

    /// False-discovery rate for an EARLY pattern: about one in four of them is expected to be chance.
    /// The gated findings keep `fdrQ` (one in ten).
    static let emergingQ = 0.25
    /// At most this many early patterns are shown.
    static let emergingTopN = 2
    /// With this many observed days a pattern is no longer "early": it either cleared the gate or it did not.
    static let emergingMaxDays = 60
    /// The observed days the early card names as "a firmer picture".
    static let firmerPictureDays = 30

    /// PACKAGE-INTERNAL (NOT public) typed accessor for `RecommendationsEngine` (Phase 11, INST-05, D-01;
    /// RESEARCH Pattern 2 Option A). Returns EXACTLY the same survivors `insights(...)` emits, in the SAME
    /// deterministic order, but as typed `CorrelationFinding`s carrying a `direction` recovered from the
    /// SIGNED effect (`meanDiff`/`riskRatio`) — NEVER by parsing the audited public `.correlation` copy
    /// (RESEARCH Anti-Patterns; the one real engineering decision, Pitfall 1). No public symbol is added,
    /// so the package boundary (BoundaryLintTests) stays Foundation-only with zero new egress.
    static func scoredCandidates(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current
    ) -> [CorrelationFinding] {
        analyze(from: rawSnapshots, asOf: today, calendar: calendar).findings
    }

    /// Steps 0–6 once, for both outputs: the gated `survivors` and the `emerging` early patterns.
    private static func pipeline(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar
    ) -> (survivors: [ScoredCandidate], emerging: [Candidate]) {
        // (0) DEFEND THE PACKAGE BOUNDARY (CR-01/WR-04): the `DaySnapshot` header documents "one per
        //     calendar day," but nothing upstream enforces it. A caller that supplies two snapshots with
        //     the same `day` (un-normalized dates, a repository mapping bug, a fixture) must NOT crash the
        //     public insights pipeline — that contradicts the package's honesty/robustness posture.
        //     Collapse to ONE snapshot per `day` deterministically: keep the LAST by input order
        //     (matches `cyclePhaseLabels`' last-write-wins idiom so both maps agree on duplicates), then
        //     sort by day so the whole engine — including the severity/presence loops that iterate
        //     `snapshots` directly — sees a clean, de-duplicated, ordered stream.
        let snapshots = Dictionary(rawSnapshots.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            .values
            .sorted { $0.day < $1.day }

        // (1) Label every day with its estimated CyclePhase via CyclePhaseMapper (reused VERBATIM, D-04/D-17).
        //     A suppressed/irregular/under-sampled stream → [] windows → every label is nil → no phase
        //     factor is ever present → no cyclePhase pair is tested (D-04 by construction, no extra code).
        let phaseByDay = cyclePhaseLabels(snapshots, asOf: today, calendar: calendar)

        // (2) Enumerate the bounded (factor × symptomTarget) pairs (D-09), build a candidate per pair that
        //     clears the sample floor + per-group minimum. Defer FDR + confidence (need ALL p-values first).
        let factors = enumerateFactors(snapshots, phaseByDay: phaseByDay, calendar: calendar)
        var candidates: [Candidate] = []
        // Issue #29: the per-day target values are read from the snapshots ONCE, into arrays that run
        // parallel to `snapshots`; every pair then reads plain arrays instead of filtering each day's
        // symptom list again.
        let table = DayTable(snapshots)

        for factor in factors {
            // The per-day observed state for this factor (nil = unobserved → excluded from both groups).
            // `snapshots` is already de-duplicated to one entry per `day` (step 0), so no collision can
            // occur here; use `uniquingKeysWith:` (last-wins) rather than `uniqueKeysWithValues:` so the
            // construction is duplicate-TOLERANT by idiom — both engine maps now agree (WR-04), and the
            // duplicate-day trap can never reappear if a future edit touches only one path.
            let states: [FactorState] = snapshots.map { snap in
                Factor.state(of: factor, on: snap, phase: phaseByDay[snap.day] ?? nil)
            }

            // Severity arm + presence arm, per symptom; bleeding presence arm (OQ3). Sorted for determinism.
            // Excluded pairs are skipped BEFORE they become candidates, so they neither surface nor
            // count toward the number of tests the FDR step corrects for.
            for symptom in SymptomType.allCases where !isExcludedPair(factor, symptom: symptom) {
                if let c = severityCandidate(factor: factor, symptom: symptom, table: table, states: states) {
                    candidates.append(c)
                }
                if let c = presenceCandidate(factor: factor, target: .symptom(symptom), table: table, states: states) {
                    candidates.append(c)
                }
            }
            if !isExcludedPair(factor, symptom: nil),
               let c = presenceCandidate(factor: factor, target: .bleeding, table: table, states: states) {
                candidates.append(c)
            }
        }

        guard !candidates.isEmpty else { return ([], []) }

        // (3) Collect ALL K p-values and run BH-FDR ONCE over the full candidate set (NEVER per-pair).
        let pValues = candidates.map(\.pValue)
        let passingIndices = CorrelationStats.benjaminiHochbergPasses(pValues, q: fdrQ)

        // (4) Map each candidate to its InsightConfidence via the three-AND gate (effect floor, n, FDR).
        var scored: [ScoredCandidate] = []
        for (idx, candidate) in candidates.enumerated() {
            let confidence = CorrelationStats.confidence(
                effectMag: candidate.effectMagnitude,
                n: candidate.pairedDays,
                minN: HonestyGate.minSample(for: .correlation),   // SSOT: the ONE correlation floor (WR-01).
                mediumFloor: candidate.mediumFloor,
                largeFloor: candidate.largeFloor,
                passedFDR: passingIndices.contains(idx)
            )
            scored.append(ScoredCandidate(candidate: candidate, confidence: confidence))
        }

        // (5) Deterministic order: confidence desc, effectMag desc, pairedDays desc, signalKey asc.
        scored.sort { a, b in
            if a.confidence != b.confidence { return a.confidence > b.confidence }
            if a.candidate.effectMagnitude != b.candidate.effectMagnitude {
                return a.candidate.effectMagnitude > b.candidate.effectMagnitude
            }
            if a.candidate.pairedDays != b.candidate.pairedDays {
                return a.candidate.pairedDays > b.candidate.pairedDays
            }
            return a.candidate.signalKey < b.candidate.signalKey
        }

        // (6) Emit ONLY the top-5 surviving candidates whose confidence >= .low. Below-gate (`.none`) pairs
        //     are NOT emitted at all — so "the engine surfaces zero false positives" is direct and the
        //     top-N cap is over gate-ELIGIBLE survivors only (a withheld `.none` never occupies a slot).
        let survivors = Array(scored.filter { $0.confidence >= .low }.prefix(topN))

        // (7) Early patterns (issue #25): pairs the gate withheld that still have a medium effect and
        //     clear the looser `emergingQ` over the SAME family of tests, while the data is young. A pair
        //     already shown as a finding (by either arm) is not repeated as an early pattern.
        let emergingPasses = CorrelationStats.benjaminiHochbergPasses(pValues, q: emergingQ)
        var namedPairs = Set(survivors.map { $0.candidate.pairName })
        var emerging: [Candidate] = []
        let eligible = candidates.enumerated()
            .filter { idx, c in
                emergingPasses.contains(idx) && !passingIndices.contains(idx)
                    && c.effectMagnitude >= c.mediumFloor && c.pairedDays < emergingMaxDays
            }
            .map(\.element)
            .sorted { a, b in
                if a.pValue != b.pValue { return a.pValue < b.pValue }
                if a.effectMagnitude != b.effectMagnitude { return a.effectMagnitude > b.effectMagnitude }
                return a.signalKey < b.signalKey
            }
        for candidate in eligible where emerging.count < emergingTopN {
            if namedPairs.insert(candidate.pairName).inserted { emerging.append(candidate) }
        }
        return (survivors, emerging)
    }

    // MARK: - (1) Cycle-phase labelling — reuse CyclePhaseMapper's windows VERBATIM (D-04/D-17).

    /// Per-day estimated `CyclePhase?` label from the shared `CyclePhaseMapper.cycleModel`, which covers
    /// every recorded cycle, not only the current one.
    /// Suppressed/irregular/under-sampled → `[]` windows → every label is `nil` → no phase factor (D-04).
    private static func cyclePhaseLabels(
        _ snapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar
    ) -> [Date: CyclePhase?] {
        var labels: [Date: CyclePhase?] = [:]
        for snap in snapshots { labels[snap.day] = .some(nil) }   // default: outside any window

        // Suppressed / irregular / under-sampled → no model → every label stays nil (D-04).
        guard let windows = CyclePhaseMapper.cycleModel(from: snapshots, calendar: calendar)?.windows else {
            return labels
        }

        for snap in snapshots {
            labels[snap.day] = .some(CyclePhaseMapper.phase(for: snap.day, in: windows, calendar: calendar))
        }
        return labels
    }

    // MARK: - (2) Factor enumeration — the bounded factor set (D-09), in a deterministic order.

    /// The bounded factor families (07-RESEARCH §1). The cycle-phase family is included ONLY if at least
    /// one day carries a non-nil phase label (suppressed/irregular → none → no phase pairs tested, D-04).
    private static func enumerateFactors(
        _ snapshots: [DaySnapshot],
        phaseByDay: [Date: CyclePhase?],
        calendar: Calendar
    ) -> [Factor] {
        var factors: [Factor] = []
        factors += FoodTag.allCases.map { Factor.food($0) }
        factors.append(.activityPresent)
        factors += ActivityType.allCases.map { Factor.activity($0) }
        factors.append(.sleepPoor)
        factors.append(.stressHigh)
        factors.append(.moodLow)
        factors.append(.medicationTaken)
        factors.append(.prnTaken)

        // Cycle-phase factors only when SOME day has a phase label (D-04 by construction).
        let anyPhaseLabel = phaseByDay.values.contains { $0 != nil }
        if anyPhaseLabel {
            factors += CyclePhase.allCases.map { Factor.cyclePhase($0) }
        }

        // Deterministic key order (Pitfall 4) — sort the whole set by stable key before testing.
        return factors.sorted { $0.key < $1.key }
    }

    // MARK: - Pairs that are never tested.

    /// `true` for a (factor, target) pair whose association says nothing the user does not already know,
    /// or that reads backwards. `symptom == nil` is the bleeding target.
    ///   • medication / as-needed pain relief × anything: people take them BECAUSE of the symptom, so a
    ///     same-day co-occurrence would read as "pain is higher on days with pain relief".
    ///   • low mood (the factor) × low mood (the symptom): the same thing logged twice.
    ///   • any cycle phase × bleeding: the phases are derived from the bleeding days.
    ///   • menstrual phase × period pain: period pain is pain during the period by definition.
    static func isExcludedPair(_ factor: Factor, symptom: SymptomType?) -> Bool {
        switch factor {
        case .medicationTaken, .prnTaken:
            return true
        case .moodLow:
            return symptom == .lowMood
        case .cyclePhase(let phase):
            guard let symptom else { return true }
            return phase == .menstrual && symptom == .dysmenorrhea
        case .food, .activityPresent, .activity, .sleepPoor, .stressHigh:
            return false
        }
    }

    // MARK: - (3) Per-pair candidate construction (severity arm + presence arm).

    /// What a presence-arm factor is correlated against (D-09: each symptom, plus bleeding per OQ3).
    private enum PresenceTarget {
        case symptom(SymptomType)
        case bleeding

        var keyFragment: String {
            switch self {
            case .symptom(let t): return "symptom.\(t.rawValue)"
            case .bleeding:       return "bleeding"
            }
        }
    }

    /// Severity arm: Cliff's δ + mean-diff + Mann–Whitney p over the two groups of non-nil severities for
    /// `symptom`, split by the factor's observed state. nil severities are EXCLUDED (absence ≠ 0).
    private static func severityCandidate(
        factor: Factor,
        symptom: SymptomType,
        table: DayTable,
        states: [FactorState]
    ) -> Candidate? {
        guard let severities = table.severity[symptom] else { return nil }   // never logged with a severity
        var present: [Double] = []
        var absent: [Double] = []
        for index in states.indices {
            // ONE OBSERVATION PER DAY (WR-02): `DayTable` already reduced a day to its max recorded
            // severity for this symptom; nil severities are EXCLUDED (absence ≠ 0).
            guard let s = severities[index] else { continue }
            switch states[index] {
            case .present:    present.append(s)
            case .absent:     absent.append(s)
            case .unobserved: break
            }
        }
        let pairedDays = present.count + absent.count
        guard passesSampleFloor(pairedDays: pairedDays, present: present.count, absent: absent.count) else { return nil }
        // Issue #29: ONE rank-based pass gives both Cliff's δ and the Mann–Whitney p.
        guard let ranks = CorrelationStats.rankSummary(present: present, absent: absent),
              let meanDiff = CorrelationStats.meanDifference(present: present, absent: absent) else { return nil }
        let delta = ranks.cliffsDelta
        let p = CorrelationStats.mannWhitneyP(ranks)

        return Candidate(
            signalKey: "correlation.\(factor.key).symptom.\(symptom.rawValue)",
            factorLabel: factor.displayLabel,
            targetLabel: CyclePhaseMapper.displayName(symptom),
            arm: .severity(meanDiff: meanDiff),
            effectMagnitude: abs(delta),
            pairedDays: pairedDays,
            pValue: p,
            mediumFloor: severityMediumFloor,
            largeFloor: severityLargeFloor
        )
    }

    /// Presence arm: a 2×2 over paired/observed days → RD + RR + Fisher p. The target is "logged that day".
    private static func presenceCandidate(
        factor: Factor,
        target: PresenceTarget,
        table: DayTable,
        states: [FactorState]
    ) -> Candidate? {
        let logged: [Bool]
        switch target {
        case .symptom(let t):
            // A symptom that was never logged is still a tested pair (all-false column), exactly as
            // before: it stays in the family of tests the false-discovery step corrects for.
            logged = table.logged[t] ?? table.neverLogged
        case .bleeding:
            logged = table.bleeding
        }
        var a = 0, b = 0, c = 0, d = 0   // a: factor+ & target+, b: factor+ & target-, c: factor- & target+, d: factor- & target-
        for index in states.indices {
            switch (states[index], logged[index]) {
            case (.present, true):  a += 1
            case (.present, false): b += 1
            case (.absent, true):   c += 1
            case (.absent, false):  d += 1
            case (.unobserved, _):  break
            }
        }
        let pairedDays = a + b + c + d
        guard passesSampleFloor(pairedDays: pairedDays, present: a + b, absent: c + d) else { return nil }
        guard let rd = CorrelationStats.riskDifference(a: a, b: b, c: c, d: d) else { return nil }
        let rr = CorrelationStats.riskRatio(a: a, b: b, c: c, d: d)
        let p = CorrelationStats.fisherExactTwoTailed(a: a, b: b, c: c, d: d)

        let targetLabel: String
        switch target {
        case .symptom(let t): targetLabel = CyclePhaseMapper.displayName(t)
        case .bleeding:       targetLabel = loc("bleeding", de: "Blutungen")
        }

        return Candidate(
            signalKey: "correlation.\(factor.key).\(target.keyFragment)",
            factorLabel: factor.displayLabel,
            targetLabel: targetLabel,
            arm: .presence(riskRatio: rr),
            effectMagnitude: abs(rd),
            pairedDays: pairedDays,
            pValue: p,
            mediumFloor: presenceMediumFloor,
            largeFloor: presenceLargeFloor
        )
    }

    /// Pair-level floor (single source of truth) + per-group minimum. A pair that clears BOTH is tested;
    /// otherwise it is dropped BEFORE emitting (self-gating — it never reaches the FDR/confidence step).
    private static func passesSampleFloor(pairedDays: Int, present: Int, absent: Int) -> Bool {
        pairedDays >= HonestyGate.minSample(for: .correlation)
            && present >= Factor.perGroupMinimum
            && absent >= Factor.perGroupMinimum
    }

    // MARK: - Phase 11 direction recovery (INST-05, D-03; RESEARCH Pattern 2 "Direction semantics").

    /// PACKAGE-INTERNAL typed association direction for a surviving correlation candidate, recovered from
    /// the SIGNED effect (RESEARCH Pattern 2 Option A). `RecommendationsEngine` (Plan 02) re-frames this
    /// typed value into direction-aware discussion-prompt copy — it is NEVER inferred from the audited
    /// public correlation copy (the fragile-substring anti-pattern).
    enum RecommendationDirection: Equatable {
        /// The factor's present-group fares BETTER (lower symptom severity, or the symptom logged LESS often).
        case beneficial
        /// The factor's present-group fares WORSE (higher symptom severity, or the symptom logged MORE often).
        case aggravating
    }

    /// PACKAGE-INTERNAL typed survivor the recommendation engine consumes (RESEARCH Pattern 2 Option A).
    /// Carries the same identity/evidence fields the emitted `.correlation` Insight does, PLUS the typed
    /// `direction`. A `CorrelationFinding` exists iff the matching `.correlation` Insight exists (same
    /// shared pipeline), with identical `signalKey`/`confidence`/`pairedDays`.
    struct CorrelationFinding: Equatable {
        let signalKey: String
        let factorLabel: String
        let targetLabel: String
        let confidence: InsightConfidence
        let pairedDays: Int
        let effectMagnitude: Double
        let direction: RecommendationDirection
        /// `true` when the finding is about HOW OFTEN the target was logged (the presence arm), `false`
        /// when it is about how strong it was (the severity arm). The recommendation wording follows it
        /// (issue #24).
        var isPresence: Bool = false
    }

    // MARK: - Per-day target arrays (GitHub issue #29).

    /// The target side of every pair, read from the snapshots once. All arrays run parallel to the
    /// de-duplicated, day-sorted snapshot list.
    struct DayTable {
        /// The day's severity for a symptom (the max, when the day carries the symptom more than once),
        /// `nil` when it was not logged with a severity. Only symptoms with at least one severity have a column.
        let severity: [SymptomType: [Double?]]
        /// Whether the symptom was logged that day. Only symptoms logged at least once have a column.
        let logged: [SymptomType: [Bool]]
        /// Whether bleeding was logged that day.
        let bleeding: [Bool]
        /// An all-`false` column, for a symptom that was never logged.
        let neverLogged: [Bool]

        init(_ snapshots: [DaySnapshot]) {
            var severity: [SymptomType: [Double?]] = [:]
            var logged: [SymptomType: [Bool]] = [:]
            for (index, snap) in snapshots.enumerated() {
                for point in snap.symptoms {
                    if logged[point.type] == nil { logged[point.type] = Array(repeating: false, count: snapshots.count) }
                    logged[point.type]![index] = true
                    guard let s = point.severity else { continue }
                    if severity[point.type] == nil { severity[point.type] = Array(repeating: nil, count: snapshots.count) }
                    let value = Double(s)
                    severity[point.type]![index] = max(severity[point.type]![index] ?? value, value)
                }
            }
            self.severity = severity
            self.logged = logged
            self.bleeding = snapshots.map { $0.flow != nil }
            self.neverLogged = Array(repeating: false, count: snapshots.count)
        }
    }

    // MARK: - Candidate value types.

    /// Which arm produced a candidate (carries the human-readable effect for the copy).
    private enum Arm {
        case severity(meanDiff: Double)
        case presence(riskRatio: Double?)

        /// The typed association direction (RESEARCH Pattern 2 "Direction semantics"):
        /// - SEVERITY arm: `beneficial` when `meanDiff < 0` (the factor's present-group has LOWER symptom
        ///   severity), `aggravating` when `meanDiff > 0` (higher). A `0`/non-finite diff defaults to
        ///   `aggravating` (a surviving severity finding with a sign-less effect is the conservative read).
        /// - PRESENCE arm: `aggravating` when the risk-ratio implies the target is logged MORE often on
        ///   factor-present days (`riskRatio > 1`); `beneficial` when logged LESS often (`riskRatio < 1`).
        ///   A `nil`/non-finite risk ratio defaults to `aggravating` — the conservative reading, since a
        ///   presence finding that surfaced AT ALL is an elevated co-occurrence.
        var direction: RecommendationDirection {
            switch self {
            case .severity(let meanDiff):
                return (meanDiff.isFinite && meanDiff < 0) ? .beneficial : .aggravating
            case .presence(let riskRatio):
                guard let rr = riskRatio, rr.isFinite else { return .aggravating }
                return rr < 1 ? .beneficial : .aggravating
            }
        }
    }

    /// A tested pair that cleared the sample floor, awaiting FDR + confidence. `effectMagnitude` is |δ|
    /// (severity) or |RD| (presence); `pValue` feeds the single BH-FDR pass.
    private struct Candidate {
        let signalKey: String
        let factorLabel: String
        let targetLabel: String
        let arm: Arm
        let effectMagnitude: Double
        let pairedDays: Int
        let pValue: Double
        let mediumFloor: Double
        let largeFloor: Double

        /// The factor and target, whichever arm tested them.
        var pairName: String { "\(factorLabel)\u{1F}\(targetLabel)" }

        /// The EARLY-pattern card (issue #25): says what was seen, on how many days, that it may fade,
        /// and how many more days give a firmer picture. Lowest confidence; its own signal key, so
        /// dismissing the early card does not hide a later gated finding.
        func makeEmergingInsight() -> Insight {
            let headline: String
            switch arm {
            case .severity(let meanDiff):
                headline = (meanDiff.isFinite && meanDiff < 0)
                    ? loc("Early pattern: lower \(targetLabel.lowercased()) severity on days you logged \(factorLabel)",
                          de: "Frühes Muster: \(targetLabel) \u{2013} niedrigere Stärke an Tagen mit dem Eintrag \(quoted(factorLabel))")
                    : loc("Early pattern: higher \(targetLabel.lowercased()) severity on days you logged \(factorLabel)",
                          de: "Frühes Muster: \(targetLabel) \u{2013} höhere Stärke an Tagen mit dem Eintrag \(quoted(factorLabel))")
            case .presence:
                headline = arm.direction == .beneficial
                    ? loc("Early pattern: \(targetLabel.lowercased()) logged less often on days you logged \(factorLabel)",
                          de: "Frühes Muster: \(targetLabel) seltener eingetragen an Tagen mit dem Eintrag \(quoted(factorLabel))")
                    : loc("Early pattern: \(targetLabel.lowercased()) logged more often on days you logged \(factorLabel)",
                          de: "Frühes Muster: \(targetLabel) öfter eingetragen an Tagen mit dem Eintrag \(quoted(factorLabel))")
            }
            let remaining = CorrelationEngine.firmerPictureDays - pairedDays
            var detail = loc(
                "Based on \(pairedDays) observed days so far \u{2014} too few to be sure, and it may fade as you log more.",
                de: "Bisher \(pairedDays) beobachtete Tage \u{2013} zu wenige für ein sicheres Bild; das Muster kann sich mit weiteren Einträgen wieder auflösen.")
            if remaining > 0 {
                detail += remaining == 1
                    ? loc(" One more observed day gives a firmer picture.",
                          de: " Mit einem weiteren beobachteten Tag wird das Bild klarer.")
                    : loc(" About \(remaining) more observed days give a firmer picture.",
                          de: " Mit etwa \(remaining) weiteren beobachteten Tagen wird das Bild klarer.")
            }
            return Insight.derived(
                kind: .correlation,
                window: .allTime,
                signalKey: "emerging.\(signalKey)",
                headline: headline,
                detail: detail,
                confidence: .low,
                points: [],
                sampleSize: pairedDays
            )
        }
    }

    /// A candidate with its computed `InsightConfidence` (`.none` ⇒ withheld, never emitted).
    private struct ScoredCandidate {
        let candidate: Candidate
        let confidence: InsightConfidence

        /// Build the emitted `.correlation` Insight with hand-written NON-CAUSAL copy (D-12/Pitfall 3):
        /// ONLY "possibly associated with" / "tended to co-occur with" / "logged more often"; NEVER
        /// trigger/cause/will/because/linked to/worsen/improve/reduce (mirrors CyclePhaseMapper line 261).
        func makeInsight() -> Insight {
            let factorLabel = candidate.factorLabel
            let targetLabel = candidate.targetLabel
            let headline: String
            let detail: String

            switch candidate.arm {
            case .severity(let meanDiff):
                // The sentence follows the SIGN of the difference: the gate passes on the size of the
                // effect, so a finding can just as well be "lower on those days".
                let lower = meanDiff.isFinite && meanDiff < 0
                let points = abs(meanDiff).rounded()
                let amount: String
                if points >= 1 {
                    let pointWord = points == 1 ? "point" : "points"
                    let dePointWord = points == 1 ? "Punkt" : "Punkte"
                    amount = lower
                        ? loc("~\(Int(points)) \(pointWord) lower", de: "etwa \(Int(points)) \(dePointWord) niedriger")
                        : loc("~\(Int(points)) \(pointWord) higher", de: "etwa \(Int(points)) \(dePointWord) höher")
                } else {
                    // A consistent but small difference: never print "~0 points".
                    amount = lower
                        ? loc("slightly lower", de: "etwas niedriger")
                        : loc("slightly higher", de: "etwas höher")
                }
                headline = lower
                    ? loc(
                        "Lower \(targetLabel.lowercased()) severity possibly associated with logging \(factorLabel)",
                        de: "\(targetLabel): niedrigere Stärke \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))")
                    : loc(
                        "Higher \(targetLabel.lowercased()) severity possibly associated with logging \(factorLabel)",
                        de: "\(targetLabel): höhere Stärke \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))")
                detail = loc(
                    "On the days you logged \(factorLabel), \(targetLabel.lowercased()) severity averaged "
                        + "\(amount) than on other observed days — a descriptive co-occurrence only.",
                    de: "An Tagen mit dem Eintrag \(quoted(factorLabel)) lag die Stärke von \(targetLabel) im Schnitt "
                        + "\(amount) als an anderen beobachteten Tagen \u{2013} eine reine Beschreibung des gemeinsamen Auftretens.")

            case .presence(let riskRatio):
                headline = loc(
                    "\(targetLabel.capitalized) possibly associated with logging \(factorLabel)",
                    de: "\(targetLabel) \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))")
                if let rr = riskRatio, rr.isFinite, rr == 0 {
                    // Never logged on the factor days: say exactly that.
                    detail = loc(
                        "You did not log \(targetLabel.lowercased()) on any of the days you logged "
                            + "\(factorLabel), across \(candidate.pairedDays) observed days — a descriptive co-occurrence only.",
                        de: "An Tagen mit dem Eintrag \(quoted(factorLabel)) hast du \(targetLabel) an keinem Tag eingetragen, "
                            + "über \(candidate.pairedDays) beobachtete Tage hinweg \u{2013} eine reine Beschreibung des gemeinsamen Auftretens.")
                } else {
                    let liftPhrase: String
                    if let rr = riskRatio, rr.isFinite {
                        let times = (rr * 10).rounded() / 10
                        if times > 0 {
                            liftPhrase = loc("about \(formatLift(times))× as often", de: "etwa \(formatLift(times))-mal so oft")
                        } else {
                            liftPhrase = loc("far less often", de: "deutlich seltener")
                        }
                    } else {
                        // No finite ratio: it was not logged at all on the other observed days.
                        liftPhrase = loc("more often", de: "öfter")
                    }
                    detail = loc(
                        "You logged \(targetLabel.lowercased()) \(liftPhrase) on the days you logged "
                            + "\(factorLabel), across \(candidate.pairedDays) observed days — a descriptive co-occurrence only.",
                        de: "An Tagen mit dem Eintrag \(quoted(factorLabel)) hast du \(targetLabel) \(liftPhrase) eingetragen, "
                            + "über \(candidate.pairedDays) beobachtete Tage hinweg \u{2013} eine reine Beschreibung des gemeinsamen Auftretens.")
                }
            }

            return Insight.derived(
                kind: .correlation,
                window: .allTime,
                signalKey: candidate.signalKey,
                headline: headline,
                detail: detail,
                confidence: confidence,
                points: [],
                sampleSize: candidate.pairedDays
            )
        }

        /// Phase 11 (INST-05, D-01): map this survivor to the typed `CorrelationFinding` the recommendation
        /// engine consumes. The `direction` is recovered from the candidate's `arm` (the SIGNED effect),
        /// NOT from the emitted copy. Identity/evidence fields are the SAME values `makeInsight()` emits.
        func makeFinding() -> CorrelationEngine.CorrelationFinding {
            CorrelationEngine.CorrelationFinding(
                signalKey: candidate.signalKey,
                factorLabel: candidate.factorLabel,
                targetLabel: candidate.targetLabel,
                confidence: confidence,
                pairedDays: candidate.pairedDays,
                effectMagnitude: candidate.effectMagnitude,
                direction: candidate.arm.direction,
                isPresence: { if case .presence = candidate.arm { return true } else { return false } }()
            )
        }

        private func formatLift(_ value: Double) -> String {
            value == value.rounded() ? String(Int(value)) : locDecimal(value)
        }
    }
}
