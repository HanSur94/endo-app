// Everything the daily check-in and the day editor edit about ONE day, and the one place it is read
// from and written to the store (issue #50). Both screens used to carry their own copy of the same
// load and save sequence.
import Foundation
import SwiftData

/// The editable state of one day. A plain value: the screens keep their own `@State` and convert.
struct DayForm: Equatable {
    var severities: [SymptomType: Int] = [:]       // selected symptom -> severity
    var painSeverities: [BodyRegion: Int] = [:]    // marked body region -> severity
    var flow: FlowIntensity?
    var clots = false
    var note = ""
    var foodTags: Set<FoodTag> = []
    var foodNote = ""
    var activityType: ActivityType?                // nil == not logged
    var activityMinutes: Double = 0
    var activityIntensity: ActivityIntensity?
    var sleepHours: Double = 0
    var sleepHoursSet = false                      // distinguishes "0 h logged" from "not logged"
    var sleepQuality: SleepQuality?
    var medsTaken: Set<UUID> = []
    var tookPRN = false
    var loggingStress = false                      // the stress reveal is opt-in
    var stress: Int?                               // 0...10; nil == not logged
    var mood: Int?                                 // 1...5; nil == not logged
    var emotions: Set<EmotionTag> = []

    /// Set when loading: the day already has something stored (the editor then offers "delete").
    var hasExistingLog = false

    /// The severity a symptom or pain point gets when its row carries none.
    static let defaultSeverity = 6
}

extension SwiftDataRepository {

    /// What is stored for `day`, as a form. Reads that day's rows only.
    func dayForm(on day: Date) throws -> DayForm {
        assertConsented()
        var form = DayForm()

        let readings = try symptomReadings(on: day)
        for reading in readings {
            if let raw = reading.typeRaw, let type = SymptomType(rawValue: raw) {
                form.severities[type] = reading.severity ?? DayForm.defaultSeverity
            }
        }
        let points = try painPoints(on: day)
        for point in points {
            if let region = BodyRegion(raw: point.regionRaw) {
                form.painSeverities[region] = point.severity ?? DayForm.defaultSeverity
            }
        }
        let event = try bleedingEvents(on: day).first
        if let event {
            form.flow = FlowIntensity(raw: event.flowRaw)
            form.clots = event.clots ?? false
        }
        let entry = try dayEntry(on: day)
        form.note = entry?.note ?? ""

        let factors = try factorDay(on: day)
        if let factors {
            form.foodTags = Set(factors.foodTags)
            form.foodNote = factors.foodNote ?? ""
            form.activityType = factors.activityType
            if let minutes = factors.activityMinutes { form.activityMinutes = minutes }
            form.activityIntensity = factors.activityIntensity
            if let hours = factors.sleepHours {
                form.sleepHours = hours
                form.sleepHoursSet = true
            }
            form.sleepQuality = factors.sleepQuality
            form.medsTaken = Set(factors.medicationsTaken)
            form.tookPRN = factors.tookPRN
            if let stress = factors.stress {
                form.stress = stress
                form.loggingStress = true
            }
            form.mood = factors.mood
            form.emotions = Set(factors.emotions)
        }
        form.hasExistingLog = !readings.isEmpty || !points.isEmpty || event != nil || entry != nil || factors != nil
        return form
    }

    /// Write the symptoms, pain points, bleeding and factors of `form` for `day`: what is set is stored,
    /// what is not set is removed, so absence stays honest. `medications` are the saved medications the
    /// screen offered (only those can be switched off). The note and the day's `DayEntry` are NOT
    /// written here: the editor follows with `setNote`, the check-in with `checkInMarker`.
    /// Call inside `saveTogether` so the whole edit is one save.
    func write(_ form: DayForm, medications: [UUID], on day: Date) throws {
        for type in SymptomType.allCases {
            if let severity = form.severities[type] {
                try upsertSymptom(type: type, severity: severity, on: day)
            } else {
                try removeSymptom(type: type, on: day)
            }
        }
        for region in BodyRegion.allCases {
            if let severity = form.painSeverities[region] {
                try setPainPoint(region: region, severity: severity, on: day)
            } else {
                try removePainPoint(region: region, on: day)
            }
        }
        // Bleeding (+ clots): nil flow clears the day's bleeding.
        try setBleeding(intensity: form.flow, clots: form.flow == nil ? false : form.clots, on: day)
        try setFood(tags: Array(form.foodTags), freeText: form.foodNote.isEmpty ? nil : form.foodNote, on: day)
        try setActivity(
            type: form.activityType,
            minutes: form.activityType == nil ? nil : form.activityMinutes,
            intensity: form.activityType == nil ? nil : form.activityIntensity,
            on: day)
        try setSleep(hours: form.sleepHoursSet ? form.sleepHours : nil, quality: form.sleepQuality, on: day)
        for id in medications {
            try setMedicationTaken(medID: id, taken: form.medsTaken.contains(id), on: day)
        }
        try setPRN(form.tookPRN, on: day)
        try setStress(form.loggingStress ? form.stress : nil, on: day)   // nil clears (D-07)
        try setMood(form.mood, on: day)                                  // nil clears (D-08)
        try setEmotions(Array(form.emotions), on: day)                   // empty clears (261212-dar)
    }
}
