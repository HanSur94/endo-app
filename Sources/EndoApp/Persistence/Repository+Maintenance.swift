// Whole-store maintenance in `SwiftDataRepository`: erase everything (issue #31), fold rows that say
// the same thing twice after a sync (issue #32), give rows written by 1.1.0 their day key (issue #36)
// and remove the derived rows 1.1.0 kept in the synced store (issue #41).
import Foundation
import SwiftData

// MARK: - Erase all data (issue #31)

extension SwiftDataRepository {

    /// Delete every row of every table in BOTH stores: entries, saved medications, treatment state,
    /// imported Health records, dismissed and cached insights. Rows are deleted one by one (not with a batch delete) so
    /// each deletion is recorded and, with iCloud sync on, carried to the user's iCloud and other devices.
    /// Nothing is saved if any step throws.
    func eraseAllData() throws {
        do {
            for row in try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.Medication>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.DismissedInsight>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.CachedInsight>()) { context.delete(row) }
            for row in try context.fetch(FetchDescriptor<CurrentSchema.ImportedSample>()) { context.delete(row) }
            // The local store too: the insight cache and the imported Health days.
            for row in try local.fetch(FetchDescriptor<LocalSchema.InsightCacheEntry>()) { local.delete(row) }
            for row in try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>()) { local.delete(row) }
            try commit()
            try local.save()
        } catch {
            context.rollback()
            local.rollback()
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
    /// per day · activity, sleep, stress and mood per day · other factor rows only when identical.
    /// "Day" is the row's day key (issue #36). Imported Health days are not synced any more, so they
    /// cannot be duplicated by a sync (issue #41).
    ///
    /// There is no "last edited" time on the rows, so when two devices logged DIFFERENT values for the
    /// same day the survivor is not necessarily the newer one.
    @discardableResult
    func collapseDuplicates() throws -> Int {
        var removed = 0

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

        collapse(try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()),
                 key: { r in r.typeRaw.map { "\(rowKey(r.dayKey, r.occurredOn))|\($0)" } },
                 weight: { ($0.severity == nil ? 0 : 1) + ($0.note == nil ? 0 : 1) },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>()),
                 key: { r in r.regionRaw.map { "\(rowKey(r.dayKey, r.occurredOn))|\($0)" } },
                 weight: { $0.severity == nil ? 0 : 1 },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>()),
                 key: { rowKey($0.dayKey, $0.occurredAt) },
                 weight: { ($0.flowRaw == nil ? 0 : 1) + ($0.clots == nil ? 0 : 1) + ($0.note == nil ? 0 : 1) },
                 id: \.id)
        collapse(try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()),
                 key: { rowKey($0.dayKey, $0.date) },
                 weight: { $0.note == nil ? 0 : 1 },
                 id: \.id)

        let singlePerDay: Set<String> = [
            FactorKind.activity.rawValue, FactorKind.sleep.rawValue,
            FactorKind.stress.rawValue, FactorKind.mood.rawValue,
        ]
        collapse(try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>()),
                 key: { r in
                     guard let kind = r.kindRaw else { return nil }
                     let day = rowKey(r.dayKey, r.occurredOn)
                     if singlePerDay.contains(kind) { return "\(day)|\(kind)" }
                     // Many-per-day kinds (food, feelings, medication): only an identical row is a duplicate.
                     return "\(day)|\(kind)|\(r.valueRaw ?? "")|\(r.note ?? "")"
                 },
                 weight: { ($0.valueRaw == nil ? 0 : 1) + ($0.amount == nil ? 0 : 1) + ($0.level == nil ? 0 : 1) },
                 id: \.id)

        if removed > 0 { try commit() }
        return removed
    }
}

// MARK: - Day keys for rows written by 1.1.0 (issue #36)

extension SwiftDataRepository {

    /// Give every row that has no day key yet the key of the day its stored instant falls on in the
    /// current time zone, and return how many rows were filled.
    ///
    /// Such rows were written by 1.1.0 (before the update, or on another device that still runs it).
    /// 1.1.0 stored a day as local midnight, so the device's own time zone at the time of this call is
    /// the best reading there is: for a user who has not changed zones it is exactly the day they
    /// logged. From then on the key is fixed and the day no longer moves with the time zone.
    ///
    /// Runs at launch, on returning to the app and after a change arrives from iCloud; a run that finds
    /// nothing to do writes nothing. The filled rows are uploaded once.
    @discardableResult
    func backfillDayKeys() throws -> Int {
        assertConsented()
        var filled = 0
        for row in try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.date); filled += 1
        }
        for row in try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.occurredOn); filled += 1
        }
        for row in try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.occurredOn); filled += 1
        }
        for row in try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.occurredAt); filled += 1
        }
        for row in try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.occurredOn); filled += 1
        }
        for row in try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>(predicate: #Predicate { $0.dayKey == nil })) {
            row.dayKey = key(row.startedAt); filled += 1
        }
        if filled > 0 { try commit() }
        return filled
    }
}

// MARK: - Derived rows 1.1.0 left in the synced store (issue #41)

extension SwiftDataRepository {

    /// How long to wait before removing such rows AGAIN (see `removeLegacyDerivedRows`).
    static let legacyCleanupInterval: TimeInterval = 30 * 86_400
    static let legacyCleanupKey = "store.legacyDerivedRowsRemovedAt"

    /// Delete the insight-cache rows and imported-sample rows that 1.1.0 kept in the SYNCED store, and
    /// return how many were removed. They are deleted row by row, so with iCloud sync on the deletion
    /// reaches the user's iCloud and their other devices. Nothing the user entered is touched: only
    /// the two record types that hold derived data (`CachedInsight`, `ImportedSample`).
    ///
    /// Runs when such rows exist and the last removal on this device is at least 30 days old (or never
    /// happened). The wait matters when another device still runs 1.1.0 and keeps uploading its cache
    /// and imports: this version never reads those rows, so they do no harm while they sit there, and
    /// removing them at most once a month cannot turn into two devices deleting and re-creating rows
    /// in a loop.
    @discardableResult
    func removeLegacyDerivedRows(defaults: UserDefaults = .standard, now: Date = .now) throws -> Int {
        assertConsented()
        if let last = defaults.object(forKey: Self.legacyCleanupKey) as? Date,
           now.timeIntervalSince(last) < Self.legacyCleanupInterval, now >= last {
            return 0
        }
        let cached = try context.fetch(FetchDescriptor<CurrentSchema.CachedInsight>())
        let imported = try context.fetch(FetchDescriptor<CurrentSchema.ImportedSample>())
        guard !cached.isEmpty || !imported.isEmpty else { return 0 }
        do {
            for row in cached { context.delete(row) }
            for row in imported { context.delete(row) }
            try commit()
        } catch {
            context.rollback()
            throw error
        }
        defaults.set(now, forKey: Self.legacyCleanupKey)
        return cached.count + imported.count
    }

    /// Everything the store needs tidied when the app comes to the front: day keys for rows from
    /// 1.1.0, duplicate rows from a sync, derived rows from 1.1.0. Each step is best-effort: a failure
    /// leaves the rows as they are and is retried at the next trigger.
    func runMaintenance(defaults: UserDefaults = .standard) {
        _ = try? backfillDayKeys()
        _ = try? collapseDuplicates()
        _ = try? removeLegacyDerivedRows(defaults: defaults)
    }
}
