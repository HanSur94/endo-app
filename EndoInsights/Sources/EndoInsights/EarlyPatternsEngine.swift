// EndoInsights — descriptive cards for the first weeks (GitHub issue #25).
//
// Foundation ONLY. Pure: value in, value out, `today` and `calendar` injected.
//
// The tested findings (cycle phase, possible associations) need weeks of data. These three cards need
// no test, because they only describe what was logged:
//   • the personal baseline of a symptom ("your usual severity is around 4"),
//   • the weekday with the highest and the lowest average so far,
//   • what changed against the period before, in one card.
// Each says how many days it rests on. None compares against a threshold of significance, so none is
// worded as a finding about what goes with what.
import Foundation

/// Signal keys of the overview cards, so a host can place them first without repeating the strings.
public enum InsightSignal {
    public static let changes = "summary.changes"
    static let baselineSuffix = ".baseline"
    static let weekdaySuffix = ".weekday"

    /// `true` for the cards that sum up a symptom or a period (baseline, weekday, what changed).
    public static func isOverview(_ signalKey: String) -> Bool {
        signalKey == changes || signalKey.hasSuffix(baselineSuffix) || signalKey.hasSuffix(weekdaySuffix)
    }
}

enum EarlyPatternsEngine {

    /// Severity readings a symptom needs before its usual level is described.
    static let baselineMinReadings = 7
    /// The baseline is described for the symptoms logged most, not for every one.
    static let baselineSymptomLimit = 2
    /// Severity readings needed before weekdays are compared (two full weeks).
    static let weekdayMinReadings = 14
    /// Readings a weekday needs to take part in the comparison.
    static let weekdayMinPerDay = 2
    /// Weekdays that must take part, so "highest" and "lowest" are picked from more than a pair.
    static let weekdayMinDays = 3
    /// The highest and lowest weekday must differ by at least this many points, or nothing is said.
    static let weekdayMinSpread = 1.0
    /// From this many readings on both named weekdays the card is no longer "low".
    static let weekdayMediumReadings = 8
    /// Readings a symptom needs in BOTH periods to be compared.
    static let changeMinReadings = 3
    /// The biggest changes are named; the rest is summed up.
    static let changeLimit = 3

