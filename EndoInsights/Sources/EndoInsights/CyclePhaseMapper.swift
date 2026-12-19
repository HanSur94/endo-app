// EndoInsights — the estimated cycle-phase mapper (Phase 6, INST-02 / D-01/D-02/D-03/D-14/D-17 / SC1).
//
// Foundation ONLY — NO `import SwiftData`, NO `import SwiftUI` (SC1; BoundaryLint is the proof). The
// median/spread helpers are ported from `CycleMath`; period detection and the phase windows go further
// than `CycleMath` (see "Period detection" and `cycleModel` below). Package idiom: an `enum` namespace,
// an INJECTED `today` + `calendar` (never `Date.now`/`Date()`), pure helpers, `Equatable` `Insight`
// outputs, NO logging/print (V7). Same inputs + same injected `today` → an equal `[Insight]`.
//
// ONE DERIVATION (`cycleModel`) feeds this mapper, the correlation engine's phase factor and the flare
// engine's phase signal, so the three can never disagree about which day is in which phase.
//
// HONESTY — the deliverable IS the omission (the #1 endo pitfall, SC1):
//   • suppressed   → return [] (mirrors `CycleMath`'s `if isSuppressed { return .suppressed }`).
//   • < 2 cycles   → return [] (no phantom phase from a single bleed).
//   • spread > 9   → return [] (irregular: the cycle is too unstable to estimate phases, D-03).
//   • confidence   → caps at `.medium`, NEVER `.high` — a phase window is an estimate even at best (D-02).
//   • copy         → descriptive, non-causal ("tended to co-occur with") — never trigger/causes/will/because.
import Foundation

/// Pure estimated-cycle-phase mapper. No store, no UI, no I/O, no logging (V7) — value-in/value-out.
///
/// Maps recorded symptoms onto ESTIMATED cycle phases ONLY when a reliable, regular cycle exists; for
/// suppressed / irregular / under-sampled streams it returns `[]` (no phantom phase). `InsightsEngine`
/// (Plan 02) composes this with `TrendsEngine` behind the `HonestyGate`.
enum CyclePhaseMapper {

    /// The single public entry point (mirrors `CycleMath.summarize` / `TrendsEngine.trends`).
    ///
    /// - Parameters:
    ///   - snapshots: the per-day value snapshots (order-independent). Bleeding + suppression are
    ///     re-derived self-contained from these (D-14).
    ///   - today: injected reference date (never read from the clock inside) → deterministic.
    ///   - calendar: injected calendar for day-bucketing (defaults to `.current`).
    static func insights(
        from snapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current
    ) -> [Insight] {
        // Suppressed / under-sampled / irregular → no model → emit NOTHING (SC1, D-03).
        guard let model = cycleModel(from: snapshots, calendar: calendar) else { return [] }

        // Label every in-range snapshot day with its phase, then emit one descriptive insight per
        // (phase, symptom) with a logged co-occurrence.
        return associations(snapshots, windows: model.windows, confidence: model.confidence, calendar: calendar)
    }

    // MARK: - The one cycle derivation shared by every engine.

    /// Estimated phase windows for EVERY recorded cycle plus the confidence of the estimate.
    struct CycleModel {
        let windows: [PhaseWindow]
        let confidence: InsightConfidence
    }

    /// Unlogged days INSIDE a period that do not split it into two periods (a forgotten day or two).
    static let bridgeableGapDays = 2
    /// A bleeding run that starts fewer than this many days after the previous period start is bleeding
    /// between periods, not a new cycle. Deliberately low so genuinely short cycles still count.
    static let minimumCycleLength = 15
    /// Cycle length and regularity are judged on the most recent cycles only: one odd cycle long ago
    /// must not switch the phases off for good.
    static let recentCycleCount = 6
    /// A completed cycle whose length is further than this from the median is left unlabelled (most
    /// often a period that was never logged). Same bound as the regularity gate in `phaseConfidence`.
    static let maxLengthDeviation = 9

