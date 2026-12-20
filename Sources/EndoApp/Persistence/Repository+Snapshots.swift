// The ONE place SwiftData rows become the insights package's `DaySnapshot` (D-10/D-14, INST-01), plus
// the per-field "manual or Apple Health" provenance read that uses the same merge decision.
import Foundation
import SwiftData
import EndoInsights

extension SwiftDataRepository {

    // MARK: - Phase 5 @Model → DaySnapshot mapping seam (D-10/D-14, INST-01)

    func daySnapshots() throws -> [DaySnapshot] {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read.
        let cal = Calendar.current

        // Bucket every day-scoped @Model type by start-of-day (mirrors factorDays). The union of all
        // day keys drives one DaySnapshot per day that carries ANY logged signal.
        var symptomsByDay: [Date: [SchemaV1.SymptomReading]] = [:]
        for r in try context.fetch(FetchDescriptor<SchemaV1.SymptomReading>()) {
            symptomsByDay[cal.startOfDay(for: r.occurredOn), default: []].append(r)
        }
        var painByDay: [Date: [SchemaV1.PainPoint]] = [:]
        for p in try context.fetch(FetchDescriptor<SchemaV1.PainPoint>()) {
            painByDay[cal.startOfDay(for: p.occurredOn), default: []].append(p)
        }
        var bleedingByDay: [Date: [SchemaV1.BleedingEvent]] = [:]
        for e in try context.fetch(FetchDescriptor<SchemaV1.BleedingEvent>()) {
            bleedingByDay[cal.startOfDay(for: e.occurredAt), default: []].append(e)
        }
        var factorsByDay: [Date: [SchemaV1.FactorReading]] = [:]
        // `.emotion` rows are left out of the union: the insights snapshot carries no feelings, so a
        // feelings-only day must not add an all-empty DaySnapshot (quick 261212-dar).
        for f in try context.fetch(FetchDescriptor<SchemaV1.FactorReading>())
        where FactorKind(raw: f.kindRaw) != .emotion {
            factorsByDay[cal.startOfDay(for: f.occurredOn), default: []].append(f)
        }
        var noteDays: Set<Date> = []
        for entry in try context.fetch(FetchDescriptor<SchemaV1.DayEntry>()) where entry.note != nil {
            noteDays.insert(cal.startOfDay(for: entry.date))
        }
        // Phase 9 (D-02/D-04): bucket imported samples by start-of-day too, so an imported-only day
        // joins the union (importedDayJoinsTheUnion) and each day's imported rows feed the manual-wins
        // merge. Imported rows NEVER mutate manual rows (D-01) — they only fill ABSENT fields below.
        var importedByDay: [Date: [SchemaV1.ImportedSample]] = [:]
        for sample in try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>()) {
            importedByDay[cal.startOfDay(for: sample.day), default: []].append(sample)
        }

        // The suppressed flag is a single current value (latest TreatmentState, matches CycleMath);
        // stamp it onto every snapshot so the per-day DaySnapshot shape (D-03) is preserved.
        let suppressed = try isSuppressed()

        // Union of all day keys across every signal type, sorted ascending.
        var dayKeys = Set<Date>()
        dayKeys.formUnion(symptomsByDay.keys)
        dayKeys.formUnion(painByDay.keys)
        dayKeys.formUnion(bleedingByDay.keys)
        dayKeys.formUnion(factorsByDay.keys)
        dayKeys.formUnion(noteDays)
        dayKeys.formUnion(importedByDay.keys)

        return dayKeys.sorted().map { key in
            Self.makeDaySnapshot(
                day: key,
                symptoms: symptomsByDay[key] ?? [],
                pain: painByDay[key] ?? [],
                bleeding: bleedingByDay[key] ?? [],
                factors: factorsByDay[key] ?? [],
                imported: ImportedSignals(rows: importedByDay[key] ?? []),
                hasNote: noteDays.contains(key),
                suppressed: suppressed)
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
            imported: try importedSamples(on: day))
    }

    /// The provenance decision for one day's rows — the one place it is made, for the single-day read
    /// above and for the Home history's range read (`historySummaries`).
    static func sources(
        factors manualFactors: [SchemaV1.FactorReading],
        bleeding manualBleeding: [SchemaV1.BleedingEvent],
        imported rows: [SchemaV1.ImportedSample]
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
        symptoms: [SchemaV1.SymptomReading],
        pain: [SchemaV1.PainPoint],
        bleeding: [SchemaV1.BleedingEvent],
        factors: [SchemaV1.FactorReading],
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

        // Pain → fully-qualified EndoInsights.PainPoint (name-clash with SchemaV1.PainPoint @Model).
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
    static func projectFactors(_ readings: [SchemaV1.FactorReading]) -> (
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
