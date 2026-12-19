// GitHub issue #31 — the cross-platform backup FORMAT, as plain values.
//
// This mirrors the Android `ExportEnvelope` (android/app/.../export/ExportEnvelope.kt) field for field,
// so one file opens on both platforms. Rules of the format:
//  - `schemaVersion` starts at 1; a reader refuses a higher one.
//  - A day is `yyyy-MM-dd`; a moment is an ISO-8601 instant in UTC.
//  - `id` is the row's own UUID as a string, so importing the same file twice changes nothing.
//  - Enum-backed fields carry the shared raw strings (`typeRaw`, `flowRaw`, `kindRaw`, …).
//  - A health value that was not logged is ABSENT, never 0.
//  - The insights cache is not in the file; it is recomputed after an import.
import Foundation

struct BackupEnvelope: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var exportedAt: String
    var dayEntries: [DayEntryDTO] = []
    var symptomReadings: [SymptomReadingDTO] = []
    var painPoints: [PainPointDTO] = []
    var bleedingEvents: [BleedingEventDTO] = []
    var factorReadings: [FactorReadingDTO] = []
    var medications: [MedicationDTO] = []
    var treatmentStates: [TreatmentStateDTO] = []
    var importedSamples: [ImportedSampleDTO] = []
    var dismissedInsights: [DismissedInsightDTO] = []

    init(exportedAt: String) { self.exportedAt = exportedAt }

    /// The Android writer leaves out every field that has its default value (an empty list, version 1),
    /// so each of them is optional when reading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        exportedAt = try c.decode(String.self, forKey: .exportedAt)
        dayEntries = try c.decodeIfPresent([DayEntryDTO].self, forKey: .dayEntries) ?? []
        symptomReadings = try c.decodeIfPresent([SymptomReadingDTO].self, forKey: .symptomReadings) ?? []
        painPoints = try c.decodeIfPresent([PainPointDTO].self, forKey: .painPoints) ?? []
        bleedingEvents = try c.decodeIfPresent([BleedingEventDTO].self, forKey: .bleedingEvents) ?? []
        factorReadings = try c.decodeIfPresent([FactorReadingDTO].self, forKey: .factorReadings) ?? []
        medications = try c.decodeIfPresent([MedicationDTO].self, forKey: .medications) ?? []
        treatmentStates = try c.decodeIfPresent([TreatmentStateDTO].self, forKey: .treatmentStates) ?? []
        importedSamples = try c.decodeIfPresent([ImportedSampleDTO].self, forKey: .importedSamples) ?? []
        dismissedInsights = try c.decodeIfPresent([DismissedInsightDTO].self, forKey: .dismissedInsights) ?? []
    }

    struct DayEntryDTO: Codable, Equatable, Sendable {
        var id: String
        var day: String
        var note: String?
    }

    struct SymptomReadingDTO: Codable, Equatable, Sendable {
        var id: String
        var day: String
        var typeRaw: String?
        var severity: Int?
        var note: String?
    }

    struct PainPointDTO: Codable, Equatable, Sendable {
        var id: String
        var day: String
        var regionRaw: String?
        var severity: Int?
    }

    struct BleedingEventDTO: Codable, Equatable, Sendable {
        var id: String
        var day: String
        var flowRaw: String?
        var note: String?
        var clots: Bool?
    }

    struct FactorReadingDTO: Codable, Equatable, Sendable {
        var id: String
        var day: String
        var kindRaw: String?
        var valueRaw: String?
        var amount: Double?
        var level: Int?
        var note: String?
    }

    struct MedicationDTO: Codable, Equatable, Sendable {
        var id: String
        var name: String?
        var note: String?
        var createdAt: String
        var isArchived: Bool?
    }

    struct TreatmentStateDTO: Codable, Equatable, Sendable {
        var id: String
        var startedAt: String
        var modeRaw: String?
    }

    /// `hcRecordId` is the source record's id: a Health Connect id on Android, a HealthKit UUID on iOS.
    struct ImportedSampleDTO: Codable, Equatable, Sendable {
        var id: String
        var hcRecordId: String?
        var day: String
        var domainRaw: String?
        var flowRaw: String?
        var sleepHours: Double?
        var sleepQualityRaw: String?
        var activityTypeRaw: String?
        var activityMinutes: Double?
        var ateThatDay: Bool?
        var importedAt: String
    }

    struct DismissedInsightDTO: Codable, Equatable, Sendable {
        var id: String
        var signalKey: String?
        var dismissedAt: String
    }
}
