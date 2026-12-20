// EndoInsights — suppression as periods of time, and the optional run context (GitHub issue #28).
//
// Foundation ONLY — NO SwiftData/SwiftUI/UIKit (SC1). Pure value types.
//
// BEFORE: the app stamped its CURRENT "no natural cycle" setting onto every historical day, and the
// engines read it as one global switch: recommendations and the flare card vanished entirely, while
// correlations still tested the bleeding target.
//
// NOW: suppression is a list of periods. ONE rule, the same in every engine:
//   A suppressed day carries no cycle or bleeding information. Its bleeding is not a period day, it lies
//   in no estimated phase window, it is left out of the bleeding target, and a trend window that touches
//   a suppression period shows no bleeding-frequency trend. Days outside every period keep the full
//   cycle analysis. Nothing else is gated: symptom trends, lifestyle associations, recommendations and
//   the flare card stay.
//
// TWO WAYS IN, both supported:
//   • `InsightsContext.suppression` — explicit periods (the source of truth when given).
//   • each `DaySnapshot.suppressed` flag — the old path. Neighbouring flagged snapshots form a period;
//     a flagged LAST snapshot means the period is still going on.
import Foundation

/// One stretch of time in which the user had no natural cycle (hormonal suppression / no-cycle mode).
/// `start` and `end` are calendar days and both are INCLUSIVE; `end == nil` means "still going on".
public struct SuppressionPeriod: Sendable, Equatable, Hashable {
    public let start: Date
    public let end: Date?

    public init(start: Date, end: Date? = nil) {
        self.start = start
        self.end = end
    }

    /// Build the periods from a history of mode changes (the app's append-only treatment states: the
    /// date a state began and whether it is "suppressed"). Order does not matter. The day a suppressed
    /// state begins is the first suppressed day; the day a later non-suppressed state begins is the
    /// first natural day again. Two changes on the same day: the later one in the list wins.
    public static func periods(
        fromChanges changes: [(date: Date, suppressed: Bool)],
        calendar: Calendar = .current
    ) -> [SuppressionPeriod] {
        // One state per day (last in input order wins), ascending by day.
        var stateByDay: [Date: Bool] = [:]
        for change in changes { stateByDay[calendar.startOfDay(for: change.date)] = change.suppressed }
        let days = stateByDay.keys.sorted()

        var periods: [SuppressionPeriod] = []
        var openStart: Date?
        for day in days {
            let suppressed = stateByDay[day] ?? false
            if suppressed {
                if openStart == nil { openStart = day }
            } else if let start = openStart {
                // The natural state begins on `day`, so the last suppressed day is the day before.
                let last = calendar.date(byAdding: .day, value: -1, to: day).map { calendar.startOfDay(for: $0) } ?? day
                if last >= start { periods.append(SuppressionPeriod(start: start, end: last)) }
                openStart = nil
            }
        }
        if let start = openStart { periods.append(SuppressionPeriod(start: start, end: nil)) }
        return periods
    }
}

/// Optional extra inputs for one engine run. Every field has a default, so fields can be added later
/// without breaking a caller.
public struct InsightsContext: Sendable, Equatable {
    /// `nil` (default): suppression is read from each snapshot's own `suppressed` flag.
    /// Non-nil: these periods are the source of truth and the per-day flags are ignored; `[]` means
    /// "never suppressed".
    public var suppression: [SuppressionPeriod]?
    /// Display names of the saved medications by id, for the per-medication cards. An id without a name
    /// is shown as "Medication 1", "Medication 2", … The name is put into the finished card AFTER the
    /// claims scan and is never analysed.
    public var medicationNames: [UUID: String]

    public init(suppression: [SuppressionPeriod]? = nil, medicationNames: [UUID: String] = [:]) {
        self.suppression = suppression
        self.medicationNames = medicationNames
    }
}

/// The normalised form every engine reads: merged day ranges, ascending.
struct Suppression: Equatable {

    /// `upper == nil` = still going on.
    struct Range: Equatable {
        let lower: Date
        let upper: Date?
    }

    let ranges: [Range]

    static let none = Suppression(ranges: [])

    var isEmpty: Bool { ranges.isEmpty }

    private init(ranges: [Range]) { self.ranges = ranges }

    /// From explicit periods. A period whose end lies before its start is dropped; overlapping and
    /// touching periods are merged.
    init(periods: [SuppressionPeriod], calendar: Calendar) {
        let raw: [Range] = periods.compactMap { period in
            let lower = calendar.startOfDay(for: period.start)
            let upper = period.end.map { calendar.startOfDay(for: $0) }
            if let upper, upper < lower { return nil }
            return Range(lower: lower, upper: upper)
        }.sorted { $0.lower < $1.lower }

        var merged: [Range] = []
        for range in raw {
            guard let last = merged.last else { merged.append(range); continue }
            // Still going on: it swallows everything later.
            guard let lastUpper = last.upper else { continue }
            let dayAfter = calendar.date(byAdding: .day, value: 1, to: lastUpper).map { calendar.startOfDay(for: $0) } ?? lastUpper
            if range.lower <= dayAfter {
                let upper: Date? = range.upper.map { max($0, lastUpper) }
                merged[merged.count - 1] = Range(lower: last.lower, upper: upper)
            } else {
                merged.append(range)
            }
        }
        self.ranges = merged
    }

    /// From the per-day flags (the old path): neighbouring flagged snapshots form one period — the
    /// unlogged days between them belong to it — and a flagged LAST snapshot leaves it open.
    init(flagsOf snapshots: [DaySnapshot], calendar: Calendar) {
        let byDay = Dictionary(
            snapshots.map { (calendar.startOfDay(for: $0.day), $0.suppressed) },
            uniquingKeysWith: { _, last in last })
        let days = byDay.keys.sorted()
        var ranges: [Range] = []
        var runStart: Date?
        var runLast: Date?
        for day in days {
            if byDay[day] == true {
                if runStart == nil { runStart = day }
                runLast = day
            } else if let start = runStart, let last = runLast {
                ranges.append(Range(lower: start, upper: last))
                runStart = nil
                runLast = nil
            }
        }
        if let start = runStart { ranges.append(Range(lower: start, upper: nil)) }
        self.ranges = ranges
    }

    /// The suppression a run uses: the explicit periods when given, else the per-day flags.
    static func resolve(_ explicit: Suppression?, snapshots: [DaySnapshot], calendar: Calendar) -> Suppression {
        explicit ?? Suppression(flagsOf: snapshots, calendar: calendar)
    }

    /// Is this calendar day inside a period?
    func contains(_ day: Date, calendar: Calendar) -> Bool {
        guard !ranges.isEmpty else { return false }
        let d = calendar.startOfDay(for: day)
        return ranges.contains { $0.lower <= d && ($0.upper.map { d <= $0 } ?? true) }
    }

    /// Does any period share at least one day with `lower ... upper` (both inclusive)?
    func intersects(from lower: Date, through upper: Date, calendar: Calendar) -> Bool {
        guard !ranges.isEmpty else { return false }
        let lo = calendar.startOfDay(for: lower), hi = calendar.startOfDay(for: upper)
        return ranges.contains { $0.lower <= hi && ($0.upper.map { lo <= $0 } ?? true) }
    }

    /// Is any day on or after `day` inside a period?
    func anyOnOrAfter(_ day: Date, calendar: Calendar) -> Bool {
        guard !ranges.isEmpty else { return false }
        let d = calendar.startOfDay(for: day)
        return ranges.contains { $0.upper.map { d <= $0 } ?? true }
    }
}
