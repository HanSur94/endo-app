// The Health import store in `SwiftDataRepository` (DATA-05): imported-sample rows and the per-day
// `ImportedSignals` the snapshot merge reads. Imported rows never change manually logged rows (D-01).
import Foundation
import SwiftData
import EndoInsights

extension SwiftDataRepository {

    // MARK: - Phase 9 imported-sample CRUD (DATA-05, D-01/D-02)

    func importedSamples(on day: Date) throws -> [SchemaV1.ImportedSample] {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read.
        let (start, end) = Self.dayBounds(day)
        return try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>(
            predicate: #Predicate { $0.day >= start && $0.day < end }))
    }

    func upsertImportedSample(_ value: ImportedSampleValue) throws {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling write.
        // Single-value public entry: stage the upsert, then save. The batch path
        // (`replaceOrInsertImported`) reuses `applyUpsert` WITHOUT saving so the whole pull is one
        // atomic transaction (CR-02).
        try applyUpsert(value)
        try commit()
    }

    /// Stage one dedupe-by-uuid upsert against the context WITHOUT saving (CR-02). An existing row with
    /// the same `hkSampleUUID` is updated in place (Pitfall 5) so a re-pull / cross-device mirror
    /// collapses harmlessly; accidental duplicate rows are folded onto a single survivor. The caller is
    /// responsible for exactly one `context.save()` so a batch is all-or-nothing.
    func applyUpsert(_ value: ImportedSampleValue) throws {
        let uuidString = value.hkUUID.uuidString
        let existing = try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>(
            predicate: #Predicate { $0.hkSampleUUID == uuidString }))
        let row = existing.first ?? {
            let created = SchemaV1.ImportedSample(hkSampleUUID: uuidString)
            context.insert(created)
            return created
        }()
        // Collapse any accidental duplicate rows for this UUID onto the single survivor.
        for extra in existing.dropFirst() { context.delete(extra) }
        Self.apply(value, to: row)
    }

    func deleteImportedSamples(uuids: [String]) throws {
        assertConsented()
        guard !uuids.isEmpty else { return }
        let keys = Set(uuids)
        for row in try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>())
        where row.hkSampleUUID.map(keys.contains) == true {
            context.delete(row)
        }
        try commit()
    }

    func replaceOrInsertImported(values: [ImportedSampleValue], deletedUUIDs: [UUID]) throws {
        assertConsented()
        // ATOMIC BATCH (CR-02): stage ALL deletions and ALL upserts against the context, then call
        // `context.save()` EXACTLY ONCE. If any value throws mid-batch, we `rollback()` the staged-but-
        // unsaved changes so the store is left UNCHANGED — never partially applied (the import service
        // treats the throw as "contributed nothing" and does NOT advance the cursor, so the next pull
        // re-delivers the whole set). The single-value `upsertImportedSample` path is unaffected.
        //
        // Apply deletions before upserts so a same-pull delete-then-reinsert of the same UUID nets to
        // "present": the upsert re-creates the row. (Anchored queries normally report a CHANGED sample as
        // delete-old-UUID + new-UUID, so the two lists rarely share a UUID; the ordering only matters for
        // the degenerate same-UUID case and is now applied within one transaction.)
        do {
            let deleteKeys = Set(deletedUUIDs.map(\.uuidString))
            if !deleteKeys.isEmpty {
                for row in try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>())
                where row.hkSampleUUID.map(deleteKeys.contains) == true {
                    context.delete(row)
                }
            }
            for value in values {
                try applyUpsert(value)   // stage only — no per-value save (CR-02 atomicity).
            }
            try commit()           // ONE save for the whole pull.
        } catch {
            // All-or-nothing: discard every staged delete/upsert so a mid-batch failure cannot leave the
            // store partially applied. `rollback()` reverts the context to its last-saved state.
            context.rollback()
            throw error
        }
    }

    /// Map an `ImportedSampleValue` (its day, domain, and one-of-four payload) onto the flat
    /// `ImportedSample` columns. Only the columns relevant to the row's domain are populated; the rest
    /// stay nil (CloudKit-safe all-optional shape, mirrors the @Model contract). Reuses the existing
    /// app-enum raw values so the merge in `daySnapshots()` decodes them with the same defensive helpers.
    static func apply(_ value: ImportedSampleValue, to row: SchemaV1.ImportedSample) {
        row.day = Calendar.current.startOfDay(for: value.day)
        row.domainRaw = value.domain.rawValue
        // Reset every value column so an in-place update never carries a stale field from a prior domain.
        row.flowRaw = nil
        row.sleepHours = nil
        row.sleepQualityRaw = nil
        row.activityTypeRaw = nil
        row.activityMinutes = nil
        row.ateThatDay = nil
        switch value.payload {
        case let .cycle(flowRaw):
            row.flowRaw = flowRaw
        case let .sleep(hours, quality):
            row.sleepHours = hours
            row.sleepQualityRaw = quality.rawValue
        case let .workout(type, minutes):
            row.activityTypeRaw = type.rawValue
            row.activityMinutes = minutes
        case let .nutrition(ateThatDay):
            row.ateThatDay = ateThatDay
        }
        row.importedAt = .now
    }

