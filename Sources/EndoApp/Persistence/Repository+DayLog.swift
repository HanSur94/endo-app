// The day-log half of `SwiftDataRepository`: symptoms, pain points, bleeding, the day note, deleting a
// day, and the bleeding / treatment-state reads the cycle summary uses (D-12).
import Foundation
import SwiftData

extension SwiftDataRepository {

    // MARK: - Phase 2 write seam (D-12)

    /// Free-text day-note length bound (T-02-07 DoS guard). Mirrors the
    /// `TerminologyStore.maxDisplayNameLength` pattern: a plain local string, no injection surface.
    /// A day note is a short jot, not a journal — bounded well under a paragraph so a pathological
    /// 500-char paste is truncated at the seam (the plan's behavior example).
    static let maxNoteLength = 280

    func upsertSymptom(type: SymptomType, severity: Int, on day: Date) throws {
        assertConsented()
        let clamped = Self.clampSeverity(severity)
        let readings = try symptomReadings(on: day)
        if let existing = readings.first(where: { $0.typeRaw == type.rawValue }) {
            existing.severity = clamped
        } else {
            context.insert(CurrentSchema.SymptomReading(
                occurredOn: dayStart(day),
                typeRaw: type.rawValue,
                severity: clamped,
                dayKey: key(day)))
        }
        try commit()
    }

    func removeSymptom(type: SymptomType, on day: Date) throws {
        assertConsented()
        for reading in try symptomReadings(on: day) where reading.typeRaw == type.rawValue {
            context.delete(reading)
        }
        try commit()
    }

    func setPainPoint(region: BodyRegion, severity: Int, on day: Date) throws {
        assertConsented()
        let clamped = Self.clampSeverity(severity)
        let points = try painPoints(on: day)
        if let existing = points.first(where: { $0.regionRaw == region.rawValue }) {
            existing.severity = clamped
        } else {
            context.insert(CurrentSchema.PainPoint(
                occurredOn: dayStart(day),
                regionRaw: region.rawValue,
                severity: clamped,
                dayKey: key(day)))
        }
        try commit()
    }

    func removePainPoint(region: BodyRegion, on day: Date) throws {
        assertConsented()
        for point in try painPoints(on: day) where point.regionRaw == region.rawValue {
            context.delete(point)
        }
        try commit()
    }

    func setBleeding(intensity: FlowIntensity?, clots: Bool, on day: Date) throws {
        assertConsented()
        let existing = try bleedingEvents(on: day)
        guard let intensity else {
            // Clear: remove every bleeding record for the day (no phantom record left behind).
            for event in existing { context.delete(event) }
            try commit()
            return
        }
        if let first = existing.first {
            first.flowRaw = intensity.rawValue
            first.clots = clots
            // Collapse any accidental duplicates onto a single record for the day.
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            context.insert(CurrentSchema.BleedingEvent(
                occurredAt: dayStart(day),
                flowRaw: intensity.rawValue,
                clots: clots,
                dayKey: key(day)))
        }
        try commit()
    }

    func setNote(_ text: String?, on day: Date) throws {
        assertConsented()
        // Bound the string at the seam (T-02-07) and collapse empty -> nil (T-01-05 pattern).
        let bounded: String? = {
            guard let text else { return nil }
            let clipped = String(text.prefix(Self.maxNoteLength))
            return clipped.isEmpty ? nil : clipped
        }()
        let entry = try dayEntry(on: day) ?? {
            let created = CurrentSchema.DayEntry(date: dayStart(day), dayKey: key(day))
            context.insert(created)
            return created
        }()
        entry.note = bounded
        try commit()
    }

    func deleteDay(_ day: Date) throws {
        assertConsented()
        for reading in try symptomReadings(on: day) { context.delete(reading) }
        for point in try painPoints(on: day) { context.delete(point) }
        for event in try bleedingEvents(on: day) { context.delete(event) }
        // Phase-3 factor rows (food/activity/sleep/meds-taken/stress/mood) are day-scoped too — delete
        // them so a deleted day leaves ZERO local orphans (DATA-04). An orphaned FactorReading would
        // otherwise survive and still mirror to the user's private CloudKit store after a delete.
        // Hard delete only (D-09/D-10 — no tombstone). NOT touched: Medication / TreatmentState
        // definitions, which are NOT day-scoped and must survive a day-delete.
        for reading in try factorReadings(on: day) { context.delete(reading) }
        for entry in try dayEntries(on: day) { context.delete(entry) }
        try commit()
    }

    // MARK: - Phase 2 value-snapshot reads (D-12)

