// EndoInsights — the pure, deterministic descriptive-trends engine (Phase 5, INST-01 / SC2).
//
// Foundation ONLY — NO `import SwiftData`, NO `import SwiftUI` (SC1; the BoundaryLint is the proof).
// Mirrors `CycleMath`'s template exactly: an `enum` namespace, an INJECTED `today` + `calendar` (never
// `Date.now`/`Date()` inside), pure helpers, and `Equatable` `Insight` outputs. Same inputs + same
// injected `today` → an equal `[Insight]`.
//
// HONESTY (D-03/D-08/D-16, the endo pitfalls):
//   • absence ≠ 0 — a nil reading is EXCLUDED from a mean's denominator, never summed as 0.
//   • no phantom cycle — the bleeding trend is GATED on `!suppressed && bleedingDayCount >= 1`
//     (mirrors `CycleMath.summarize`'s `if isSuppressed { return .suppressed }` short-circuit — SC3).
//   • no false precision — below the per-trend `minLoggedDays` threshold the engine NEVER emits a
//     misleading trend (D-08). For symptom FREQUENCY specifically it surfaces an explicit "not enough
//     data yet" Insight; every other sub-threshold path (severity/stress/mood/sleep/bleeding means &
//     frequencies) stays HONESTLY SILENT — silence is not a false trend. This scoping is deliberate:
//     "not enough data yet" is emitted ONLY for symptom frequency, the one family where users actively
//     mark a checklist and an empty result would otherwise read as "asked and answered no". (WR-03.)
//   • descriptive, non-causal copy — no "trigger/causes/cause/will" (D-16); the FORMAL
//     confidence-gating/withholding honesty layer is Phase 6, not here.
import Foundation

/// Pure descriptive-trends engine. No store, no UI, no I/O, no logging — value-in/value-out.
///
/// Package-INTERNAL (Phase 6, D-13): `InsightsEngine` is the single public producer; this is composed
/// behind it + the `HonestyGate`. Tests reach it via `@testable import EndoInsights` (Pitfall 4: zero
/// external call sites, so the demotion breaks nothing).
enum TrendsEngine {

    // MARK: - Tunable, unit-asserted constants (no buried magic numbers — D-08).

    /// Minimum logged days for a signal in a window before a confident trend is emitted. Below this the
    /// engine emits an explicit "not enough data" Insight (mirrors `CycleMath`'s "≥ 2 cycles" spirit).
    public static let minLoggedDays = 3

    /// The half-band (in the signal's units) within which a recent-vs-prior delta reads as "steady",
    /// avoiding false precision on tiny movements.
    public static let directionBand = 0.5

    /// The band as a share of the scale (GitHub issue #27): 5% of the range, so the 0…10 scales keep
    /// 0.5 and the 1…5 mood scale gets 0.2. The same ±0.5 on a scale of four points hid every change
    /// smaller than an eighth of the whole scale.
    static let directionBandShare = 0.05
    /// The range of a symptom severity and of stress (0…10).
    static let tenPointScaleRange = 10.0
    /// The range of the mood scale (1…5).
    static let moodScaleRange = 4.0

    static func directionBand(forScaleRange range: Double) -> Double { range * directionBandShare }

    // MARK: - The single public entry point (mirrors CycleMath.summarize).

    /// Descriptive trends over the 7/30/90-day + all-time windows anchored on absolute calendar dates
    /// ending at the injected `today` (NOT cycle phase — that is Phase 6).
    ///
    /// - Parameters:
    ///   - snapshots: the per-day value snapshots (order-independent).
    ///   - today: injected reference date (never read from the clock inside) → deterministic.
    ///   - calendar: injected calendar for day-bucketing (defaults to `.current`).
    public static func trends(
        from snapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current,
        suppression explicit: Suppression? = nil
    ) -> [Insight] {
        let today0 = calendar.startOfDay(for: today)
        let suppression = Suppression.resolve(explicit, snapshots: snapshots, calendar: calendar)
        var out: [Insight] = []

        for window in TrendWindow.allCases {
            let recent = bucket(snapshots, window: window, endingAt: today0, calendar: calendar)
            // The immediately-prior equal-length window (nil for allTime → no direction).
            let prior = priorBucket(snapshots, window: window, endingAt: today0, calendar: calendar)

            out += symptomTrends(recent: recent, prior: prior, window: window)
            out += factorTrends(recent: recent, prior: prior, window: window)
            // Issue #28: a window that touches a suppression period shows no bleeding trend; a window
            // that lies entirely outside every period does.
            let windowStart = windowLength(window)
                .flatMap { calendar.date(byAdding: .day, value: -($0 - 1), to: today0) }
                ?? recent.map { calendar.startOfDay(for: $0.day) }.min()
            let touchesSuppression = windowStart.map {
                suppression.intersects(from: min($0, today0), through: today0, calendar: calendar)
            } ?? false
            out += bleedingTrend(recent: recent, window: window, touchesSuppression: touchesSuppression)
        }
        return out
    }

