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
            context.insert(SchemaV1.SymptomReading(
                occurredOn: Calendar.current.startOfDay(for: day),
                typeRaw: type.rawValue,
                severity: clamped))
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
            context.insert(SchemaV1.PainPoint(
                occurredOn: Calendar.current.startOfDay(for: day),
                regionRaw: region.rawValue,
                severity: clamped))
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
            context.insert(SchemaV1.BleedingEvent(
                occurredAt: Calendar.current.startOfDay(for: day),
                flowRaw: intensity.rawValue,
                clots: clots))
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
            let created = SchemaV1.DayEntry(date: Calendar.current.startOfDay(for: day))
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
        let cal = Calendar.current
        let events = try context.fetch(FetchDescriptor<SchemaV1.BleedingEvent>())
        // A day "had flow" when it carries a decodable FlowIntensity. Bucket by start-of-day and
        // map @Model rows -> the Sendable BleedingDay value snapshot (keep the result SwiftData-free).
        var byDay: [Date: Bool] = [:]
        for event in events where FlowIntensity(raw: event.flowRaw) != nil {
            let key = cal.startOfDay(for: event.occurredAt)
            byDay[key] = true
        }
        return byDay.keys.sorted().map { BleedingDay(day: $0, hadFlow: byDay[$0] ?? false) }
    }

    func isSuppressed() throws -> Bool {
        assertConsented()
        let states = try context.fetch(FetchDescriptor<SchemaV1.TreatmentState>())
        guard let latest = states.max(by: { $0.startedAt < $1.startedAt }) else { return false }
        return latest.modeRaw == "suppressed"
    }

    func setSuppressed(_ suppressed: Bool) throws {
        assertConsented()
        // Append a new first-class, timestamped TreatmentState (D-19). `isSuppressed()` reads the
        // latest by `startedAt`, so the newest write wins without mutating prior history.
        context.insert(SchemaV1.TreatmentState(
            startedAt: .now,
            modeRaw: suppressed ? "suppressed" : "naturallyCycling"))
        try commit()
    }
}
