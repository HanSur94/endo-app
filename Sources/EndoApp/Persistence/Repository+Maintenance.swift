// Whole-store maintenance in `SwiftDataRepository`: erase everything (issue #31) and fold rows that
// say the same thing twice after a sync (issue #32).
import Foundation
import SwiftData

// MARK: - Erase all data (issue #31)

extension SwiftDataRepository {

    /// Delete every row of every table: entries, saved medications, treatment state, imported Health
    /// records, dismissed and cached insights. Rows are deleted one by one (not with a batch delete) so
    /// each deletion is recorded and, with iCloud sync on, carried to the user's iCloud and other devices.
    /// Nothing is saved if any step throws.
    func eraseAllData() throws {
        do {
            for row in try context.fetch(FetchDescriptor<SchemaV1.DayEntry>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.BleedingEvent>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.TreatmentState>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.SymptomReading>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.PainPoint>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.FactorReading>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.Medication>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.DismissedInsight>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.CachedInsight>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>()) { context.delete(row) }
            try commit()
        } catch {
            context.rollback()
            throw error
        }
    }
}

// MARK: - Duplicate collapse (issue #32)

extension SwiftDataRepository {

    /// Remove rows that say the same thing twice, and return how many were removed.
    ///
    /// CloudKit allows no uniqueness constraint, so logging the same day on two devices (or importing
    /// the same Health sample on both) leaves two rows after sync. Each group below is reduced to ONE
    /// survivor chosen by a rule that depends only on the rows themselves — the row carrying the most
    /// values, then the smallest `id` — so every device picks the same survivor and the stores converge
    /// instead of deleting each other's choice.
    ///
    /// Groups: symptom per day and type · pain point per day and region · bleeding per day · day entry
    /// per day · activity, sleep, stress and mood per day · other factor rows only when identical ·
    /// imported samples per HealthKit UUID.
    ///
    /// There is no "last edited" time on the rows, so when two devices logged DIFFERENT values for the
    /// same day the survivor is not necessarily the newer one.
    @discardableResult
    func collapseDuplicates(calendar: Calendar = .current) throws -> Int {
        var removed = 0
        func day(_ date: Date) -> TimeInterval { calendar.startOfDay(for: date).timeIntervalSince1970 }

        /// Keep the best row of each group, delete the rest. `weight` counts the values a row carries.
        func collapse<Row: PersistentModel>(
            _ rows: [Row], key: (Row) -> String?, weight: (Row) -> Int, id: (Row) -> UUID,
            merge: (_ survivor: Row, _ loser: Row) -> Void = { _, _ in }
        ) {
            var groups: [String: [Row]] = [:]
            for row in rows {
                if let k = key(row) { groups[k, default: []].append(row) }
            }
            for group in groups.values where group.count > 1 {
                let ordered = group.sorted {
                    let (a, b) = (weight($0), weight($1))
                    return a != b ? a > b : id($0).uuidString < id($1).uuidString
                }
                for loser in ordered.dropFirst() {
                    merge(ordered[0], loser)
                    context.delete(loser)
                    removed += 1
                }
            }
        }

        collapse(try context.fetch(FetchDescriptor<SchemaV1.SymptomReading>()),
                 key: { r in r.typeRaw.map { "\(day(r.occurredOn))|\($0)" } },
                 weight: { ($0.severity == nil ? 0 : 1) + ($0.note == nil ? 0 : 1) },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<SchemaV1.PainPoint>()),
                 key: { r in r.regionRaw.map { "\(day(r.occurredOn))|\($0)" } },
                 weight: { $0.severity == nil ? 0 : 1 },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<SchemaV1.BleedingEvent>()),
                 key: { "\(day($0.occurredAt))" },
                 weight: { ($0.flowRaw == nil ? 0 : 1) + ($0.clots == nil ? 0 : 1) + ($0.note == nil ? 0 : 1) },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<SchemaV1.DayEntry>()),
                 key: { "\(day($0.date))" },
                 weight: { $0.note == nil ? 0 : 1 },
                 id: \.id)

        let singlePerDay: Set<String> = [
            FactorKind.activity.rawValue, FactorKind.sleep.rawValue,
            FactorKind.stress.rawValue, FactorKind.mood.rawValue,
        ]
        collapse(try context.fetch(FetchDescriptor<SchemaV1.FactorReading>()),
                 key: { r in
                     guard let kind = r.kindRaw else { return nil }
                     if singlePerDay.contains(kind) { return "\(day(r.occurredOn))|\(kind)" }
                     // Many-per-day kinds (food, feelings, medication): only an identical row is a duplicate.
                     return "\(day(r.occurredOn))|\(kind)|\(r.valueRaw ?? "")|\(r.note ?? "")"
                 },
                 weight: { ($0.valueRaw == nil ? 0 : 1) + ($0.amount == nil ? 0 : 1) + ($0.level == nil ? 0 : 1) },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>()),
                 key: { $0.hkSampleUUID },
                 weight: { _ in 0 },
                 id: \.id)

        if removed > 0 { try commit() }
        return removed
    }
}