    // MARK: - Window bucketing (DST-safe day math — never epoch arithmetic).

    /// The snapshots whose `day` falls in `[end-(N-1) … end]` inclusive (allTime = everything).
    static func bucket(
        _ snapshots: [DaySnapshot],
        window: TrendWindow,
        endingAt end0: Date,
        calendar: Calendar
    ) -> [DaySnapshot] {
        guard let n = windowLength(window) else { return snapshots }
        let start0 = calendar.date(byAdding: .day, value: -(n - 1), to: end0)!
        return snapshots.filter { snap in
            let d = calendar.startOfDay(for: snap.day)
            return d >= start0 && d <= end0
        }
    }

    /// The immediately-prior equal-length window `[end-(2N-1) … end-N]`; nil for allTime.
    static func priorBucket(
        _ snapshots: [DaySnapshot],
        window: TrendWindow,
        endingAt end0: Date,
        calendar: Calendar
    ) -> [DaySnapshot]? {
        guard let n = windowLength(window) else { return nil }
        let priorEnd = calendar.date(byAdding: .day, value: -n, to: end0)!
        let priorStart = calendar.date(byAdding: .day, value: -(2 * n - 1), to: end0)!
        return snapshots.filter { snap in
            let d = calendar.startOfDay(for: snap.day)
            return d >= priorStart && d <= priorEnd
        }
    }

    /// Day-length of a finite window; nil for `.allTime`.
    static func windowLength(_ window: TrendWindow) -> Int? {
        switch window {
        case .last7:  return 7
        case .last30: return 30
        case .last90: return 90
        case .allTime: return nil
        }
    }

    // MARK: - Per-symptom severity mean + frequency (D-05/D-07).

    static func symptomTrends(recent: [DaySnapshot], prior: [DaySnapshot]?, window: TrendWindow) -> [Insight] {
        let typesLogged = Set(recent.flatMap { $0.symptoms.map(\.type) })
        var out: [Insight] = []
        let daysWithAnyLog = recent.count

        for type in typesLogged.sorted(by: { $0.rawValue < $1.rawValue }) {
            let label = displayName(type)
            let daysPresent = recent.filter { $0.symptoms.contains { $0.type == type } }.count

            // --- Frequency trend (days-present / days-with-any-log) ---
            // Gated on enough TRACKED days in the window (days-with-any-log), so a legitimate "2 of 4"
            // frequency emits, while a window with too little data overall surfaces "not enough data".
            if daysWithAnyLog >= minLoggedDays {
                out.append(Insight.derived(
                    kind: .trend, window: window, signalKey: "symptom.\(type.rawValue).frequency",
                    // WR-02: the denominator is "days you logged ANYTHING", not "days you considered this
                    // symptom" — say so explicitly so the ratio is never misread as a per-symptom
                    // adherence rate (which would understate frequency on days you only logged elsewhere).
                    headline: loc(
                        "\(label) logged on \(daysPresent) of \(daysWithAnyLog) days you tracked anything",
                        de: "\(label): an \(daysPresent) von \(daysWithAnyLog) Tagen mit Einträgen eingetragen"),
                    detail: loc(
                        "You logged \(label.lowercased()) on \(daysPresent) of the \(daysWithAnyLog) days you tracked anything \(windowPhrase(window)).",
                        de: "\(windowLead(window)) hast du \(label) an \(daysPresent) von \(daysWithAnyLog) Tagen mit Einträgen eingetragen."),
                    confidence: confidence(forLoggedDays: daysPresent),
                    points: frequencyPoints(recent, predicate: { $0.symptoms.contains { $0.type == type } }),
                    // sampleSize = the days-with-any-log this trend self-gated on (>= minLoggedDays == 3 ==
                    // minSample(.trend)), so the gate's min-sample floor never re-drops a valid trend (no-regression).
                    sampleSize: daysWithAnyLog
                ))
            } else {
                out.append(notEnoughData(signal: "symptom.\(type.rawValue).frequency",
                                         label: label, window: window, loggedDays: daysWithAnyLog))
            }

            // --- Severity-mean trend (nil severities excluded from the denominator) ---
            let severities = recent.compactMap { snap in
                snap.symptoms.first { $0.type == type }?.severity
            }.map(Double.init)
            if severities.count >= minLoggedDays {
                let mean = average(severities)!
                let dir = direction(
                    recentMean: mean,
                    priorMean: prior.flatMap { meanSeverity($0, type: type) },
                    window: window
                )
                out.append(Insight.derived(
                    kind: .trend, window: window, signalKey: "symptom.\(type.rawValue).severity",
                    headline: loc(
                        "\(label) severity averaged \(format(mean)) \(windowPhrase(window))",
                        de: "\(label): Stärke im Schnitt \(format(mean)) \(windowPhrase(window))"),
                    detail: loc(
                        "Average logged \(label.lowercased()) severity was \(format(mean))\(directionPhrase(dir, window: window)).",
                        de: "\(label): Die eingetragene Stärke lag im Schnitt bei \(format(mean))\(directionPhrase(dir, window: window))."),
                    confidence: confidence(forLoggedDays: severities.count),
                    // WR-04: `points` is the HONEST per-day reading series only. We do NOT splice the
                    // window mean in as a trailing point — that would collide on the latest tracked
                    // day's x-value with the real daily reading (a duplicate x / vertical discontinuity
                    // in the Phase 8 chart) and blur a summary statistic into the daily series. The mean
                    // already lives in the headline/detail. (Mirrors stress/mood, which return only their
                    // own series.)
                    points: severityPoints(recent, type: type),
                    // sampleSize = the count of non-nil severity readings this mean self-gated on (>= 3).
                    sampleSize: severities.count
                ))
            }
        }
        return out
    }

