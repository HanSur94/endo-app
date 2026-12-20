// The factor half of `SwiftDataRepository`: food, activity, sleep, medication, stress, mood and feelings
// (D-11), the saved-medication list (D-06), and the per-day `FactorDay` projection.
import Foundation
import SwiftData

extension SwiftDataRepository {

    // MARK: - Phase 3 factor write seam (D-11)

    func setFood(tags: [FoodTag], freeText: String?, on day: Date) throws {
        assertConsented()
        let anchor = dayStart(day), dayKey = key(day)
        // Replace the day's `.food` readings wholesale (tags + free-text are a single edit unit).
        for existing in try factorReadings(on: day) where existing.kindRaw == FactorKind.food.rawValue {
            context.delete(existing)
        }
        for tag in tags {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: anchor, kindRaw: FactorKind.food.rawValue, valueRaw: tag.rawValue, dayKey: dayKey))
        }
        if let bounded = Self.boundedNote(freeText) {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: anchor, kindRaw: FactorKind.food.rawValue, note: bounded, dayKey: dayKey))
        }
        try commit()
    }

    func setActivity(type: ActivityType?, minutes: Double?, intensity: ActivityIntensity?, on day: Date) throws {
        assertConsented()
        let existing = try factorReadings(on: day).filter { $0.kindRaw == FactorKind.activity.rawValue }
        guard let type else {
            // Clear: a nil type means "no activity logged" — remove the day's `.activity` reading(s).
            for reading in existing { context.delete(reading) }
            try commit()
            return
        }
        let level = intensity.map { Self.intensityLevel($0) }
        if let first = existing.first {
            first.valueRaw = type.rawValue
            first.amount = minutes
            first.level = level
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: dayStart(day),
                kindRaw: FactorKind.activity.rawValue,
                valueRaw: type.rawValue, amount: minutes, level: level, dayKey: key(day)))
        }
        try commit()
    }

    func setSleep(hours: Double?, quality: SleepQuality?, on day: Date) throws {
        assertConsented()
        let existing = try factorReadings(on: day).filter { $0.kindRaw == FactorKind.sleep.rawValue }
        guard hours != nil || quality != nil else {
            // Clear: both nil means "not logged" — remove the day's `.sleep` reading(s).
            for reading in existing { context.delete(reading) }
            try commit()
            return
        }
        if let first = existing.first {
            first.amount = hours
            first.valueRaw = quality?.rawValue
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: dayStart(day),
                kindRaw: FactorKind.sleep.rawValue,
                valueRaw: quality?.rawValue, amount: hours, dayKey: key(day)))
        }
        try commit()
    }

    func setMedicationTaken(medID: UUID, taken: Bool, on day: Date) throws {
        assertConsented()
        try setMedicationMarker(valueRaw: medID.uuidString, present: taken, on: day)
    }

    func setPRN(_ took: Bool, on day: Date) throws {
        assertConsented()
        try setMedicationMarker(valueRaw: "prn", present: took, on: day)
    }

    func setStress(_ level: Int?, on day: Date) throws {
        assertConsented()
        try setScaleReading(kind: .stress, level: level.map { Self.clampStress($0) }, on: day)
    }

    func setMood(_ level: Int?, on day: Date) throws {
        assertConsented()
        try setScaleReading(kind: .mood, level: level.map { Self.clampMood($0) }, on: day)
    }

    func setEmotions(_ tags: [EmotionTag], on day: Date) throws {
        assertConsented()
        let anchor = dayStart(day), dayKey = key(day)
        // Replace the day's `.emotion` readings wholesale (the multi-select is a single edit unit),
        // mirroring `setFood`. Distinct tags only, in declaration order, so a re-save is idempotent.
        for existing in try factorReadings(on: day) where existing.kindRaw == FactorKind.emotion.rawValue {
            context.delete(existing)
        }
        let chosen = Set(tags)
        for tag in EmotionTag.allCases where chosen.contains(tag) {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: anchor, kindRaw: FactorKind.emotion.rawValue, valueRaw: tag.rawValue, dayKey: dayKey))
        }
        try commit()
    }

    func checkInMarker(on day: Date) throws {
        assertConsented()
        // Ensure a DayEntry anchor exists WITHOUT inventing any symptom/factor data (D-15). The bare
        // anchor records "checked in today" — an adherence marker, not fabricated health data.
        if try dayEntry(on: day) == nil {
            context.insert(CurrentSchema.DayEntry(date: dayStart(day), dayKey: key(day)))
            try commit()
        }
    }

    // MARK: - Phase 3 saved-medication CRUD (D-06)

    @discardableResult
    func addMedication(name: String?, note: String?) throws -> UUID {
        assertConsented()
        let med = CurrentSchema.Medication(
            name: Self.boundedNote(name), note: Self.boundedNote(note))
        context.insert(med)
        try commit()
        return med.id
    }

    func archiveMedication(_ id: UUID) throws {
        assertConsented()
        // Soft-archive: flip isArchived, NEVER delete — prior `.medication` "taken" readings keyed by
        // this id stay valid so history is unchanged (D-06 / A3).
        let meds = try context.fetch(FetchDescriptor<CurrentSchema.Medication>())
        for med in meds where med.id == id { med.isArchived = true }
        try commit()
    }

    func savedMedications() throws -> [CurrentSchema.Medication] {
        assertConsented()
        return try context.fetch(FetchDescriptor<CurrentSchema.Medication>())
            .filter { $0.isArchived != true }
            .sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: - Phase 3 factor value-snapshot reads (D-11)

    func factorReadings(on day: Date) throws -> [CurrentSchema.FactorReading] {
        assertConsented()   // WR-05: reads health rows — assert the ONBD-01 precondition like its siblings.
        let (key, from, to) = lookup(day)
        return try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>(
            predicate: #Predicate { $0.occurredOn >= from && $0.occurredOn < to }))
            .filter { rowKey($0.dayKey, $0.occurredOn) == key }
    }

    func factorDays() throws -> [FactorDay] {
        assertConsented()
        // Bucket every FactorReading by day key, then project each bucket into the Sendable,
        // store-free FactorDay value (keep the result @Model-free for the insights engine).
        var byDay: [String: [CurrentSchema.FactorReading]] = [:]
        for reading in try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>()) {
            byDay[rowKey(reading.dayKey, reading.occurredOn), default: []].append(reading)
        }
        return byDay.keys.sorted().map { Self.makeFactorDay(day: date(forKey: $0), readings: byDay[$0] ?? []) }
    }

    /// The factors of ONE day, read with a day predicate (issue #39). `nil` when nothing was logged.
    func factorDay(on day: Date) throws -> FactorDay? {
        assertConsented()
        let readings = try factorReadings(on: day)
        guard !readings.isEmpty else { return nil }
        return Self.makeFactorDay(day: dayStart(day), readings: readings)
    }

    /// Project one day's raw `FactorReading` rows into the Sendable snapshot. Defensive decode (T-03-02)
    /// throughout; honest nil≠0 for stress/mood (a missing row leaves the field nil; a level-0 row
    /// surfaces as 0).
    static func makeFactorDay(day: Date, readings: [CurrentSchema.FactorReading]) -> FactorDay {
        var foodTags: [FoodTag] = []
        var foodNote: String?
        var activityType: ActivityType?
        var activityMinutes: Double?
        var activityIntensity: ActivityIntensity?
        var sleepHours: Double?
        var sleepQuality: SleepQuality?
        var medicationsTaken: [UUID] = []
        var tookPRN = false
        var stress: Int?
        var mood: Int?
        var emotions: Set<EmotionTag> = []

        for reading in readings {
            switch FactorKind(raw: reading.kindRaw) {
            case .food:
                if let note = reading.note {
                    foodNote = note   // the note-bearing `.food` row
                } else if let raw = reading.valueRaw {
                    let tag = FoodTag(raw: raw)
                    foodTags.append(tag)   // defensive: unknown raw -> .other (never dropped silently)
                }
            case .activity:
                activityType = ActivityType(raw: reading.valueRaw)
                activityMinutes = reading.amount
                activityIntensity = intensity(fromLevel: reading.level)
            case .sleep:
                sleepHours = reading.amount
                sleepQuality = SleepQuality(raw: reading.valueRaw)
            case .medication:
                if reading.valueRaw == "prn" {
                    tookPRN = true
                } else if let raw = reading.valueRaw, let uuid = UUID(uuidString: raw) {
                    medicationsTaken.append(uuid)
                }
            case .stress:
                stress = reading.level   // nil stays nil (no reading ⇒ field never set)
            case .mood:
                mood = reading.level
            case .emotion:
                // Unknown raw (a tag from a newer app version) is not shown — never mapped to another feeling.
                if let tag = EmotionTag(raw: reading.valueRaw) { emotions.insert(tag) }
            case .other:
                continue
            }
        }

        return FactorDay(
            day: day, foodTags: foodTags, foodNote: foodNote,
            activityType: activityType, activityMinutes: activityMinutes,
            activityIntensity: activityIntensity,
            sleepHours: sleepHours, sleepQuality: sleepQuality,
            medicationsTaken: medicationsTaken, tookPRN: tookPRN,
            stress: stress, mood: mood,
            emotions: EmotionTag.allCases.filter { emotions.contains($0) })
    }

    // MARK: - Phase 3 private helpers

    /// Insert (present) or remove (absent) a single `.medication` reading keyed by `valueRaw`.
    func setMedicationMarker(valueRaw: String, present: Bool, on day: Date) throws {
        let existing = try factorReadings(on: day).filter {
            $0.kindRaw == FactorKind.medication.rawValue && $0.valueRaw == valueRaw
        }
        if present {
            if existing.isEmpty {
                context.insert(CurrentSchema.FactorReading(
                    occurredOn: dayStart(day),
                    kindRaw: FactorKind.medication.rawValue, valueRaw: valueRaw, dayKey: key(day)))
            }
        } else {
            for reading in existing { context.delete(reading) }
        }
        try commit()
    }

    /// Upsert (or clear, when `level == nil`) a day's single scale reading (`.stress` / `.mood`).
    /// `nil` CLEARS — mirrors setBleeding's guard-let-else-delete so absence ≠ 0 (D-07/D-08).
    func setScaleReading(kind: FactorKind, level: Int?, on day: Date) throws {
        let existing = try factorReadings(on: day).filter { $0.kindRaw == kind.rawValue }
        guard let level else {
            for reading in existing { context.delete(reading) }
            try commit()
            return
        }
        if let first = existing.first {
            first.level = level
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            context.insert(CurrentSchema.FactorReading(
                occurredOn: dayStart(day),
                kindRaw: kind.rawValue, level: level, dayKey: key(day)))
        }
        try commit()
    }

    /// Bound a free-text string at the seam (T-03-01 DoS guard); whitespace-only -> nil. Trims
    /// surrounding whitespace/newlines so a blank-space paste collapses to nil, matching `setNote`
    /// and `commitNewMed` (CR-02 — keeps the honesty contract: a blank note never fabricates a row).
    static func boundedNote(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = String(text.prefix(maxNoteLength)).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Mood clamp 1...5 (D-08). Distinct from `clampSeverity` (0...10).
    static func clampMood(_ value: Int) -> Int { min(5, max(1, value)) }

    /// Stress clamp 0...10 (FactorDay.stress scale). Dedicated helper (WR-02 sibling fix WR-04) so the
    /// stress range is INDEPENDENT of symptom-severity changes: it shares the 0...10 range with
    /// `clampSeverity` today, but a future change to the symptom-severity range must NOT silently
    /// re-clamp stress.
    static func clampStress(_ value: Int) -> Int { min(10, max(0, value)) }

    /// ActivityIntensity <-> stored `level` (0 = low, 1 = medium, 2 = high).
    static func intensityLevel(_ intensity: ActivityIntensity) -> Int {
        switch intensity {
        case .low:    return 0
        case .medium: return 1
        case .high:   return 2
        }
    }

    static func intensity(fromLevel level: Int?) -> ActivityIntensity? {
        switch level {
        case 0:  return .low
        case 1:  return .medium
        case 2:  return .high
        default: return nil
        }
    }
}
