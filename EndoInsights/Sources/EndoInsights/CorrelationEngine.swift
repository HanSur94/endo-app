// EndoInsights — the .correlation producer (Phase 7, Plan 02, INST-03 / D-04..D-18 / SC1 / V7).
//
// Turns the proven math (`CorrelationStats`) into HONEST findings. Foundation ONLY — NO
// SwiftData/SwiftUI/UIKit (SC1; BoundaryLint is the proof). Pure: an INJECTED `today` + `calendar`, NO
// `Date.now`/`Date()`/`UUID()`/RNG/`print` (V7/D-16). An `enum` namespace, `Equatable` `[Insight]`
// output — same snapshots + same injected `today` → an equal `[Insight]`.
//
// THE DELIVERABLE IS THE SUPPRESSION (D-18). The engine emits a `.correlation` Insight ONLY for the
// top-5 survivors that clear the three-AND hard gate (n ≥ minSample & each group ≥ 3, |δ|/|RD| ≥ the
// medium floor, AND passes BH-FDR q=0.10 over ALL tested pairs). An under-sampled / spurious /
// multiple-comparison-flood pair never clears the gate → it is NOT emitted (zero false positives).
//
// WHAT A PAIR IS (December 2026, GitHub issues #26, #27, #28, #29):
//   • a factor, a target (a symptom's severity, a symptom being logged, or bleeding), and a LAG: the
//     factor on the same day, the day before, or two days before (#26). All lags sit in the SAME
//     false-discovery family.
//   • a factor counts as absent only when its part of the log was used that day (#27, `Factor.state`).
//   • the comparison is made WITHIN the estimated cycle phase when a cycle model exists (#27), and
//     the p-value is exact for small samples (`CorrelationStats`).
//   • days are not independent: the p-value is corrected for day-to-day persistence of the two series,
//     and an association that does not hold among weekdays and among weekend days is dropped (#27,
//     `robustP`).
//   • at most ONE finding per factor and target is shown: not both arms, not several lags, and not
//     "activity" next to a specific activity (#27).
//   • a suppressed day has no phase label and is left out of the bleeding target (#28).
//   • the pipeline runs once per recompute (`analyze`), with one rank pass per pair (#29).
//
// SINGLE SOURCE OF TRUTH: the per-pair sample floor reads `HonestyGate.minSample(for: .correlation)` —
// no second magic number. The gate re-enforces it as a superset backstop.
import Foundation

enum CorrelationEngine {

    // MARK: - Tuning constants (named — no buried literals; 07-RESEARCH A4/A6/§6).

    /// Benjamini–Hochberg false-discovery-rate target, over the FULL candidate set (D-06, A4).
    static let fdrQ = 0.10
    /// The top-N strongest gate-eligible survivors emitted (D-10, A6) — caps the flood at the source.
    static let topN = 5
    /// The lags a factor is tested at, in days (issue #26): the same day, the day before the target
    /// day, two days before it.
    static let lagDays = [0, 1, 2]

    /// The weekday check (issue #27): the largest p the comparison within weekdays and weekend days may have.
    static let weekdayCheckMaxP = 0.05

    // Cliff's-δ effect-magnitude floors (severity arm) — the locked Romano bands (07-RESEARCH §2A).
    private static let severityMediumFloor = 0.33
    private static let severityLargeFloor = 0.474
    // Risk-difference effect-magnitude floors (presence arm) — the locked RD bands (07-RESEARCH §2B).
    private static let presenceMediumFloor = 0.20
    private static let presenceLargeFloor = 0.35

    // MARK: - Entry points.