    // MARK: - Per-factor frequency + stress/mood means (D-05/D-07).

    static func factorTrends(recent: [DaySnapshot], prior: [DaySnapshot]?, window: TrendWindow) -> [Insight] {
        var out: [Insight] = []

        // Stress mean (nil excluded).
        if let stressInsight = scaleMeanTrend(
            recent: recent, prior: prior, window: window,
            value: { $0.stress.map(Double.init) }, label: loc("stress", de: "Stress"), signal: "factor.stress.mean",
            scaleRange: tenPointScaleRange) {
            out.append(stressInsight)
        }
        // Mood mean (nil excluded).
        if let moodInsight = scaleMeanTrend(
            recent: recent, prior: prior, window: window,
            value: { $0.mood.map(Double.init) }, label: loc("mood", de: "Stimmung"), signal: "factor.mood.mean",
            scaleRange: moodScaleRange) {
            out.append(moodInsight)
        }
        // Poor-sleep-day frequency (denominator = days sleep quality was logged).
        let sleepDays = recent.filter { $0.sleepQuality != nil }.count
        let poorDays = recent.filter { $0.sleepQuality == .poor }.count
        if sleepDays >= minLoggedDays && poorDays >= 1 {
            out.append(Insight.derived(
                kind: .trend, window: window, signalKey: "factor.sleep.poor.frequency",
                headline: loc(
                    "Poor sleep on \(poorDays) of \(sleepDays) logged sleep days",
                    de: "Schlechter Schlaf an \(poorDays) von \(sleepDays) Tagen mit Schlaf-Eintrag"),
                detail: loc(
                    "You rated sleep poor on \(poorDays) of the \(sleepDays) days you logged sleep \(windowPhrase(window)).",
                    de: "\(windowLead(window)) hast du deinen Schlaf an \(poorDays) von \(sleepDays) Tagen mit Schlaf-Eintrag als schlecht bewertet."),
                confidence: confidence(forLoggedDays: sleepDays),
                points: frequencyPoints(recent.filter { $0.sleepQuality != nil }, predicate: { $0.sleepQuality == .poor }),
                // sampleSize = the days sleep quality was logged this frequency self-gated on (>= 3).
                sampleSize: sleepDays))
        }
        return out
    }