    static func insights(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current
    ) -> [Insight] {
        // One snapshot per day, in day order (the same defence as CorrelationEngine).
        let snapshots = Dictionary(rawSnapshots.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            .values
            .sorted { $0.day < $1.day }
        let today0 = calendar.startOfDay(for: today)

        var out: [Insight] = []
        if let changes = changesCard(snapshots, today0: today0, calendar: calendar) { out.append(changes) }

        // Symptoms by number of severity readings, most first.
        let ranked = SymptomType.allCases
            .map { (type: $0, readings: readings(snapshots, type: $0)) }
            .filter { !$0.readings.isEmpty }
            .sorted { a, b in
                a.readings.count != b.readings.count
                    ? a.readings.count > b.readings.count
                    : a.type.rawValue < b.type.rawValue
            }

        for entry in ranked.prefix(baselineSymptomLimit) where entry.readings.count >= baselineMinReadings {
            out.append(baselineCard(type: entry.type, readings: entry.readings))
        }
        if let top = ranked.first, let weekday = weekdayCard(type: top.type, readings: top.readings, calendar: calendar) {
            out.append(weekday)
        }
        return out
    }

    /// The day's severity for one symptom, as `TrendsEngine` reads it (a symptom without severity is skipped).
    private static func readings(_ snapshots: [DaySnapshot], type: SymptomType) -> [(day: Date, value: Int)] {
        snapshots.compactMap { snap in
            guard let severity = snap.symptoms.first(where: { $0.type == type })?.severity else { return nil }
            return (snap.day, severity)
        }
    }

    // MARK: - Personal baseline

    private static func baselineCard(type: SymptomType, readings: [(day: Date, value: Int)]) -> Insight {
        let label = TrendsEngine.displayName(type)
        let sorted = readings.map(\.value).sorted()
        let n = sorted.count
        // Lower median and nearest-rank quartiles: whole numbers that were actually logged.
        let median = sorted[(n - 1) / 2]
        let lowerQuartile = sorted[(n - 1) / 4]
        let upperQuartile = sorted[(3 * (n - 1)) / 4]
        return Insight.derived(
            kind: .trend, window: .allTime, signalKey: "symptom.\(type.rawValue)\(InsightSignal.baselineSuffix)",
            headline: loc(
                "\(label): your usual severity is around \(median)",
                de: "\(label): deine übliche Stärke liegt bei etwa \(median)"),
            detail: loc(
                "Across \(n) logged days, half of your readings were between \(lowerQuartile) and \(upperQuartile); "
                    + "the lowest was \(sorted[0]) and the highest \(sorted[n - 1]).",
                de: "Über \(n) eingetragene Tage lag die Hälfte deiner Werte zwischen \(lowerQuartile) und \(upperQuartile); "
                    + "der niedrigste war \(sorted[0]), der höchste \(sorted[n - 1])."),
            confidence: TrendsEngine.confidence(forLoggedDays: n),
            points: readings.map { InsightPoint(date: $0.day, value: Double($0.value)) },
            sampleSize: n)
    }

    // MARK: - Highest and lowest weekday

    private static func weekdayCard(
        type: SymptomType, readings: [(day: Date, value: Int)], calendar: Calendar
    ) -> Insight? {
        guard readings.count >= weekdayMinReadings else { return nil }
        // Monday = 0 … Sunday = 6, whatever the calendar's first weekday is.
        var byWeekday: [Int: [Double]] = [:]
        for reading in readings {
            let index = (calendar.component(.weekday, from: reading.day) + 5) % 7
            byWeekday[index, default: []].append(Double(reading.value))
        }
        let means = (0..<7).compactMap { index -> (index: Int, mean: Double, count: Int)? in
            guard let values = byWeekday[index], values.count >= weekdayMinPerDay,
                  let mean = TrendsEngine.average(values) else { return nil }
            return (index, mean, values.count)
        }
        guard means.count >= weekdayMinDays else { return nil }
        // Ties go to the earlier weekday, so the card does not flip between recomputes.
        var highest = means[0], lowest = means[0]
        for entry in means.dropFirst() {
            if entry.mean > highest.mean { highest = entry }
            if entry.mean < lowest.mean { lowest = entry }
        }
        guard highest.mean - lowest.mean >= weekdayMinSpread else { return nil }

        let label = TrendsEngine.displayName(type)
        let high = TrendsEngine.format(highest.mean), low = TrendsEngine.format(lowest.mean)
        return Insight.derived(
            kind: .trend, window: .allTime, signalKey: "symptom.\(type.rawValue)\(InsightSignal.weekdaySuffix)",
            headline: loc(
                "\(label): highest on \(weekdaysEN[highest.index]), lowest on \(weekdaysEN[lowest.index]) so far",
                de: "\(label): bisher \(weekdayAdverbsDE[highest.index]) am stärksten, \(weekdayAdverbsDE[lowest.index]) am schwächsten"),
            detail: loc(
                "Average severity was \(high) across \(highest.count) \(weekdaysEN[highest.index]) and \(low) across "
                    + "\(lowest.count) \(weekdaysEN[lowest.index]). With this few days per weekday, the order can change as you log more.",
                de: "Die Stärke lag im Schnitt bei \(high) an \(highest.count) \(weekdaysDativeDE[highest.index]) und bei \(low) an "
                    + "\(lowest.count) \(weekdaysDativeDE[lowest.index]). Bei so wenigen Tagen je Wochentag kann sich die Reihenfolge noch ändern."),
            confidence: min(highest.count, lowest.count) >= weekdayMediumReadings ? .medium : .low,
            points: [],
            sampleSize: readings.count)
    }

    private static let weekdaysEN = ["Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays", "Sundays"]
    private static let weekdayAdverbsDE = ["montags", "dienstags", "mittwochs", "donnerstags", "freitags", "samstags", "sonntags"]
    private static let weekdaysDativeDE = ["Montagen", "Dienstagen", "Mittwochen", "Donnerstagen", "Freitagen", "Samstagen", "Sonntagen"]

    // MARK: - What changed against the period before

    /// One card for the last 30 days against the 30 before; with too little history for that, the last 7
    /// against the 7 before. `nil` when no symptom has enough readings in both periods.
    private static func changesCard(_ snapshots: [DaySnapshot], today0: Date, calendar: Calendar) -> Insight? {
        for window in [TrendWindow.last30, .last7] {
            let recent = TrendsEngine.bucket(snapshots, window: window, endingAt: today0, calendar: calendar)
            guard let prior = TrendsEngine.priorBucket(snapshots, window: window, endingAt: today0, calendar: calendar),
                  let length = TrendsEngine.windowLength(window) else { continue }

            struct Compared { let type: SymptomType; let recent: Double; let prior: Double; let readings: Int }
            let compared: [Compared] = SymptomType.allCases.compactMap { type in
                let now = readings(recent, type: type), before = readings(prior, type: type)
                guard now.count >= changeMinReadings, before.count >= changeMinReadings,
                      let nowMean = TrendsEngine.average(now.map { Double($0.value) }),
                      let beforeMean = TrendsEngine.average(before.map { Double($0.value) }) else { return nil }
                return Compared(type: type, recent: nowMean, prior: beforeMean, readings: min(now.count, before.count))
            }
            guard !compared.isEmpty else { continue }

            let changed = compared
                .filter { abs($0.recent - $0.prior) > TrendsEngine.directionBand }
                .sorted { a, b in
                    let da = abs(a.recent - a.prior), db = abs(b.recent - b.prior)
                    return da != db ? da > db : a.type.rawValue < b.type.rawValue
                }
                .prefix(changeLimit)

            let headline: String
            var detail: String
            if changed.isEmpty {
                headline = loc(
                    "The last \(length) days looked much like the \(length) days before",
                    de: "Die letzten \(length) Tage waren ähnlich wie die \(length) Tage davor")
                detail = compared.count == 1
                    ? loc("Average severity for the one symptom you logged in both periods stayed within half a point.",
                          de: "Bei dem einen Symptom, das du in beiden Zeiträumen eingetragen hast, blieb die Stärke im Schnitt innerhalb eines halben Punkts.")
                    : loc("Average severity for the \(compared.count) symptoms you logged in both periods stayed within half a point.",
                          de: "Bei den \(compared.count) Symptomen, die du in beiden Zeiträumen eingetragen hast, blieb die Stärke im Schnitt innerhalb eines halben Punkts.")
            } else {
                headline = loc(
                    "What changed \(TrendsEngine.windowPhrase(window))",
                    de: "Was sich \(TrendsEngine.windowPhrase(window)) verändert hat")
                detail = changed.map { entry in
                    let label = TrendsEngine.displayName(entry.type)
                    let now = TrendsEngine.format(entry.recent), before = TrendsEngine.format(entry.prior)
                    return entry.recent > entry.prior
                        ? loc("\(label) severity averaged \(now), up from \(before).", de: "\(label): Stärke im Schnitt \(now), vorher \(before).")
                        : loc("\(label) severity averaged \(now), down from \(before).", de: "\(label): Stärke im Schnitt \(now), vorher \(before).")
                }.joined(separator: " ")
                if compared.count > changed.count {
                    detail += loc(
                        " The other severities you logged in both periods stayed about the same.",
                        de: " Die übrigen Stärken, die du in beiden Zeiträumen eingetragen hast, blieben etwa gleich.")
                }
            }
            return Insight.derived(
                kind: .trend, window: window, signalKey: InsightSignal.changes,
                headline: headline, detail: detail,
                confidence: TrendsEngine.confidence(forLoggedDays: compared.map(\.readings).min() ?? 0),
                points: [],
                sampleSize: recent.count)
        }
        return nil
    }
}
