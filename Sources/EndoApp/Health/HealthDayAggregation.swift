// Turning raw Health samples into ONE value per calendar day and domain (issue #40). Pure functions:
// Foundation only, no HealthKit, no store — unit-tested with synthetic samples.
//
//   • Sleep: asleep intervals of ALL sources are merged first (a watch and a phone reporting the same
//     night no longer add up), then counted for the day the night ENDS on. A "sleep day" runs from
//     18:00 of the evening before to 18:00 of the day itself, so a night that starts before midnight
//     and one that starts after it both belong to the wake-up day, and a short waking phase does not
//     split a night.
//   • Workouts: overlapping sessions are merged for the day's minutes; the type is that of the longest
//     single session. A workout counts for the day it starts on.
//   • Cycle: the heaviest flow reported for the day.
//   • Nutrition: presence only ("ate that day").
//
// The calendar decides where a day starts; pass one in the time zone the user is in now.
import Foundation

enum HealthDayAggregation {

    /// The hour at which a new "sleep day" begins: sleep from 18:00 on counts for the NEXT calendar day.
    static let sleepDayStartHour = 18

    /// One value per calendar day that has any sample of `domain`, ascending by day.
    static func days(_ domain: HealthDomain, from samples: [HealthSample], calendar: Calendar) -> [ImportedDayValue] {
        switch domain {
        case .cycle:     return cycleDays(samples, calendar: calendar)
        case .sleep:     return sleepDays(samples, calendar: calendar)
        case .workouts:  return workoutDays(samples, calendar: calendar)
        case .nutrition: return nutritionDays(samples, calendar: calendar)
        }
    }

    // MARK: - Intervals

    /// Merge overlapping or touching intervals into disjoint ones, ascending. Empty and negative
    /// intervals are dropped.
    static func mergedIntervals(_ intervals: [(start: Date, end: Date)]) -> [(start: Date, end: Date)] {
        var merged: [(start: Date, end: Date)] = []
        for interval in intervals.filter({ $0.end > $0.start }).sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1].end = max(last.end, interval.end)
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    // MARK: - Sleep

    /// The wake-up day an instant of sleep counts for: the calendar day, or the next one from 18:00 on.
    static func sleepDayKey(for instant: Date, calendar: Calendar) -> String {
        let key = DayKey.key(for: instant, calendar: calendar)
        guard calendar.component(.hour, from: instant) >= sleepDayStartHour else { return key }
        return DayKey.key(key, addingDays: 1) ?? key
    }

    /// The next 18:00 boundary strictly after `instant`.
    static func nextSleepDayBoundary(after instant: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: instant)
        for dayOffset in 0...2 {
            if let day = calendar.date(byAdding: .day, value: dayOffset, to: start),
               let boundary = calendar.date(bySettingHour: sleepDayStartHour, minute: 0, second: 0, of: day),
               boundary > instant {
                return boundary
            }
        }
        return instant.addingTimeInterval(86_400)   // unreachable for a real calendar
    }

    static func sleepDays(_ samples: [HealthSample], calendar: Calendar) -> [ImportedDayValue] {
        let asleep = samples.filter { $0.kind == .asleep }.map { (start: $0.start, end: $0.end) }
        var secondsByDay: [String: TimeInterval] = [:]
        for interval in mergedIntervals(asleep) {
            // Cut the interval at every 18:00 boundary it crosses; each piece counts for its sleep day.
            var cursor = interval.start
            while cursor < interval.end {
                let pieceEnd = min(interval.end, nextSleepDayBoundary(after: cursor, calendar: calendar))
                secondsByDay[sleepDayKey(for: cursor, calendar: calendar), default: 0] += pieceEnd.timeIntervalSince(cursor)
                cursor = pieceEnd
            }
        }
        return secondsByDay.keys.sorted().compactMap { key in
            let hours = (secondsByDay[key] ?? 0) / 3600
            // No asleep time is "nothing imported", never "0 hours asleep".
            guard hours > 0 else { return nil }
            return ImportedDayValue(dayKey: key, domain: .sleep, payload: .sleep(hours: hours))
        }
    }

    // MARK: - Workouts

    static func workoutDays(_ samples: [HealthSample], calendar: Calendar) -> [ImportedDayValue] {
        var byDay: [String: [(sample: HealthSample, type: ActivityType)]] = [:]
        for sample in samples {
            guard case let .workout(type) = sample.kind else { continue }
            byDay[DayKey.key(for: sample.start, calendar: calendar), default: []].append((sample, type))
        }
        return byDay.keys.sorted().compactMap { key in
            guard let sessions = byDay[key], !sessions.isEmpty else { return nil }
            let merged = mergedIntervals(sessions.map { (start: $0.sample.start, end: $0.sample.end) })
            let minutes = merged.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } / 60
            // The longest session names the day's activity; ties go to the earlier start, then the uuid,
            // so the result does not depend on the order HealthKit returns the samples in.
            let longest = sessions.max { a, b in
                let (da, db) = (a.sample.end.timeIntervalSince(a.sample.start), b.sample.end.timeIntervalSince(b.sample.start))
                if da != db { return da < db }
                if a.sample.start != b.sample.start { return a.sample.start > b.sample.start }
                return a.sample.uuid.uuidString > b.sample.uuid.uuidString
            }
            guard let longest else { return nil }
            return ImportedDayValue(dayKey: key, domain: .workouts,
                                    payload: .workout(type: longest.type, minutes: minutes))
        }
    }

    // MARK: - Cycle, nutrition

    static func cycleDays(_ samples: [HealthSample], calendar: Calendar) -> [ImportedDayValue] {
        let order = FlowIntensity.allCases   // spotting < light < medium < heavy
        var byDay: [String: FlowIntensity] = [:]
        for sample in samples {
            guard case let .flow(flow) = sample.kind else { continue }
            let key = DayKey.key(for: sample.start, calendar: calendar)
            if let current = byDay[key], (order.firstIndex(of: current) ?? 0) >= (order.firstIndex(of: flow) ?? 0) { continue }
            byDay[key] = flow
        }
        return byDay.keys.sorted().compactMap { key in
            byDay[key].map { ImportedDayValue(dayKey: key, domain: .cycle, payload: .cycle(flowRaw: $0.rawValue)) }
        }
    }

    static func nutritionDays(_ samples: [HealthSample], calendar: Calendar) -> [ImportedDayValue] {
        let keys = Set(samples.filter { $0.kind == .dietaryEnergy }.map { DayKey.key(for: $0.start, calendar: calendar) })
        return keys.sorted().map { ImportedDayValue(dayKey: $0, domain: .nutrition, payload: .nutrition(ateThatDay: true)) }
    }
}