    static func scaleMeanTrend(
        recent: [DaySnapshot], prior: [DaySnapshot]?, window: TrendWindow,
        value: (DaySnapshot) -> Double?, label: String, signal: String,
        scaleRange: Double = tenPointScaleRange
    ) -> Insight? {
        let readings = recent.compactMap(value)
        guard readings.count >= minLoggedDays else { return nil }
        let mean = average(readings)!
        let priorMean = prior.map { $0.compactMap(value) }.flatMap { $0.isEmpty ? nil : average($0) }
        let dir = direction(
            recentMean: mean, priorMean: priorMean, window: window, band: directionBand(forScaleRange: scaleRange))
        return Insight.derived(
            kind: .trend, window: window, signalKey: signal,
            headline: loc(
                "\(label.capitalized) averaged \(format(mean)) \(windowPhrase(window))",
                de: "\(label) im Schnitt \(format(mean)) \(windowPhrase(window))"),
            detail: loc(
                "Average logged \(label) was \(format(mean))\(directionPhrase(dir, window: window)).",
                de: "\(label): Der eingetragene Durchschnitt lag bei \(format(mean))\(directionPhrase(dir, window: window))."),
            confidence: confidence(forLoggedDays: readings.count),
            points: [InsightPoint(date: lastDay(recent), value: mean)],
            // sampleSize = the count of non-nil readings this mean self-gated on (>= 3).
            sampleSize: readings.count)
    }

    // MARK: - Bleeding-day frequency, GATED on !suppressed && bleedingDayCount >= 1 (SC3).

    static func bleedingTrend(recent: [DaySnapshot], window: TrendWindow, touchesSuppression: Bool? = nil) -> [Insight] {
        // The suppressed short-circuit, mirroring CycleMath's `if isSuppressed`. If the window touches a
        // suppression period, OR there is no bleeding logged, emit NO bleeding/cycle trend (the
        // no-phantom proof). Called without `touchesSuppression`, the per-day flags decide.
        let anySuppressed = touchesSuppression ?? recent.contains { $0.suppressed }
        let bleedingDayCount = recent.filter { $0.flow != nil }.count
        guard !anySuppressed && bleedingDayCount >= 1 else { return [] }

        let total = recent.count
        return [Insight.derived(
            kind: .trend, window: window, signalKey: "bleeding.frequency",
            headline: loc(
                "Bleeding logged on \(bleedingDayCount) of \(total) days",
                de: "Blutung an \(bleedingDayCount) von \(total) Tagen eingetragen"),
            detail: loc(
                "You logged bleeding on \(bleedingDayCount) of the \(total) days you tracked \(windowPhrase(window)).",
                de: "\(windowLead(window)) hast du an \(bleedingDayCount) von \(total) Tagen mit Einträgen eine Blutung eingetragen."),
            confidence: confidence(forLoggedDays: bleedingDayCount),
            points: frequencyPoints(recent, predicate: { $0.flow != nil }),
            // sampleSize = the days tracked in this window this bleeding frequency self-gated on. A bleeding
            // trend can legitimately carry only 1–2 bleeding days, but `total` (days-with-any-log) is the
            // real denominator and is >= minSample(.trend) whenever a meaningful window exists; using
            // `total` keeps the gate from re-dropping a valid sparse bleeding trend (no-regression).
            sampleSize: total)]
    }

    // MARK: - "Not enough data" honesty Insight (D-08).

    static func notEnoughData(signal: String, label: String, window: TrendWindow, loggedDays: Int = 0) -> Insight {
        Insight.derived(
            kind: .trend, window: window, signalKey: "\(signal).insufficient",
            headline: loc(
                "\(label): not enough data yet",
                de: "\(label): noch nicht genug Daten"),
            detail: loc(
                "Not enough data yet to describe \(label.lowercased()) \(windowPhrase(window)) — keep logging.",
                de: "Noch nicht genug Daten, um \(label) \(windowPhrase(window)) zu beschreiben. Mit jedem weiteren Eintrag füllt sich das nach und nach."),
            confidence: .none,
            points: [],
            // The honest sub-threshold signal carries its actual (small) count. The typed
            // `isInsufficiencyNotice` marker — NOT the `.insufficient` signalKey suffix (WR-01) — is what
            // exempts it from BOTH the confidence floor and the min-sample drop in HonestyGate.
            sampleSize: loggedDays,
            isInsufficiencyNotice: true)
    }

    // MARK: - Pure helpers (each independently testable).

    /// Mean of a non-empty set of values; nil for an empty set (nil is NEVER coerced to 0).
    static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    static func meanSeverity(_ snapshots: [DaySnapshot], type: SymptomType) -> Double? {
        average(snapshots.compactMap { $0.symptoms.first { $0.type == type }?.severity }.map(Double.init))
    }