    /// The decoded, package-facing imported signals for ONE day — flattened from that day's
    /// `ImportedSample` rows (one row per domain, defensively decoded). This is the imported HALF of the
    /// manual-wins merge: `makeDaySnapshot` uses each field ONLY where the manual value is absent (D-02).
    /// Defensive decode throughout (unknown raws → the enum's defensive fallback; nil stays nil — never 0).
    struct ImportedSignals {
        var flow: EndoInsights.FlowIntensity?
        var sleepHours: Double?
        var sleepQuality: EndoInsights.SleepQuality?
        var activityType: EndoInsights.ActivityType?
        var activityMinutes: Double?
        /// Nutrition presence (D-16). `true` ⇒ an "ate that day" food-presence signal exists.
        var ateThatDay: Bool?

        /// Flatten a day's rows into per-day signals.
        ///
        /// SLEEP (CR-01): Apple Health records ONE night as MANY sleep-analysis segments (one per
        /// stage/awake transition), and each segment is its own `ImportedSample` row (distinct hkUUID).
        /// So a night's asleep hours is the SUM of its rows, not any single row. We accumulate
        /// `sleepHours` across the day's `.sleep` rows and derive the coarse `sleepQuality` band from the
        /// running TOTAL via the same `HealthSampleMapping` thresholds the reader used per-segment — never
        /// last-writer-wins on a single ~minutes-long fragment. The per-row `sleepQualityRaw` is advisory.
        ///
        /// WORKOUTS (WR-04): a day can have MULTIPLE workouts, each its own row. We sum the minutes and
        /// keep the LONGEST session's type (deterministic regardless of fetch order), instead of an
        /// arbitrary last-writer-wins on whichever row iterated last.
        ///
        /// CYCLE / NUTRITION: a day's flow / "ate that day" presence is single-valued (rows are deduped
        /// by hkUUID upstream); last-writer-wins is correct there.
        init(rows: [SchemaV1.ImportedSample]) {
            // Workout accumulators (WR-04): sum minutes; the type comes from the longest session.
            var workoutMinutesTotal: Double?
            var longestWorkoutMinutes = -1.0
            // The same Health sample imported on two devices arrives as two rows after sync (issue #32).
            // Count each sample once, so sleep hours and workout minutes are not doubled.
            var seenSamples = Set<String>()
            for row in rows {
                if let uuid = row.hkSampleUUID, !seenSamples.insert(uuid).inserted { continue }
                switch HealthDomain(rawValue: row.domainRaw ?? "") {
                case .cycle:
                    // nil/unknown flow raw → nil (never fabricated), mirroring FlowIntensity(raw:).
                    flow = EndoInsights.FlowIntensity(raw: row.flowRaw)
                case .sleep:
                    // SUM the night's segments (CR-01). A nil row contributes nothing; `sleepHours` stays
                    // nil until at least one real `.sleep` row arrives (nil≠0, SC3 honesty).
                    if let rowHours = row.sleepHours {
                        sleepHours = (sleepHours ?? 0) + rowHours
                    }
                case .workouts:
                    // SUM minutes; keep the LONGEST session's type (WR-04 deterministic collapse).
                    if let minutes = row.activityMinutes {
                        workoutMinutesTotal = (workoutMinutesTotal ?? 0) + minutes
                        if minutes > longestWorkoutMinutes {
                            longestWorkoutMinutes = minutes
                            activityType = row.activityTypeRaw.map { EndoInsights.ActivityType(raw: $0) }
                        }
                    } else if activityType == nil {
                        // A typed-but-minute-less workout row still establishes the type (never fabricates
                        // minutes — those stay nil unless a row carries them).
                        activityType = row.activityTypeRaw.map { EndoInsights.ActivityType(raw: $0) }
                    }
                case .nutrition:
                    ateThatDay = row.ateThatDay
                case .none:
                    continue   // unknown/corrupt domain raw → contribute nothing (defensive, never crash).
                }
            }
            // Derive the sleep band from the SUMMED total (CR-01) — not any single fragment's band. The
            // mapping returns the app-side `SleepQuality`; bridge to the package enum via its raw value
            // (same-raw passthrough, mirroring the other `EndoInsights.SleepQuality(raw:)` sites).
            sleepQuality = sleepHours.map {
                EndoInsights.SleepQuality(raw: HealthSampleMapping.sleepQuality(forAsleepHours: $0).rawValue)
            } ?? nil
            activityMinutes = workoutMinutesTotal
        }
    }
}