    /// Derive the phase windows from the snapshots, or `nil` when no honest estimate exists:
    ///   • any suppressed day            → nil (no phantom cycle)
    ///   • fewer than 2 complete cycles  → nil
    ///   • recent cycles too irregular   → nil (spread > 9, D-03)
    ///   • no cycle long enough to split into four non-overlapping windows → nil
    ///
    /// COMPLETED cycles use their ACTUAL length (ovulation is anchored 14 days before the next recorded
    /// start); the CURRENT cycle uses the median length, as an estimate.
    static func cycleModel(from snapshots: [DaySnapshot], calendar: Calendar) -> CycleModel? {
        guard !snapshots.contains(where: { $0.suppressed }) else { return nil }

        let flowDays = snapshots.filter { $0.flow != nil && $0.flow != .spotting }.map(\.day)
        let spottingDays = snapshots.filter { $0.flow == .spotting }.map(\.day)
        let runs = periods(flowDays: flowDays, spottingDays: spottingDays, calendar: calendar)
        let starts = runs.compactMap(\.first)
        let allGaps = consecutiveGaps(starts, calendar: calendar)
        let gaps = Array(allGaps.suffix(recentCycleCount))

        guard gaps.count >= 2, let lastStart = starts.last, let lastRun = runs.last else { return nil }
        let median = medianInt(gaps)
        let spread = self.spread(gaps)
        guard let confidence = phaseConfidence(cycleCount: gaps.count, spread: spread) else { return nil }

        var windows: [PhaseWindow] = []
        for index in allGaps.indices where abs(allGaps[index] - median) <= maxLengthDeviation {
            windows += phaseWindows(
                start: starts[index], run: runs[index], nextStart: starts[index + 1],
                spread: spread, calendar: calendar)
        }
        windows += phaseWindows(
            lastStart: lastStart, lastRun: lastRun, median: median, spread: spread, calendar: calendar)

        guard !windows.isEmpty else { return nil }
        return CycleModel(windows: windows, confidence: confidence)
    }

    // MARK: - Period detection.

    /// Group bleeding days into periods, ascending by start.
    ///   • Days at most `bridgeableGapDays` unlogged days apart belong to the same period.
    ///   • Spotting can extend a period but never is one: a run of spotting only is dropped, and a
    ///     period starts on its first day of actual flow.
    ///   • A run starting fewer than `minimumCycleLength` days after the previous period start is
    ///     dropped (bleeding between periods).
    static func periods(flowDays: [Date], spottingDays: [Date], calendar: Calendar) -> [[Date]] {
        let flow = Set(flowDays.map { calendar.startOfDay(for: $0) })
        let spotting = Set(spottingDays.map { calendar.startOfDay(for: $0) }).subtracting(flow)
        let all = flow.union(spotting).sorted()
        guard let first = all.first else { return [] }

        func dayGap(_ a: Date, _ b: Date) -> Int {
            calendar.dateComponents([.day], from: a, to: b).day ?? 0
        }

        var raw: [[Date]] = []
        var current: [Date] = [first]
        for d in all.dropFirst() {
            if dayGap(current[current.count - 1], d) <= bridgeableGapDays + 1 {
                current.append(d)
            } else {
                raw.append(current)
                current = [d]
            }
        }
        raw.append(current)

        var kept: [[Date]] = []
        for run in raw {
            let trimmed = Array(run.drop(while: { !flow.contains($0) }))   // start on actual flow
            guard let start = trimmed.first else { continue }             // spotting only → not a period
            if let previousStart = kept.last?.first, dayGap(previousStart, start) < minimumCycleLength {
                continue
            }
            kept.append(trimmed)
        }
        return kept
    }

    /// Day gaps between consecutive period-start dates. `[]` for fewer than two starts.
    static func consecutiveGaps(_ starts: [Date], calendar: Calendar) -> [Int] {
        guard starts.count >= 2 else { return [] }
        return zip(starts, starts.dropFirst()).map { a, b in
            calendar.dateComponents([.day], from: a, to: b).day ?? 0
        }
    }