    func bleedingDays() throws -> [BleedingDay] {
        assertConsented()
        let events = try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>())
        // A day "had flow" when it carries a decodable FlowIntensity. Bucket by day key and map
        // @Model rows -> the Sendable BleedingDay value snapshot (keep the result SwiftData-free).
        var keys = Set<String>()
        for event in events where FlowIntensity(raw: event.flowRaw) != nil {
            keys.insert(rowKey(event.dayKey, event.occurredAt))
        }
        return keys.sorted().map { BleedingDay(day: date(forKey: $0), hadFlow: true) }
    }

    // MARK: - No-cycle periods (CYCL-03, issue #28)
    //
    // The `TreatmentState` rows are an append-only log of mode changes. Read in time order they ARE the
    // history of no-cycle periods: a "suppressed" row starts a period on its day, the next row with any
    // other mode ends it (that row's day is the first natural day again). 1.1.0 only looked at the
    // latest row and applied it to the whole history; the rows it wrote already carry the day each
    // change was made, so no data needs converting: the period simply starts on that day.

    func isSuppressed() throws -> Bool {
        assertConsented()
        return try sortedTreatmentStates().last?.modeRaw == Self.suppressedMode
    }

    func setSuppressed(_ suppressed: Bool) throws {
        assertConsented()
        // Append a new first-class, timestamped TreatmentState (D-19). The newest row decides the
        // current mode, here and on a device still on 1.1.0, without mutating prior history.
        let now = Date.now
        context.insert(CurrentSchema.TreatmentState(
            startedAt: now,
            modeRaw: suppressed ? Self.suppressedMode : "naturallyCycling",
            dayKey: key(now)))
        try commit()
    }

    func noCyclePeriods() throws -> [NoCyclePeriod] {
        assertConsented()
        return NoCyclePeriod.periods(from: try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()),
                                     calendar: calendar)
    }

    /// Move the first day of the CURRENT (open-ended) no-cycle period to `day`, for a user who switches
    /// the mode on some time after their treatment began. The day is kept between the previous mode
    /// change and today. Does nothing when no period is open.
    func setCurrentNoCyclePeriodStart(_ day: Date) throws {
        assertConsented()
        let states = try sortedTreatmentStates()
        guard let period = try noCyclePeriods().last, period.endKey == nil,
              let opening = states.first(where: { $0.id == period.stateIDs.first }) else { return }
        let previous = states.last { $0.startedAt < opening.startedAt }
        // Never before the previous change (the order of the rows is the history), never in the future.
        var start = min(dayStart(day), dayStart(.now))
        if let previous { start = max(start, previous.startedAt.addingTimeInterval(1)) }
        opening.startedAt = start
        opening.dayKey = previous.map { max(key(start), rowKey($0.dayKey, $0.startedAt)) } ?? key(start)
        // Later "suppressed" rows of the same period (the mode switched on twice) stay as they are.
        try commit()
    }

    /// Remove a FINISHED no-cycle period: its days count as natural again. The rows that opened and
    /// closed it are deleted; every other period is untouched.
    func deleteNoCyclePeriod(_ period: NoCyclePeriod) throws {
        assertConsented()
        guard period.endKey != nil else { return }
        let ids = Set(period.stateIDs)
        for state in try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()) where ids.contains(state.id) {
            context.delete(state)
        }
        try commit()
    }

    static var suppressedMode: String { NoCyclePeriod.suppressedMode }

    /// Mode changes in the order they were made (ties broken by id so every device agrees).
    func sortedTreatmentStates() throws -> [CurrentSchema.TreatmentState] {
        NoCyclePeriod.sorted(try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()))
    }
}

/// One stretch of days without a natural cycle (issue #28), e.g. on continuous hormonal treatment.
/// Both ends are calendar days and both are inclusive; `endKey == nil` means it is still going on.
struct NoCyclePeriod: Equatable, Sendable, Identifiable {
    var startKey: String
    var endKey: String?
    /// The `TreatmentState` rows that form the period (the opening row first).
    var stateIDs: [UUID]
    /// The same days as dates in the device's time zone, for display and for the insights engine.
    var start: Date
    var end: Date?

    var id: String { startKey }

    func contains(dayKey: String) -> Bool {
        dayKey >= startKey && (endKey.map { dayKey <= $0 } ?? true)
    }

    static let suppressedMode = "suppressed"

    /// Mode changes in the order they were made (ties broken by id so every device agrees).
    static func sorted(_ states: [CurrentSchema.TreatmentState]) -> [CurrentSchema.TreatmentState] {
        states.sorted {
            $0.startedAt != $1.startedAt ? $0.startedAt < $1.startedAt : $0.id.uuidString < $1.id.uuidString
        }
    }

    /// The periods a history of mode changes describes, oldest first. Pure: views that observe the
    /// rows with `@Query` use it directly.
    static func periods(from states: [CurrentSchema.TreatmentState], calendar: Calendar = .current) -> [NoCyclePeriod] {
        func date(_ key: String) -> Date { DayKey.date(for: key, calendar: calendar) ?? .distantPast }
        var periods: [NoCyclePeriod] = []
        var open: (startKey: String, ids: [UUID])?
        for state in sorted(states) {
            let dayKey = DayKey.resolve(state.dayKey, fallback: state.startedAt, calendar: calendar)
            if state.modeRaw == suppressedMode {
                if open == nil { open = (dayKey, [state.id]) } else { open?.ids.append(state.id) }
            } else if let current = open {
                // The day the mode was switched back is the first natural day: the period ends the day
                // before. A period switched on and off on the same day covers no day and is left out.
                if let endKey = DayKey.key(dayKey, addingDays: -1), endKey >= current.startKey {
                    periods.append(NoCyclePeriod(
                        startKey: current.startKey, endKey: endKey, stateIDs: current.ids + [state.id],
                        start: date(current.startKey), end: date(endKey)))
                }
                open = nil
            }
        }
        if let current = open {
            periods.append(NoCyclePeriod(startKey: current.startKey, endKey: nil, stateIDs: current.ids,
                                         start: date(current.startKey), end: nil))
        }
        return periods
    }

    /// Whether the user is in a no-cycle period now (the latest mode change says "suppressed").
    static func isActive(_ states: [CurrentSchema.TreatmentState]) -> Bool {
        sorted(states).last?.modeRaw == suppressedMode
    }

    /// The bleeding days a cycle estimate may use: those AFTER the last no-cycle period that has
    /// ended. Bleeding during such a period is not a period of a natural cycle, and a cycle length
    /// measured across it would be meaningless, so the estimate starts over once it ends.
    static func daysForCycleEstimate(_ dayKeys: [String], periods: [NoCyclePeriod]) -> [String] {
        guard let lastEnd = periods.compactMap(\.endKey).max() else { return dayKeys }
        return dayKeys.filter { $0 > lastEnd }
    }
}
