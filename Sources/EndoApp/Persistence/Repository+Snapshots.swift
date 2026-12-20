// The ONE place SwiftData rows become the insights package's `DaySnapshot` (D-10/D-14, INST-01), plus
// the per-field "manual or Apple Health" provenance read that uses the same merge decision.
import Foundation
import SwiftData
import EndoInsights

extension SwiftDataRepository {

    // MARK: - Phase 5 @Model → DaySnapshot mapping seam (D-10/D-14, INST-01)

    func daySnapshots() throws -> [DaySnapshot] {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read.

        // Bucket every day-scoped @Model type by its day key (mirrors factorDays). The union of all
        // keys drives one DaySnapshot per day that carries ANY logged signal.
        var symptomsByDay: [String: [CurrentSchema.SymptomReading]] = [:]
        for r in try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()) {
            symptomsByDay[rowKey(r.dayKey, r.occurredOn), default: []].append(r)
        }
        var painByDay: [String: [CurrentSchema.PainPoint]] = [:]
        for p in try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>()) {
            painByDay[rowKey(p.dayKey, p.occurredOn), default: []].append(p)
        }
        var bleedingByDay: [String: [CurrentSchema.BleedingEvent]] = [:]
        for e in try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>()) {
            bleedingByDay[rowKey(e.dayKey, e.occurredAt), default: []].append(e)
        }
        var factorsByDay: [String: [CurrentSchema.FactorReading]] = [:]
        // `.emotion` rows are left out of the union: the insights snapshot carries no feelings, so a
        // feelings-only day must not add an all-empty DaySnapshot (quick 261212-dar).
        for f in try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>())
        where FactorKind(raw: f.kindRaw) != .emotion {
            factorsByDay[rowKey(f.dayKey, f.occurredOn), default: []].append(f)
        }
        var noteDays: Set<String> = []
        for entry in try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()) where entry.note != nil {
            noteDays.insert(rowKey(entry.dayKey, entry.date))
        }
        // Phase 9 (D-02/D-04): imported days join the union (an imported-only day gets a snapshot) and
        // feed the manual-wins merge. Imported values NEVER mutate manual rows (D-01) — they only fill
        // ABSENT fields below.
        let importedByDay = try importedDaysByKey()

        // Issue #28: a day is "suppressed" when it lies in one of the user's no-cycle periods — not
        // because the mode happens to be on today.
        let periods = try noCyclePeriods()

        // Union of all day keys across every signal type, sorted ascending (keys sort in date order).
        var dayKeys = Set<String>()
        dayKeys.formUnion(symptomsByDay.keys)
        dayKeys.formUnion(painByDay.keys)
        dayKeys.formUnion(bleedingByDay.keys)
        dayKeys.formUnion(factorsByDay.keys)
        dayKeys.formUnion(noteDays)
        dayKeys.formUnion(importedByDay.keys)

        return dayKeys.sorted().map { key in
            Self.makeDaySnapshot(
                day: date(forKey: key),
                symptoms: symptomsByDay[key] ?? [],
                pain: painByDay[key] ?? [],
                bleeding: bleedingByDay[key] ?? [],
                factors: factorsByDay[key] ?? [],
                imported: ImportedSignals(rows: importedByDay[key] ?? []),
                hasNote: noteDays.contains(key),
                suppressed: periods.contains { $0.contains(dayKey: key) })
        }
    }

    /// Per-field provenance for a single day (D-03 badge). The SINGLE merge decision (`MergeResolution`)
    /// is the source of truth for BOTH the value and its source — this read just surfaces the source half.
    /// A field with NEITHER a manual nor an imported value reports `nil` (no badge — SC3 honesty).
    func daySnapshotSources(on day: Date) throws -> DaySnapshotSource {
        assertConsented()
        return Self.sources(
            factors: try factorReadings(on: day),
            bleeding: try bleedingEvents(on: day),
            imported: try importedDays(on: day))
    }

    /// The provenance decision for one day's rows — the one place it is made, for the single-day read
    /// above and for the Home history's range read (`historySummaries`).
    static func sources(
        factors manualFactors: [CurrentSchema.FactorReading],
        bleeding manualBleeding: [CurrentSchema.BleedingEvent],
        imported rows: [LocalSchema.HealthDayRecord]
    ) -> DaySnapshotSource {
        let manualFood = manualFactors.contains { FactorKind(raw: $0.kindRaw) == .food }
        let manualSleep = manualFactors.contains { FactorKind(raw: $0.kindRaw) == .sleep }
        let manualActivity = manualFactors.contains { FactorKind(raw: $0.kindRaw) == .activity }
        let manualFlow = manualBleeding.contains { EndoInsights.FlowIntensity(raw: $0.flowRaw) != nil }

        let imported = ImportedSignals(rows: rows)
        // ACTIVITY PROVENANCE (WR-01): mirror the SINGLE merge gate (`useImportedActivity` in
        // makeDaySnapshot) exactly — imported activity wins ONLY when there is no manual activity AND an
        // imported activity TYPE is present. Imported MINUTES alone never win in the merge (they ride on
        // the imported type), so the badge must not claim `.appleHealth` from minutes-only. This keeps
        // value and provenance from drifting (the merge is the source of truth for both).
        let importedActivityWins = !manualActivity && imported.activityType != nil
        return DaySnapshotSource(
            flow: Self.source(manual: manualFlow, imported: imported.flow != nil),
            sleep: Self.source(manual: manualSleep, imported: imported.sleepHours != nil || imported.sleepQuality != nil),
            activity: Self.source(manual: manualActivity, imported: importedActivityWins),
            food: Self.source(manual: manualFood, imported: imported.ateThatDay == true))
    }

    /// Resolve a field's source: manual present → `.manual` (manual ALWAYS wins, D-02); else imported
    /// present → `.appleHealth`; else `nil` (neither — no fabricated badge).
    static func source(manual: Bool, imported: Bool) -> ValueSource? {
        if manual { return .manual }
        if imported { return .appleHealth }
        return nil
    }

    /// Project one day's raw `@Model` rows into the Sendable `EndoInsights.DaySnapshot`. Defensive
    /// decode throughout (never force-unwrap a decoded raw); honest nil≠0 for stress/mood; flow nil
    /// when no flow-bearing bleeding event. App-enum → package-enum is a same-raw-value passthrough.
    static func makeDaySnapshot(
        day: Date,
        symptoms: [CurrentSchema.SymptomReading],
        pain: [CurrentSchema.PainPoint],
        bleeding: [CurrentSchema.BleedingEvent],
        factors: [CurrentSchema.FactorReading],
        imported: ImportedSignals,
        hasNote: Bool,
        suppressed: Bool
    ) -> DaySnapshot {
        // Symptoms → package SymptomPoint. A row whose typeRaw is nil/undecodable is DROPPED (never
        // coerced to a real .other), mirroring the pain-point defensive decode below — so a corrupt or
        // future note-only symptom row can NEVER fabricate an "Other symptom" signal (honesty: WR-01).
        // nil severity stays nil (≠ 0).
        let symptomPoints: [SymptomPoint] = symptoms.compactMap { r in
            guard let raw = r.typeRaw, let type = EndoInsights.SymptomType(rawValue: raw) else { return nil }
            return SymptomPoint(type: type, severity: r.severity)
        }

        // Pain → fully-qualified EndoInsights.PainPoint (name-clash with CurrentSchema.PainPoint @Model).
        // A point whose region decodes to nil (unknown) is DROPPED, never crashed.
        let painPoints: [EndoInsights.PainPoint] = pain.compactMap { p in
            guard let region = EndoInsights.BodyRegion(raw: p.regionRaw) else { return nil }
            return EndoInsights.PainPoint(region: region, severity: p.severity)
        }

        // Bleeding → the day's flow-bearing event (no event ⇒ manual flow nil; nil clots ⇒ false).
        let flowEvent = bleeding.first { EndoInsights.FlowIntensity(raw: $0.flowRaw) != nil }
        let manualFlow = EndoInsights.FlowIntensity(raw: flowEvent?.flowRaw)
        let clots = flowEvent?.clots ?? false

        // Factor fields — reuse the shared FactorKind projection, mapped to the package enums.
        let f = projectFactors(factors)

        // MANUAL-WINS, PER-FIELD, NIL-HONEST MERGE (D-02/D-04/SC3 — the make-or-break). For each
        // imported-capable field: manual value present ⇒ use manual; else imported value present ⇒ use
        // imported; else leave nil (NEVER 0, NEVER a fabricated reading). A denied/empty import has no
        // imported values, so every field falls through to the manual value (or nil) — SC3 honesty.
        //
        // flow / sleep / activity (type+minutes): imported fills ONLY when the manual side is absent.
        let flow = manualFlow ?? imported.flow
        let sleepHours = f.sleepHours ?? imported.sleepHours
        let sleepQuality = f.sleepQuality ?? imported.sleepQuality
        // Activity type+minutes are one logical unit: imported fills both ONLY when there is no manual
        // activity type (so an imported workout never grafts minutes onto a manual-typed activity).
        let useImportedActivity = (f.activityType == nil) && (imported.activityType != nil)
        let activityType = useImportedActivity ? imported.activityType : f.activityType
        let activityMinutes = useImportedActivity ? imported.activityMinutes : f.activityMinutes

        // Food: nutrition is presence-only (D-16). Imported "ate that day" contributes a single
        // food-presence FoodTag (.other) ONLY when the day has NO manual food tags (manual wins, D-02).
        // It is NEVER a fabricated specific tag and NEVER added when manual food exists.
        var foodTags = f.foodTags
        if foodTags.isEmpty, imported.ateThatDay == true {
            foodTags = [.other]
        }

        return DaySnapshot(
            day: day,
            symptoms: symptomPoints,
            pain: painPoints,
            flow: flow,
            clots: clots,
            foodTags: foodTags,
            activityType: activityType,
            activityMinutes: activityMinutes,
            activityIntensity: f.activityIntensity,
            sleepHours: sleepHours,
            sleepQuality: sleepQuality,
            medicationsTaken: f.medicationsTaken,
            tookPRN: f.tookPRN,
            stress: f.stress,
            mood: f.mood,
            hasNote: hasNote,
            suppressed: suppressed)
    }

    /// One day's factors mapped to the EndoInsights package enums (Option-D boundary).
    ///
    /// Built FROM `makeFactorDay` — the one projection of `FactorReading` rows — so the app-side and the
    /// package-side view of a day cannot drift (issue #50). App enum → package enum is a same-raw-value
    /// passthrough (the package's parity test pins that). Left out on purpose: the food free text
    /// (D-01 privacy) and the feelings (not part of the insights snapshot, quick 261212-dar).
    static func projectFactors(_ readings: [CurrentSchema.FactorReading]) -> (
        foodTags: [EndoInsights.FoodTag],
        activityType: EndoInsights.ActivityType?,
        activityMinutes: Double?,
        activityIntensity: EndoInsights.ActivityIntensity?,
        sleepHours: Double?,
        sleepQuality: EndoInsights.SleepQuality?,
        medicationsTaken: [UUID],
        tookPRN: Bool,
        stress: Int?,
        mood: Int?
    ) {
        let day = makeFactorDay(day: .distantPast, readings: readings)   // the day itself is not used here
        return (
            day.foodTags.map { EndoInsights.FoodTag(raw: $0.rawValue) },
            day.activityType.map { EndoInsights.ActivityType(raw: $0.rawValue) },
            day.activityMinutes,
            day.activityIntensity.flatMap { EndoInsights.ActivityIntensity(rawValue: $0.rawValue) },
            day.sleepHours,
            day.sleepQuality.flatMap { EndoInsights.SleepQuality(raw: $0.rawValue) },
            day.medicationsTaken, day.tookPRN, day.stress, day.mood)
    }
}

// MARK: - What the engine needs besides the days (issues #28, #30)

extension SwiftDataRepository {

    /// The no-cycle periods and the saved medications' names, in the shape `InsightsEngine` takes.
    ///
    /// The periods come from the day keys of the mode history (`noCyclePeriods()`), as days in the
    /// current time zone — the same days the snapshots carry. With them the engine judges each day by
    /// the period it lies in; the per-day `suppressed` flags on the snapshots say the same thing and
    /// are what the Explore series read.
    func insightsContext() throws -> InsightsContext {
        assertConsented()
        let periods = try noCyclePeriods().map { SuppressionPeriod(start: $0.start, end: $0.end) }
        // Every saved medication, archived ones too: past days can still name them. The engine only
        // puts the name into a card's text; it is never analysed.
        var names: [UUID: String] = [:]
        for medication in try context.fetch(FetchDescriptor<CurrentSchema.Medication>()) {
            if let name = medication.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                names[medication.id] = name
            }
        }
        return InsightsContext(suppression: periods, medicationNames: names)
    }
}