    /// Median of integer gaps (sort + middle; mean of the two middles for an even count).
    static func medianInt(_ values: [Int]) -> Int {
        guard !values.isEmpty else { return 0 }
        let s = values.sorted()
        let mid = s.count / 2
        if s.count % 2 == 1 { return s[mid] }
        return (s[mid - 1] + s[mid]) / 2
    }

    /// Regularity measure: the spread (max − min) of the gaps. 0 → perfectly regular.
    static func spread(_ values: [Int]) -> Int {
        guard let lo = values.min(), let hi = values.max() else { return 0 }
        return hi - lo
    }

    // MARK: - Phase confidence (A2 — caps at .medium, NEVER .high; nil = too irregular → no phases).

    /// More cycles + lower spread → higher confidence, but CAPPED at `.medium` because a phase window is
    /// an estimate even at best (D-01/D-02). Returning `nil` is the explicit "too irregular, omit
    /// mapping" decision (the irregular gate, D-03):
    ///   - `(c ≥ 3 && spread ≤ 3)` → `.medium`  (a tight, multi-cycle history)
    ///   - `(spread ≤ 9)`          → `.low`     (a usable but looser estimate)
    ///   - else                    → `nil`      (spread > 9 → irregular → NO phases)
    static func phaseConfidence(cycleCount: Int, spread: Int) -> InsightConfidence? {
        switch (cycleCount, spread) {
        case let (c, s) where c >= 3 && s <= 3: return .medium
        case let (_, s) where s <= 9:           return .low
        default:                                return nil
        }
    }

    // MARK: - Estimated phase windows (DST-safe day math — never epoch arithmetic).

    /// A half-open-ish day range a phase covers (inclusive lower, inclusive upper, start-of-day).
    struct PhaseWindow {
        let phase: CyclePhase
        let lower: Date
        let upper: Date
    }

    /// The four estimated phase windows for the CURRENT cycle, relative to the last period start `S`,
    /// median cycle length `M`, and an ovulation `band = max(2, spread / 2)` that WIDENS with
    /// irregularity (D-02 "wide uncertainty band"). Ovulation is anchored 14 days BEFORE the next
    /// predicted start `S + M` (the luteal phase is the biologically stable ~14-day anchor, A7):
    ///   • menstrual  = the ACTUAL recorded bleeding-run days (never a fixed count — honest).
    ///   • follicular = end-of-bleeding … `(S + M - 14 - band)`.
    ///   • ovulatory  = `[S + M - 14 - band … S + M - 14 + band]`.
    ///   • luteal     = `(S + M - 14 + band) … (S + M)`.
    /// All day math via `calendar.date(byAdding:.day)` + `startOfDay` (CycleMath.predictRange idiom).
    static func phaseWindows(
        lastStart: Date,
        lastRun: [Date],
        median: Int,
        spread: Int,
        calendar: Calendar
    ) -> [PhaseWindow] {
        let s0 = calendar.startOfDay(for: lastStart)
        let nextStart = calendar.startOfDay(for: calendar.date(byAdding: .day, value: median, to: s0)!)
        return phaseWindows(start: s0, run: lastRun, nextStart: nextStart, spread: spread, calendar: calendar)
    }