    /// - Parameters:
    ///   - snapshots: the per-day value snapshots (order-independent).
    ///   - today: injected reference date (never read from the clock inside) → deterministic.
    ///   - calendar: injected calendar for day-bucketing (defaults to `.current`).
    ///   - suppression: the suppression periods of the run; `nil` reads the per-day flags.
    static func insights(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current,
        suppression: Suppression? = nil
    ) -> [Insight] {
        analyze(from: rawSnapshots, asOf: today, calendar: calendar, suppression: suppression).insights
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
        calendar: Calendar = .current,
        suppression: Suppression? = nil
    ) -> Analysis {
        let result = pipeline(from: rawSnapshots, asOf: today, calendar: calendar, suppression: suppression)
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

    /// PACKAGE-INTERNAL typed accessor (Phase 11, INST-05, D-01). Returns EXACTLY the survivors
    /// `insights(...)` emits, in the SAME order, as typed `CorrelationFinding`s carrying a `direction`
    /// recovered from the SIGNED effect — NEVER by parsing the audited public copy.
    static func scoredCandidates(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current,
        suppression: Suppression? = nil
    ) -> [CorrelationFinding] {
        analyze(from: rawSnapshots, asOf: today, calendar: calendar, suppression: suppression).findings
    }

    /// The pipeline once, for both outputs: the gated `survivors` and the `emerging` early patterns.
    private static func pipeline(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar,
        suppression explicit: Suppression?
    ) -> (survivors: [ScoredCandidate], emerging: [Candidate]) {
        // (0) DEFEND THE PACKAGE BOUNDARY (CR-01/WR-04): collapse to ONE snapshot per `day` (keep the
        //     LAST by input order), then sort by day, so every array below runs parallel to a clean,
        //     de-duplicated, ordered stream.
        let snapshots = Dictionary(rawSnapshots.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            .values
            .sorted { $0.day < $1.day }
        let suppression = Suppression.resolve(explicit, snapshots: snapshots, calendar: calendar)

        // (1) Label every day with its estimated CyclePhase via the shared cycle model (D-04/D-17).
        //     Suppressed days, and every day of an irregular or under-sampled history, have no label.
        let phases = cyclePhaseLabels(snapshots, calendar: calendar, suppression: suppression)

        // (2) The target side of every pair, read once (#29); the stratum of every day (#27): its
        //     estimated phase, or "no phase" for a day outside every window.
        let table = DayTable(snapshots, suppression: suppression, calendar: calendar)
        let phaseStrata: [Int] = phases.map { phase in
            phase.flatMap { CyclePhase.allCases.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        }
        let oneStratum = [Int](repeating: 0, count: snapshots.count)
        let strataCount = CyclePhase.allCases.count + 1
        let earlier = EarlierDayIndex(snapshots, calendar: calendar)
        // For the dependence and weekday checks (#27): a running day number, and Saturday/Sunday or not.
        let firstDay = snapshots.first.map { calendar.startOfDay(for: $0.day) }
        let dayNumbers: [Int] = snapshots.map { snap in
            firstDay.flatMap { calendar.dateComponents([.day], from: $0, to: calendar.startOfDay(for: snap.day)).day } ?? 0
        }
        let isWeekend: [Bool] = snapshots.map { snap in
            let weekday = calendar.component(.weekday, from: snap.day)      // 1 = Sunday … 7 = Saturday
            return weekday == 1 || weekday == 7
        }

        // (3) Enumerate the bounded (factor × lag × target) pairs (D-09), build a candidate per pair that
        //     clears the sample floor + per-group minimum. Defer FDR + confidence (need ALL p-values first).
        let factors = enumerateFactors(anyPhaseLabel: phases.contains { $0 != nil })
        var candidates: [Candidate] = []

        for factor in factors {
            let sameDay: [FactorState] = snapshots.indices.map { index in
                Factor.state(of: factor, on: snapshots[index], phase: phases[index])
            }
            // A cycle-phase factor IS the stratum, so it is compared across the whole history, and it
            // has no lag (the phase of the day before is nearly always the same phase).
            let isPhaseFactor: Bool = { if case .cyclePhase = factor { return true } else { return false } }()
            let strata = isPhaseFactor ? oneStratum : phaseStrata

            for lag in (isPhaseFactor ? [0] : lagDays) {
                // The factor's state `lag` days before each target day; a day without a snapshot that
                // many days earlier is unobserved for this lag.
                let states: [FactorState] = lag == 0
                    ? sameDay
                    : snapshots.indices.map { index in
                        earlier.index(of: index, daysBefore: lag).map { sameDay[$0] } ?? .unobserved
                    }
                let pair = PairContext(
                    factor: factor, lag: lag, states: states, strata: strata, strataCount: strataCount,
                    phaseLevels: phaseStrata, dayNumbers: dayNumbers, isWeekend: isWeekend)

                // Severity arm + presence arm, per symptom; bleeding presence arm (OQ3). Excluded pairs
                // are skipped BEFORE they become candidates, so they neither surface nor count toward
                // the number of tests the FDR step corrects for.
                for symptom in SymptomType.allCases where !isExcludedPair(factor, symptom: symptom) {
                    if let c = severityCandidate(pair, symptom: symptom, table: table) { candidates.append(c) }
                    if let c = presenceCandidate(pair, target: .symptom(symptom), table: table) { candidates.append(c) }
                }
                if !isExcludedPair(factor, symptom: nil),
                   let c = presenceCandidate(pair, target: .bleeding, table: table) {
                    candidates.append(c)
                }
            }
        }

        guard !candidates.isEmpty else { return ([], []) }

        // (4) Collect ALL K p-values and run BH-FDR ONCE over the full candidate set (NEVER per-pair).
        //     Every lag of every pair is in this one family (#26).
        let pValues = candidates.map(\.pValue)
        let passingIndices = CorrelationStats.benjaminiHochbergPasses(pValues, q: fdrQ)

        // (5) Map each candidate to its InsightConfidence via the three-AND gate (effect floor, n, FDR).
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

        // (6) Deterministic order: confidence desc, effectMag desc, pairedDays desc, signalKey asc.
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

        // (7) Emit ONLY the top-5 surviving candidates whose confidence >= .low, ONE per factor and
        //     target (#27): the strongest of its arms and lags, in the order above.
        var shown = ShownPairs()
        var survivors: [ScoredCandidate] = []
        for entry in scored where entry.confidence >= .low && survivors.count < topN {
            if shown.claim(entry.candidate) { survivors.append(entry) }
        }

        // (8) Early patterns (issue #25): pairs the gate withheld that still have a medium effect and
        //     clear the looser `emergingQ` over the SAME family of tests, while the data is young. A
        //     factor and target already shown (by any arm or lag) is not repeated as an early pattern.
        let emergingPasses = CorrelationStats.benjaminiHochbergPasses(pValues, q: emergingQ)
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
            if shown.claim(candidate) { emerging.append(candidate) }
        }
        return (survivors, emerging)
    }

    // MARK: - One finding per factor and target (GitHub issue #27).

    /// Which (factor, target) pairs already have a card. The severity and the presence arm of a pair,
    /// and its three lags, are ONE pair. "Any activity" and a specific activity for the same target
    /// are the same statement at two levels of detail, so only the first of them is shown.
    private struct ShownPairs {
        private var taken: Set<String> = []
        private static let anyActivity = Factor.activityPresent.key
        private static let specificActivityMarker = "activity.*"

        /// `true` (and the pair is recorded) when no card for this factor and target exists yet.
        mutating func claim(_ candidate: Candidate) -> Bool {
            let own = "\(candidate.factorKey)|\(candidate.targetKey)"
            guard !taken.contains(own) else { return false }
            let isAnyActivity = candidate.factorKey == Self.anyActivity
            let isSpecificActivity = !isAnyActivity && candidate.factorKey.hasPrefix("activity.")
            if isAnyActivity, taken.contains("\(Self.specificActivityMarker)|\(candidate.targetKey)") { return false }
            if isSpecificActivity, taken.contains("\(Self.anyActivity)|\(candidate.targetKey)") { return false }
            taken.insert(own)
            if isSpecificActivity { taken.insert("\(Self.specificActivityMarker)|\(candidate.targetKey)") }
            return true
        }
    }

    // MARK: - (1) Cycle-phase labelling — reuse CyclePhaseMapper's windows VERBATIM (D-04/D-17).

    /// The estimated `CyclePhase?` of every snapshot day (parallel to `snapshots`), from the shared
    /// `CyclePhaseMapper.cycleModel`, which covers every recorded natural cycle.
    /// Suppressed/irregular/under-sampled → no windows → every label is `nil` → no phase factor (D-04).
    private static func cyclePhaseLabels(
        _ snapshots: [DaySnapshot],
        calendar: Calendar,
        suppression: Suppression
    ) -> [CyclePhase?] {
        guard let windows = CyclePhaseMapper.cycleModel(
            from: snapshots, calendar: calendar, suppression: suppression)?.windows else {
            return [CyclePhase?](repeating: nil, count: snapshots.count)
        }
        return snapshots.map { CyclePhaseMapper.phase(for: $0.day, in: windows, calendar: calendar) }
    }

    // MARK: - (2) Factor enumeration — the bounded factor set (D-09), in a deterministic order.

    /// The bounded factor families (07-RESEARCH §1). The cycle-phase family is included ONLY if at least
    /// one day carries a phase label (suppressed/irregular → none → no phase pairs tested, D-04).
    private static func enumerateFactors(anyPhaseLabel: Bool) -> [Factor] {
        var factors: [Factor] = []
        factors += FoodTag.allCases.map { Factor.food($0) }
        factors.append(.activityPresent)
        factors += ActivityType.allCases.map { Factor.activity($0) }
        factors.append(.sleepPoor)
        factors.append(.stressHigh)
        factors.append(.moodLow)
        factors.append(.medicationTaken)
        factors.append(.prnTaken)
        if anyPhaseLabel {
            factors += CyclePhase.allCases.map { Factor.cyclePhase($0) }
        }
        // Deterministic key order (Pitfall 4) — sort the whole set by stable key before testing.
        return factors.sorted { $0.key < $1.key }
    }

    // MARK: - Pairs that are never tested.

    /// `true` for a (factor, target) pair whose association says nothing the user does not already know,
    /// or that reads backwards. `symptom == nil` is the bleeding target. The rule holds at every lag.
    ///   • medication / as-needed pain relief × anything: people take them BECAUSE of the symptom, so a
    ///     co-occurrence would read as "pain is higher on days with pain relief".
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

    /// The factor side of a pair: the factor, its lag, its state on (or before) every target day, and
    /// the stratum of every target day.
    private struct PairContext {
        let factor: Factor
        let lag: Int
        let states: [FactorState]
        let strata: [Int]
        let strataCount: Int
        /// The cycle phase of every day as an index, also for the phase factor (which has one stratum).
        let phaseLevels: [Int]
        let dayNumbers: [Int]
        let isWeekend: [Bool]

        /// `food.dairy`, or `food.dairy.lag1` for the day before.
        var keyFragment: String { lag == 0 ? factor.key : "\(factor.key).lag\(lag)" }
    }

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

    /// Severity arm: Cliff's δ + mean difference + rank-test p over the two groups of non-nil severities
    /// for `symptom`, split by the factor's observed state and compared within each stratum. nil
    /// severities are EXCLUDED (absence ≠ 0): this arm speaks about the days the symptom was logged
    /// with a severity, and its copy says so.
    ///
    /// DECISION (issue #27): a day without the symptom is NOT counted as severity 0. The app cannot tell
    /// "no pain" from "did not log it", so a zero would be made up, and it would bring back the
    /// logging-effort artefact: thorough days carry more tags and more symptoms, sparse days would add
    /// zeros. Someone who had no pain can log severity 0, and that day is compared. Whether the symptom
    /// was logged more often is the presence arm's question, and its copy says "logged".
    private static func severityCandidate(
        _ pair: PairContext,
        symptom: SymptomType,
        table: DayTable
    ) -> Candidate? {
        guard let severities = table.severity[symptom] else { return nil }   // never logged with a severity
        var present = [[Double]](repeating: [], count: pair.strataCount)
        var absent = [[Double]](repeating: [], count: pair.strataCount)
        for index in pair.states.indices {
            // ONE OBSERVATION PER DAY (WR-02): `DayTable` already reduced a day to its max recorded
            // severity for this symptom.
            guard let s = severities[index] else { continue }
            switch pair.states[index] {
            case .present:    present[pair.strata[index]].append(s)
            case .absent:     absent[pair.strata[index]].append(s)
            case .unobserved: break
            }
        }
        // Only strata with BOTH groups can compare anything; the others leave the pair.
        let strata: [CorrelationStats.RankStratum] = (0..<pair.strataCount).compactMap { k in
            present[k].isEmpty || absent[k].isEmpty ? nil : CorrelationStats.RankStratum(present: present[k], absent: absent[k])
        }
        let presentDays = strata.reduce(0) { $0 + $1.present.count }
        let absentDays = strata.reduce(0) { $0 + $1.absent.count }
        let pairedDays = presentDays + absentDays
        guard passesSampleFloor(pairedDays: pairedDays, present: presentDays, absent: absentDays) else { return nil }
        // Issue #29: ONE rank pass per stratum gives both Cliff's δ and the p-value.
        guard let ranks = CorrelationStats.stratifiedRanks(strata),
              let meanDiff = CorrelationStats.stratifiedMeanDifference(strata) else { return nil }
        let p = robustP(
            CorrelationStats.stratifiedRankP(strata), pair, values: severities,
            effect: ranks.delta, floor: severityMediumFloor)

        return Candidate(
            signalKey: "correlation.\(pair.keyFragment).symptom.\(symptom.rawValue)",
            factorKey: pair.factor.key,
            targetKey: "symptom.\(symptom.rawValue)",
            lag: pair.lag,
            withinPhase: strata.count > 1,
            factorLabel: pair.factor.displayLabel,
            targetLabel: CyclePhaseMapper.displayName(symptom),
            arm: .severity(meanDiff: meanDiff),
            effectMagnitude: abs(ranks.delta),
            pairedDays: pairedDays,
            pValue: p,
            mediumFloor: severityMediumFloor,
            largeFloor: severityLargeFloor
        )
    }

    /// Presence arm: a 2×2 per stratum over observed days → risk difference + risk ratio + exact p.
    /// The target is "logged that day".
    private static func presenceCandidate(
        _ pair: PairContext,
        target: PresenceTarget,
        table: DayTable
    ) -> Candidate? {
        let logged: [Bool]
        let observed: [Bool]?
        switch target {
        case .symptom(let t):
            // A symptom that was never logged is still a tested pair (all-false column): it stays in
            // the family of tests the false-discovery step corrects for.
            logged = table.logged[t] ?? table.neverLogged
            observed = nil
        case .bleeding:
            logged = table.bleeding
            observed = table.bleedingObserved      // a suppressed day says nothing about bleeding (#28)
        }
        // a: factor+ & target+, b: factor+ & target-, c: factor- & target+, d: factor- & target-
        var a = [Int](repeating: 0, count: pair.strataCount), b = a, c = a, d = a
        for index in pair.states.indices {
            if let observed, !observed[index] { continue }
            let k = pair.strata[index]
            switch (pair.states[index], logged[index]) {
            case (.present, true):  a[k] += 1
            case (.present, false): b[k] += 1
            case (.absent, true):   c[k] += 1
            case (.absent, false):  d[k] += 1
            case (.unobserved, _):  break
            }
        }
        let strata: [CorrelationStats.TableStratum] = (0..<pair.strataCount).compactMap { k in
            let t = CorrelationStats.TableStratum(a: a[k], b: b[k], c: c[k], d: d[k])
            return t.factorDays > 0 && t.otherDays > 0 ? t : nil
        }
        let presentDays = strata.reduce(0) { $0 + $1.factorDays }
        let absentDays = strata.reduce(0) { $0 + $1.otherDays }
        let pairedDays = presentDays + absentDays
        guard passesSampleFloor(pairedDays: pairedDays, present: presentDays, absent: absentDays) else { return nil }
        guard let rd = CorrelationStats.stratifiedRiskDifference(strata) else { return nil }
        let rr = CorrelationStats.stratifiedRiskRatio(strata)
        let p = robustP(
            CorrelationStats.stratifiedExactTableP(strata), pair,
            values: logged.indices.map { index in
                observed.map { $0[index] } ?? true ? (logged[index] ? 1 : 0) : nil
            },
            effect: rd, floor: presenceMediumFloor)

        let targetLabel: String
        switch target {
        case .symptom(let t): targetLabel = CyclePhaseMapper.displayName(t)
        case .bleeding:       targetLabel = loc("bleeding", de: "Blutungen")
        }

        return Candidate(
            signalKey: "correlation.\(pair.keyFragment).\(target.keyFragment)",
            factorKey: pair.factor.key,
            targetKey: target.keyFragment,
            lag: pair.lag,
            withinPhase: strata.count > 1,
            factorLabel: pair.factor.displayLabel,
            targetLabel: targetLabel,
            arm: .presence(riskRatio: rr),
            effectMagnitude: abs(rd),
            pairedDays: pairedDays,
            pValue: p,
            mediumFloor: presenceMediumFloor,
            largeFloor: presenceLargeFloor
        )
    }

    /// The pair's p-value after the two checks of issue #27. Both can only make it larger, so together
    /// they can only remove findings.
    ///   1. Weekday: habits and symptoms both follow the week. Weekdays are compared with weekdays and
    ///      weekend days with weekend days (inside the same cycle phase); the association has to be there
    ///      too: same direction, at least the medium effect, p at most `weekdayCheckMaxP`. If it is not, or
    ///      if nothing can be compared that way, the pair counts as untested evidence: p = 1.
    ///      A check and not a finer stratum of the main test, because splitting the main test by weekend
    ///      costs a quarter of the sensitivity in the first month.
    ///   2. Day-to-day dependence: `CorrelationStats.varianceInflation`. The presence arm uses the
    ///      same rank comparison on 1/0, which for two values is the Mantel–Haenszel test.
    /// - Parameter values: the target on every day (severity, or 1/0 for logged); `nil` leaves the day out.
    private static func robustP(
        _ p: Double, _ pair: PairContext, values: [Double?], effect: Double, floor: Double
    ) -> Double {
        // Above the loosest false-discovery rate the pair cannot be shown anyway.
        guard p <= emergingQ else { return p }

        var present = [[Double]](repeating: [], count: 2 * pair.strataCount), absent = present
        var hasPresent = [Bool](repeating: false, count: pair.strataCount), hasAbsent = hasPresent
        for index in pair.states.indices {
            guard let value = values[index] else { continue }
            let stratum = pair.strata[index]
            let cell = 2 * stratum + (pair.isWeekend[index] ? 1 : 0)
            switch pair.states[index] {
            case .present:    present[cell].append(value); hasPresent[stratum] = true
            case .absent:     absent[cell].append(value); hasAbsent[stratum] = true
            case .unobserved: break
            }
        }
        let cells = present.indices.map { CorrelationStats.RankStratum(present: present[$0], absent: absent[$0]) }
        guard let within = CorrelationStats.stratifiedRanks(cells),
              within.delta * effect > 0, abs(within.delta) >= floor,
              CorrelationStats.stratifiedRankP(cells) <= weekdayCheckMaxP else { return 1 }

        // The compared days, in calendar order: observed, in a stratum that holds both groups.
        var days: [CorrelationStats.PairedDay] = []
        for index in pair.states.indices {
            let stratum = pair.strata[index]
            guard let value = values[index], pair.states[index] != .unobserved,
                  hasPresent[stratum], hasAbsent[stratum] else { continue }
            days.append(CorrelationStats.PairedDay(
                stratum: stratum, level: pair.phaseLevels[index], dayNumber: pair.dayNumbers[index],
                isPresent: pair.states[index] == .present, value: value))
        }
        let inflation = CorrelationStats.varianceInflation(days, strataCount: pair.strataCount)
        guard inflation > 1, let ranks = CorrelationStats.stratifiedRanks((0..<pair.strataCount).map { k in
            CorrelationStats.RankStratum(
                present: present[2 * k] + present[2 * k + 1], absent: absent[2 * k] + absent[2 * k + 1])
        }) else { return p }
        return max(p, CorrelationStats.dependentRankP(ranks, inflation: inflation))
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
    /// the SIGNED effect. `RecommendationsEngine` re-frames this typed value into direction-aware
    /// discussion-prompt copy — it is NEVER inferred from the audited public correlation copy.
    enum RecommendationDirection: Equatable {
        /// The factor's present-group fares BETTER (lower symptom severity, or the symptom logged LESS often).
        case beneficial
        /// The factor's present-group fares WORSE (higher symptom severity, or the symptom logged MORE often).
        case aggravating
    }

    /// PACKAGE-INTERNAL typed survivor the recommendation engine consumes. Carries the same
    /// identity/evidence fields the emitted `.correlation` Insight does, PLUS the typed `direction`.
    /// A `CorrelationFinding` exists iff the matching `.correlation` Insight exists.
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
        /// How many days before the target day the factor was logged (issue #26). The recommendation
        /// copy and the flare card speak about the same day, so they use the findings with `0` only.
        var lagDays: Int = 0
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
        /// `false` on a suppressed day: the day is left out of the bleeding target (issue #28).
        let bleedingObserved: [Bool]
        /// An all-`false` column, for a symptom that was never logged.
        let neverLogged: [Bool]

        init(_ snapshots: [DaySnapshot], suppression: Suppression = .none, calendar: Calendar = .current) {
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
            self.bleedingObserved = suppression.isEmpty
                ? Array(repeating: true, count: snapshots.count)
                : snapshots.map { !suppression.contains($0.day, calendar: calendar) }
            self.neverLogged = Array(repeating: false, count: snapshots.count)
        }
    }

    /// Finds the snapshot a given number of calendar days before another one (issue #26).
    struct EarlierDayIndex {
        private let indexByDay: [Date: Int]
        private let days: [Date]
        private let calendar: Calendar

        init(_ snapshots: [DaySnapshot], calendar: Calendar) {
            self.calendar = calendar
            self.days = snapshots.map { calendar.startOfDay(for: $0.day) }
            self.indexByDay = Dictionary(days.enumerated().map { ($1, $0) }, uniquingKeysWith: { _, last in last })
        }

        /// The index of the snapshot `daysBefore` calendar days before snapshot `index`, or `nil` when
        /// that day has no snapshot.
        func index(of index: Int, daysBefore: Int) -> Int? {
            guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: days[index]) else { return nil }
            return indexByDay[calendar.startOfDay(for: day)]
        }
    }

    // MARK: - Candidate value types.

    /// Which arm produced a candidate (carries the human-readable effect for the copy).
    private enum Arm {
        case severity(meanDiff: Double)
        case presence(riskRatio: Double?)

        /// The typed association direction:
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

    /// The words for WHEN the factor was logged, relative to the target day (issue #26). Descriptive
    /// only: "the day after you logged …" says what the log shows, not what the factor did.
    private enum LagCopy {
        /// "on days you logged dairy" / "the day after you logged dairy" / "two days after you logged dairy".
        static func whenLogged(_ lag: Int, factor: String) -> String {
            switch lag {
            case 0:  return loc("on days you logged \(factor)", de: "an Tagen mit dem Eintrag \(quoted(factor))")
            case 1:  return loc("the day after you logged \(factor)", de: "am Tag nach dem Eintrag \(quoted(factor))")
            default: return loc("two days after you logged \(factor)", de: "zwei Tage nach dem Eintrag \(quoted(factor))")
            }
        }

        /// Appended to a headline that ends in the factor: "" / " the day before" / " two days before".
        static func headlineSuffix(_ lag: Int) -> String {
            switch lag {
            case 0:  return ""
            case 1:  return loc(" the day before", de: " am Vortag")
            default: return loc(" two days before", de: " zwei Tage zuvor")
            }
        }

        /// The sentence added when the comparison was made within the estimated cycle phase (#27).
        static var withinPhase: String {
            loc(" Compared within the same estimated cycle phase.",
                de: " Verglichen wurde jeweils innerhalb derselben geschätzten Zyklusphase.")
        }
    }

    /// A tested pair that cleared the sample floor, awaiting FDR + confidence. `effectMagnitude` is |δ|
    /// (severity) or |RD| (presence); `pValue` feeds the single BH-FDR pass.
    private struct Candidate {
        let signalKey: String
        /// `Factor.key`, without the lag.
        let factorKey: String
        /// `symptom.<rawValue>` or `bleeding`.
        let targetKey: String
        /// Days between the factor and the target day (0, 1 or 2).
        let lag: Int
        /// `true` when more than one cycle-phase stratum was compared.
        let withinPhase: Bool
        let factorLabel: String
        let targetLabel: String
        let arm: Arm
        let effectMagnitude: Double
        let pairedDays: Int
        let pValue: Double
        let mediumFloor: Double
        let largeFloor: Double

        /// The EARLY-pattern card (issue #25): says what was seen, on how many days, that it may fade,
        /// and how many more days give a firmer picture. Lowest confidence; its own signal key, so
        /// dismissing the early card does not hide a later gated finding.
        func makeEmergingInsight() -> Insight {
            let headline: String
            let target = targetLabel.lowercased()
            // Already in the current language (as `factorLabel` is), so it serves both sides of `loc`.
            let when = LagCopy.whenLogged(lag, factor: factorLabel)
            switch arm {
            case .severity(let meanDiff):
                headline = (meanDiff.isFinite && meanDiff < 0)
                    ? loc("Early pattern: lower \(target) severity \(when)",
                          de: "Frühes Muster: \(targetLabel) \u{2013} niedrigere Stärke \(when)")
                    : loc("Early pattern: higher \(target) severity \(when)",
                          de: "Frühes Muster: \(targetLabel) \u{2013} höhere Stärke \(when)")
            case .presence:
                headline = arm.direction == .beneficial
                    ? loc("Early pattern: \(target) logged less often \(when)",
                          de: "Frühes Muster: \(targetLabel) seltener eingetragen \(when)")
                    : loc("Early pattern: \(target) logged more often \(when)",
                          de: "Frühes Muster: \(targetLabel) öfter eingetragen \(when)")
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
        /// ONLY "possibly associated with" / "logged more often" / "the day after you logged"; NEVER
        /// trigger/cause/will/because/linked to/worsen/improve/reduce.
        func makeInsight() -> Insight {
            let factorLabel = candidate.factorLabel
            let targetLabel = candidate.targetLabel
            let lag = candidate.lag
            let suffix = LagCopy.headlineSuffix(lag)
            let headline: String
            var detail: String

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
                        "Lower \(targetLabel.lowercased()) severity possibly associated with logging \(factorLabel)\(suffix)",
                        de: "\(targetLabel): niedrigere Stärke \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))\(suffix)")
                    : loc(
                        "Higher \(targetLabel.lowercased()) severity possibly associated with logging \(factorLabel)\(suffix)",
                        de: "\(targetLabel): höhere Stärke \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))\(suffix)")
                // Issue #27: this arm only knows the days the symptom was logged with a severity, and
                // the sentence says so instead of comparing with "other observed days".
                let whenEN: String
                let whenDE: String
                switch lag {
                case 0:
                    whenEN = "on the days you also logged \(factorLabel)"
                    whenDE = "wenn am selben Tag auch \(quoted(factorLabel)) eingetragen war"
                case 1:
                    whenEN = "the day after you logged \(factorLabel)"
                    whenDE = "wenn am Vortag \(quoted(factorLabel)) eingetragen war"
                default:
                    whenEN = "two days after you logged \(factorLabel)"
                    whenDE = "wenn zwei Tage zuvor \(quoted(factorLabel)) eingetragen war"
                }
                detail = loc(
                    "Among the days you logged \(targetLabel.lowercased()), its severity averaged "
                        + "\(amount) \(whenEN) — a descriptive co-occurrence only.",
                    de: "An den Tagen, an denen du \(targetLabel) eingetragen hast, lag die Stärke im Schnitt "
                        + "\(amount), \(whenDE) \u{2013} eine reine Beschreibung des gemeinsamen Auftretens.")

            case .presence(let riskRatio):
                headline = loc(
                    "\(targetLabel.capitalized) possibly associated with logging \(factorLabel)\(suffix)",
                    de: "\(targetLabel) \u{2013} möglicher Zusammenhang mit dem Eintrag \(quoted(factorLabel))\(suffix)")
                // Where the sentence places the factor: same day, the day after, two days after.
                let whenEN: String
                let neverEN: String
                let leadDE: String
                switch lag {
                case 0:
                    whenEN = "on the days you logged \(factorLabel)"
                    neverEN = "on any of the days you logged \(factorLabel)"
                    leadDE = "An Tagen mit dem Eintrag \(quoted(factorLabel))"
                case 1:
                    whenEN = "the day after you logged \(factorLabel)"
                    neverEN = "on any of the days right after you logged \(factorLabel)"
                    leadDE = "Am Tag nach dem Eintrag \(quoted(factorLabel))"
                default:
                    whenEN = "two days after you logged \(factorLabel)"
                    neverEN = "on any of the days two days after you logged \(factorLabel)"
                    leadDE = "Zwei Tage nach dem Eintrag \(quoted(factorLabel))"
                }
                if let rr = riskRatio, rr.isFinite, rr == 0 {
                    // Never logged on the factor days: say exactly that.
                    detail = loc(
                        "You did not log \(targetLabel.lowercased()) \(neverEN), "
                            + "across \(candidate.pairedDays) observed days — a descriptive co-occurrence only.",
                        de: "\(leadDE) hast du \(targetLabel) an keinem Tag eingetragen, "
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
                        "You logged \(targetLabel.lowercased()) \(liftPhrase) \(whenEN), "
                            + "across \(candidate.pairedDays) observed days — a descriptive co-occurrence only.",
                        de: "\(leadDE) hast du \(targetLabel) \(liftPhrase) eingetragen, "
                            + "über \(candidate.pairedDays) beobachtete Tage hinweg \u{2013} eine reine Beschreibung des gemeinsamen Auftretens.")
                }
            }
            if candidate.withinPhase { detail += LagCopy.withinPhase }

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
                isPresence: { if case .presence = candidate.arm { return true } else { return false } }(),
                lagDays: candidate.lag
            )
        }

        private func formatLift(_ value: Double) -> String {
            value == value.rounded() ? String(Int(value)) : locDecimal(value)
        }
    }
}
