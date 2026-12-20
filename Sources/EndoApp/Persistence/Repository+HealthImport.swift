// The Health import store in `SwiftDataRepository` (DATA-05): one LOCAL row per day and domain
// (issues #40/#41) and the per-day `ImportedSignals` the snapshot merge reads. Imported values never
// change manually logged rows (D-01), and they are never synced: each device imports from its own
// Apple Health.
import Foundation
import SwiftData
import EndoInsights

extension SwiftDataRepository {

    /// The imported rows of the calendar day `day` (at most one per domain).
    func importedDays(on day: Date) throws -> [LocalSchema.HealthDayRecord] {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read.
        let key = key(day)
        return try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>(
            predicate: #Predicate { $0.dayKey == key }))
    }

    /// Every imported row, grouped by day key.
    func importedDaysByKey() throws -> [String: [LocalSchema.HealthDayRecord]] {
        Dictionary(grouping: try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>()), by: \.dayKey)
    }

    /// Replace the stored days of `domain` inside the inclusive key `range` with `days`: a day in the
    /// range that is not in `days` is removed (its samples are gone from Health), a changed day is
    /// updated in place, an unchanged day is not written at all. Days outside the range are untouched.
    /// One lookup table is built for the whole batch and everything is saved once; if anything throws,
    /// nothing is kept. Returns whether the store changed.
    @discardableResult
    func replaceImportedDays(domain: HealthDomain, in range: ClosedRange<String>, with days: [ImportedDayValue]) throws -> Bool {
        assertConsented()
        do {
            let domainRaw = domain.rawValue
            let stored = try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>(
                predicate: #Predicate { $0.domainRaw == domainRaw }))
            var rowsByKey: [String: LocalSchema.HealthDayRecord] = [:]
            var changed = false
            for row in stored where range.contains(row.dayKey) {
                if rowsByKey[row.dayKey] == nil {
                    rowsByKey[row.dayKey] = row
                } else {
                    local.delete(row)   // never more than one row per day and domain
                    changed = true
                }
            }
            var kept = Set<String>()
            for value in days where value.domain == domain && range.contains(value.dayKey) {
                guard kept.insert(value.dayKey).inserted else { continue }
                if let row = rowsByKey[value.dayKey] {
                    if Self.apply(value.payload, to: row) { changed = true }
                } else {
                    let row = LocalSchema.HealthDayRecord(dayKey: value.dayKey, domainRaw: domainRaw)
                    Self.apply(value.payload, to: row)
                    local.insert(row)
                    changed = true
                }
            }
            for (key, row) in rowsByKey where !kept.contains(key) {
                local.delete(row)
                changed = true
            }
            if changed { try local.save() }
            return changed
        } catch {
            local.rollback()
            throw error
        }
    }

    /// Write a day's value onto its row. Returns whether the row's values changed (an unchanged day is
    /// not rewritten).
    @discardableResult
    private static func apply(_ payload: ImportedPayload, to row: LocalSchema.HealthDayRecord) -> Bool {
        var flowRaw: String?, sleepHours: Double?, activityTypeRaw: String?, activityMinutes: Double?, ateThatDay: Bool?
        switch payload {
        case let .cycle(raw):             flowRaw = raw
        case let .sleep(hours):           sleepHours = hours
        case let .workout(type, minutes): activityTypeRaw = type.rawValue; activityMinutes = minutes
        case let .nutrition(ate):         ateThatDay = ate
        }
        func same(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): return true
            case let (a?, b?): return abs(a - b) < 0.000_1
            default: return false
            }
        }
        guard row.flowRaw != flowRaw || !same(row.sleepHours, sleepHours) || row.activityTypeRaw != activityTypeRaw
                || !same(row.activityMinutes, activityMinutes) || row.ateThatDay != ateThatDay else { return false }
        row.flowRaw = flowRaw
        row.sleepHours = sleepHours
        row.activityTypeRaw = activityTypeRaw
        row.activityMinutes = activityMinutes
        row.ateThatDay = ateThatDay
        row.updatedAt = .now
        return true
    }

    /// The decoded, package-facing imported signals for ONE day, from that day's rows (one per domain,
    /// already aggregated by `HealthDayAggregation`). This is the imported HALF of the manual-wins
    /// merge: `makeDaySnapshot` uses each field ONLY where the manual value is absent (D-02).
    /// Defensive decode throughout (unknown raws → the enum's fallback; nil stays nil — never 0).
    struct ImportedSignals {
        var flow: EndoInsights.FlowIntensity?
        var sleepHours: Double?
        var sleepQuality: EndoInsights.SleepQuality?
        var activityType: EndoInsights.ActivityType?
        var activityMinutes: Double?
        /// Nutrition presence (D-16). `true` ⇒ an "ate that day" food-presence signal exists.
        var ateThatDay: Bool?

        init(rows: [LocalSchema.HealthDayRecord]) {
            for row in rows {
                switch HealthDomain(rawValue: row.domainRaw) {
                case .cycle:
                    // nil/unknown flow raw → nil (never fabricated), mirroring FlowIntensity(raw:).
                    flow = EndoInsights.FlowIntensity(raw: row.flowRaw)
                case .sleep:
                    sleepHours = row.sleepHours
                case .workouts:
                    activityType = row.activityTypeRaw.map { EndoInsights.ActivityType(raw: $0) }
                    activityMinutes = row.activityMinutes
                case .nutrition:
                    ateThatDay = row.ateThatDay
                case .none:
                    continue   // unknown/corrupt domain raw → contribute nothing (defensive, never crash).
                }
            }
            // The coarse band comes from the night's total, with the thresholds of `HealthSampleMapping`.
            sleepQuality = sleepHours.flatMap {
                EndoInsights.SleepQuality(raw: HealthSampleMapping.sleepQuality(forAsleepHours: $0).rawValue)
            }
        }
    }
}