    /// The four phase windows of ONE cycle that runs from `start` up to (not including) `nextStart`.
    /// For a completed cycle `nextStart` is the next RECORDED period start; for the current cycle it is
    /// the predicted one. Returns `[]` when the cycle is too short to split without overlap (WR-05).
    static func phaseWindows(
        start: Date,
        run: [Date],
        nextStart: Date,
        spread: Int,
        calendar: Calendar
    ) -> [PhaseWindow] {
        let s0 = calendar.startOfDay(for: start)
        let nextStart = calendar.startOfDay(for: nextStart)
        let band = max(2, spread / 2)

        func add(_ days: Int, to base: Date) -> Date {
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: base)!)
        }

        // The menstrual window is the actual recorded run (honest — not a fixed count).
        let bleedEnd = run.map { calendar.startOfDay(for: $0) }.max() ?? s0

        let ovCenter = add(-14, to: nextStart)               // S + M - 14
        let ovLower = add(-band, to: ovCenter)               // S + M - 14 - band
        let ovUpper = add(band, to: ovCenter)                // S + M - 14 + band

        // follicular starts the day AFTER bleeding ends; ends the day BEFORE the ovulation band.
        let folLower = add(1, to: bleedEnd)
        let folUpper = add(-1, to: ovLower)
        // luteal starts the day AFTER the ovulation band; ends the day BEFORE the next predicted start.
        let lutLower = add(1, to: ovUpper)
        let lutUpper = add(-1, to: nextStart)

        var windows: [PhaseWindow] = [
            PhaseWindow(phase: .menstrual, lower: s0, upper: bleedEnd),
            PhaseWindow(phase: .ovulatory, lower: ovLower, upper: ovUpper),
        ]
        // Guard against degenerate (inverted) follicular/luteal ranges for very short cycles.
        if folLower <= folUpper { windows.append(PhaseWindow(phase: .follicular, lower: folLower, upper: folUpper)) }
        if lutLower <= lutUpper { windows.append(PhaseWindow(phase: .luteal, lower: lutLower, upper: lutUpper)) }

        // WR-05: overlap resolution must be EXPLICIT and order-INDEPENDENT, never "whichever window appears
        // first in the array wins". For a short median cycle or a wide band the windows can overlap (e.g.
        // bleeding runs into the ovulation band: `bleedEnd >= ovLower`). Attributing an overlap day by array
        // position is not an honest, defensible mapping — so if ANY constructed window pair overlaps, the
        // cycle is too short to phase-map honestly: return [] (consistent with the irregular short-circuit,
        // D-03), rather than silently mis-attributing days.
        guard !windowsOverlap(windows) else { return [] }
        return windows
    }

    /// True if ANY two of the constructed phase windows share a day (inclusive ranges). Order-independent —
    /// it compares every unordered pair, so it does not depend on array insertion order (WR-05).
    static func windowsOverlap(_ windows: [PhaseWindow]) -> Bool {
        for i in windows.indices {
            for j in windows.indices where j > i {
                // Inclusive ranges overlap iff each starts on or before the other's end.
                if windows[i].lower <= windows[j].upper && windows[j].lower <= windows[i].upper {
                    return true
                }
            }
        }
        return false
    }

    /// The estimated phase a calendar day falls in, or `nil` if it is outside every cycle's windows.
    /// Windows never overlap: within a cycle by `phaseWindows` (WR-05), across cycles because a cycle's
    /// last window ends the day before the next recorded start. So `first` is unambiguous here.
    static func phase(for day: Date, in windows: [PhaseWindow], calendar: Calendar) -> CyclePhase? {
        let d = calendar.startOfDay(for: day)
        return windows.first { $0.lower <= d && d <= $0.upper }?.phase
    }

    // MARK: - Per-(phase, symptom) descriptive association emission (non-causal copy, D-08/D-16).

    /// Label each in-range snapshot day with its phase, then emit ONE descriptive `.cyclePhase` Insight
    /// per (phase, symptom) with a logged co-occurrence. Copy is NON-CAUSAL — "tended to co-occur with"
    /// — never trigger/causes/will/because. Output is deterministic (sorted by phase then symptom).
    static func associations(
        _ snapshots: [DaySnapshot],
        windows: [PhaseWindow],
        confidence: InsightConfidence,
        calendar: Calendar
    ) -> [Insight] {
        // Per-phase: total in-phase days, and per-symptom co-occurrence counts.
        var dayCount: [CyclePhase: Int] = [:]
        var symptomCount: [CyclePhase: [SymptomType: Int]] = [:]

        for snap in snapshots {
            guard let phase = phase(for: snap.day, in: windows, calendar: calendar) else { continue }
            dayCount[phase, default: 0] += 1
            for symptom in Set(snap.symptoms.map(\.type)) {
                symptomCount[phase, default: [:]][symptom, default: 0] += 1
            }
        }

        var out: [Insight] = []
        for phase in CyclePhase.allCases {                       // deterministic phase order
            let totalDays = dayCount[phase] ?? 0
            guard totalDays > 0, let counts = symptomCount[phase] else { continue }
            // Deterministic symptom order.
            for type in counts.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
                let logged = counts[type] ?? 0
                // Emit the candidate at its REAL evidence count; the HonestyGate enforces
                // `sampleSize >= minSample(.cyclePhase) == 2` and WITHHOLDS a single-day (n=1) coincidental
                // association (CR-01/WR-02). This producer no longer relies on a non-existent gate self-gate.
                guard logged >= 1 else { continue }     // skip zero-count entries; the n>=2 floor is the GATE's job (now LIVE).
                let label = displayName(type)
                let phaseLabel = phaseName(phase)
                out.append(Insight.derived(
                    kind: .cyclePhase,
                    window: .allTime,
                    signalKey: "cyclePhase.\(phase.rawValue).symptom.\(type.rawValue)",
                    // Descriptive + non-causal: a logged co-occurrence count only. NOTE the copy itself must
                    // avoid the forbidden substrings (RESEARCH Pitfall 2: "cause" ⊂ "because") — phrase as a
                    // plain co-occurrence; the honesty-gate term scan (Plan 02) scans headline + detail.
                    headline: loc(
                        "\(label) tended to co-occur with your \(phaseLabel) phase",
                        de: "\(label) trat häufig zusammen mit deiner \(phaseLabel) auf"),
                    detail: loc(
                        "\(label) was logged on \(logged) of \(totalDays) of your estimated \(phaseLabel)-phase days — a descriptive co-occurrence only.",
                        de: "\(label) wurde an \(logged) von \(totalDays) Tagen deiner geschätzten \(phaseLabel) eingetragen \u{2013} eine reine Beschreibung des gemeinsamen Auftretens."),
                    confidence: confidence,
                    points: [],
                    // sampleSize = the per-association logged-occurrence count — the REAL evidence count for
                    // this (phase, symptom) association. The gate drops it when < minSample(.cyclePhase).
                    sampleSize: logged
                ))
            }
        }
        return out
    }

    // MARK: - Labels (package-local; mirrors TrendsEngine.displayName).

    static func displayName(_ type: SymptomType) -> String {
        switch type {
        case .pelvicPain:   return loc("Pelvic pain", de: "Unterleibsschmerzen")
        case .dysmenorrhea: return loc("Period pain", de: "Periodenschmerzen")
        case .dyspareunia:  return loc("Painful sex", de: "Schmerzen beim Sex")
        case .giEndoBelly:  return loc("Endo belly / GI", de: "Endo-Bauch / Verdauung")
        case .urinary:      return loc("Urinary symptoms", de: "Blasenbeschwerden")
        case .fatigue:      return loc("Fatigue", de: "Erschöpfung")
        case .brainFog:     return loc("Brain fog", de: "Gehirnnebel")
        case .lowMood:      return loc("Low mood", de: "Gedrückte Stimmung")
        case .headache:     return loc("Headache", de: "Kopfschmerzen")
        case .backLegPain:  return loc("Back / leg pain", de: "Rücken- / Beinschmerzen")
        case .other:        return loc("Other symptom", de: "Anderes Symptom")
        }
    }

    static func phaseName(_ phase: CyclePhase) -> String {
        switch phase {
        case .menstrual:  return loc("menstrual", de: "Menstruationsphase")
        case .follicular: return loc("follicular", de: "Follikelphase")
        case .ovulatory:  return loc("ovulatory", de: "Ovulationsphase")
        case .luteal:     return loc("luteal", de: "Lutealphase")
        }
    }
}