    /// A coarse, non-causal direction: `.up`/`.down`/`.steady` with a band to avoid false precision.
    /// `nil` prior (allTime) → `.none`.
    enum Direction { case up, down, steady, none }

    static func direction(
        recentMean: Double, priorMean: Double?, window: TrendWindow, band: Double = directionBand
    ) -> Direction {
        guard windowLength(window) != nil, let prior = priorMean else { return .none }
        let delta = recentMean - prior
        if delta > band { return .up }
        if delta < -band { return .down }
        return .steady
    }

    /// Descriptive, NON-CAUSAL, present/past-tense phrasing of a direction (no "trigger/cause/will").
    static func directionPhrase(_ dir: Direction, window: TrendWindow) -> String {
        switch dir {
        case .up:     return loc(", higher than the prior period", de: ", höher als im Zeitraum davor")
        case .down:   return loc(", lower than the prior period", de: ", niedriger als im Zeitraum davor")
        case .steady: return loc(", about the same as the prior period", de: ", etwa so wie im Zeitraum davor")
        case .none:   return ""   // allTime / no prior window → omit direction entirely
        }
    }

    static func confidence(forLoggedDays days: Int) -> InsightConfidence {
        switch days {
        case 0..<minLoggedDays: return .none
        case minLoggedDays..<7: return .low
        case 7..<14:            return .medium
        default:                return .high
        }
    }

    static func format(_ v: Double) -> String {
        locDecimal(v)
    }

    static func windowPhrase(_ window: TrendWindow) -> String {
        switch window {
        case .last7:  return loc("in the last 7 days", de: "in den letzten 7 Tagen")
        case .last30: return loc("in the last 30 days", de: "in den letzten 30 Tagen")
        case .last90: return loc("in the last 90 days", de: "in den letzten 90 Tagen")
        case .allTime: return loc("across all your logs", de: "über alle deine Einträge hinweg")
        }
    }

    /// The same window as the opening of a German sentence ("In den letzten 7 Tagen hast du …"). German
    /// puts the time first so the verb can follow it; English keeps `windowPhrase` at the end.
    static func windowLead(_ window: TrendWindow) -> String {
        switch window {
        case .last7:  return "In den letzten 7 Tagen"
        case .last30: return "In den letzten 30 Tagen"
        case .last90: return "In den letzten 90 Tagen"
        case .allTime: return "Über alle deine Einträge hinweg"
        }
    }

    static func displayName(_ type: SymptomType) -> String {
        switch type {
        case .pelvicPain:  return loc("Pelvic pain", de: "Unterleibsschmerzen")
        case .dysmenorrhea: return loc("Period pain", de: "Periodenschmerzen")
        case .dyspareunia: return loc("Painful sex", de: "Schmerzen beim Sex")
        case .giEndoBelly: return loc("Endo belly / GI", de: "Endo-Bauch / Verdauung")
        case .urinary:     return loc("Urinary symptoms", de: "Blasenbeschwerden")
        case .fatigue:     return loc("Fatigue", de: "Erschöpfung")
        case .brainFog:    return loc("Brain fog", de: "Gehirnnebel")
        case .lowMood:     return loc("Low mood", de: "Gedrückte Stimmung")
        case .headache:    return loc("Headache", de: "Kopfschmerzen")
        case .backLegPain: return loc("Back / leg pain", de: "Rücken- / Beinschmerzen")
        case .other:       return loc("Other symptom", de: "Anderes Symptom")
        }
    }

    static func lastDay(_ snapshots: [DaySnapshot]) -> Date {
        snapshots.map(\.day).max() ?? Date(timeIntervalSince1970: 0)
    }

    static func severityPoints(_ snapshots: [DaySnapshot], type: SymptomType) -> [InsightPoint] {
        snapshots
            .compactMap { snap -> InsightPoint? in
                guard let sev = snap.symptoms.first(where: { $0.type == type })?.severity else { return nil }
                return InsightPoint(date: snap.day, value: Double(sev))
            }
            .sorted { $0.date < $1.date }
    }

    static func frequencyPoints(_ snapshots: [DaySnapshot], predicate: (DaySnapshot) -> Bool) -> [InsightPoint] {
        snapshots
            .map { InsightPoint(date: $0.day, value: predicate($0) ? 1 : 0) }
            .sorted { $0.date < $1.date }
    }
}
