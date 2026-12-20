// Schema V7: the LIVE schema, with model classes of its own (issues #35, #36, #28).
//
// Up to V6 every schema version listed the same `SchemaV1.*` classes. Those are now frozen history
// (`Frozen/`, see `Frozen/DoNotEdit.swift`); from V7 on each version owns its classes, so a change to
// the live models can never alter what an older version looked like.
//
// V7 = V6 + one additive, optional field on six models:
//
//   `dayKey: String?` (`yyyy-MM-dd`) on DayEntry, BleedingEvent, SymptomReading, PainPoint,
//   FactorReading and TreatmentState: the calendar day the row belongs to (issue #36).
//
// The old date property of each row stays and is still written on every save (local midnight of the
// day), so a device still on 1.1.0 keeps reading rows written by this version.
//
// RULES THAT STILL HOLD (CloudKit): every property optional or defaulted, no unique constraints, and
// the CLASS NAMES below must stay exactly as in `Frozen/Models` — the CloudKit record type is
// `CD_<class name>`. V6 → V7 is a lightweight migration (new optional columns only).
//
// `CachedInsight` and `ImportedSample` are still part of the synced schema but no longer written:
// derived and device-local data lives in the local store (`LocalStore.swift`, issue #41). They stay
// here so rows that a 1.1.0 device still uploads can be received and removed.
import Foundation
import SwiftData

/// The schema the app works with. Move this alias when a new version is added.
typealias CurrentSchema = SchemaV7

enum SchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)

    static var models: [any PersistentModel.Type] {
        [DayEntry.self, BleedingEvent.self, TreatmentState.self, SymptomReading.self, PainPoint.self,
         FactorReading.self, Medication.self, DismissedInsight.self, CachedInsight.self, ImportedSample.self]
    }
}

extension SchemaV7 {

    /// One row per logged calendar day: the day's note and the "checked in" marker.
    @Model
    final class DayEntry {
        var id: UUID = UUID()
        /// Local midnight of the day when the row was written. Kept for 1.1.0 devices; read `dayKey`.
        var date: Date = Date()
        var note: String?
        /// The calendar day, `yyyy-MM-dd` (V7). `nil` on rows written by 1.1.0 until backfilled.
        var dayKey: String?

        init(id: UUID = UUID(), date: Date = .now, note: String? = nil, dayKey: String? = nil) {
            self.id = id
            self.date = date
            self.note = note
            self.dayKey = dayKey
        }
    }

    /// A day's bleeding (first-class, independent of any cycle estimate).
    @Model
    final class BleedingEvent {
        var id: UUID = UUID()
        var occurredAt: Date = Date()
        var flowRaw: String?
        var note: String?
        var clots: Bool? = nil
        var dayKey: String?

        init(id: UUID = UUID(), occurredAt: Date = .now, flowRaw: String? = nil,
             note: String? = nil, clots: Bool? = nil, dayKey: String? = nil) {
            self.id = id
            self.occurredAt = occurredAt
            self.flowRaw = flowRaw
            self.note = note
            self.clots = clots
            self.dayKey = dayKey
        }
    }

    /// One change of the cycle mode ("suppressed" / "naturallyCycling"), append-only. The rows together
    /// are the history of no-cycle periods (issue #28): a "suppressed" row starts one on its day, the
    /// next row with another mode ends it.
    @Model
    final class TreatmentState {
        var id: UUID = UUID()
        var startedAt: Date = Date()
        var modeRaw: String?
        /// The calendar day the mode changed (V7). `nil` on 1.1.0 rows: the day of `startedAt` is used.
        var dayKey: String?

        init(id: UUID = UUID(), startedAt: Date = .now, modeRaw: String? = nil, dayKey: String? = nil) {
            self.id = id
            self.startedAt = startedAt
            self.modeRaw = modeRaw
            self.dayKey = dayKey
        }
    }

    /// One symptom severity per day and type.
    @Model
    final class SymptomReading {
        var id: UUID = UUID()
        var occurredOn: Date = Date()
        var typeRaw: String?
        var severity: Int?
        var note: String?
        var dayKey: String?

        init(id: UUID = UUID(), occurredOn: Date = .now, typeRaw: String? = nil,
             severity: Int? = nil, note: String? = nil, dayKey: String? = nil) {
            self.id = id
            self.occurredOn = occurredOn
            self.typeRaw = typeRaw
            self.severity = severity
            self.note = note
            self.dayKey = dayKey
        }
    }

    /// One body-map pain point per day and region.
    @Model
    final class PainPoint {
        var id: UUID = UUID()
        var occurredOn: Date = Date()
        var regionRaw: String?
        var severity: Int?
        var dayKey: String?

        init(id: UUID = UUID(), occurredOn: Date = .now, regionRaw: String? = nil,
             severity: Int? = nil, dayKey: String? = nil) {
            self.id = id
            self.occurredOn = occurredOn
            self.regionRaw = regionRaw
            self.severity = severity
            self.dayKey = dayKey
        }
    }

    /// A lifestyle factor of a day (food, activity, sleep, medication, stress, mood, feeling). The
    /// meaning of `valueRaw` / `amount` / `level` per kind is documented on `FactorKind`.
    @Model
    final class FactorReading {
        var id: UUID = UUID()
        var occurredOn: Date = Date()
        var kindRaw: String?
        var valueRaw: String?
        var amount: Double?
        var level: Int?
        var note: String?
        var dayKey: String?

        init(id: UUID = UUID(), occurredOn: Date = .now, kindRaw: String? = nil, valueRaw: String? = nil,
             amount: Double? = nil, level: Int? = nil, note: String? = nil, dayKey: String? = nil) {
            self.id = id
            self.occurredOn = occurredOn
            self.kindRaw = kindRaw
            self.valueRaw = valueRaw
            self.amount = amount
            self.level = level
            self.note = note
            self.dayKey = dayKey
        }
    }

    /// A saved medication (soft-archived, never deleted, so past "taken" marks stay valid).
    @Model
    final class Medication {
        var id: UUID = UUID()
        var name: String?
        var note: String?
        var createdAt: Date = Date()
        var isArchived: Bool? = nil

        init(id: UUID = UUID(), name: String? = nil, note: String? = nil,
             createdAt: Date = .now, isArchived: Bool? = nil) {
            self.id = id
            self.name = name
            self.note = note
            self.createdAt = createdAt
            self.isArchived = isArchived
        }
    }

    /// An insight the user dismissed (append-only; duplicates collapse on read).
    @Model
    final class DismissedInsight {
        var id: UUID = UUID()
        var signalKey: String? = nil
        var dismissedAt: Date = Date()

        init(id: UUID = UUID(), signalKey: String? = nil, dismissedAt: Date = .now) {
            self.id = id
            self.signalKey = signalKey
            self.dismissedAt = dismissedAt
        }
    }

    /// LEGACY, no longer written (issue #41): 1.1.0 kept the insight cache in the synced store. The
    /// cache now lives in the local store; rows found here are deleted (`removeLegacyDerivedRows`).
    @Model
    final class CachedInsight {
        var id: UUID = UUID()
        var signalKey: String? = nil
        var kindRaw: String? = nil
        var windowRaw: String? = nil
        var payload: Data? = nil
        var computedAt: Date = Date()
        var fingerprint: String? = nil

        init(id: UUID = UUID(), signalKey: String? = nil, kindRaw: String? = nil,
             windowRaw: String? = nil, payload: Data? = nil,
             computedAt: Date = .now, fingerprint: String? = nil) {
            self.id = id
            self.signalKey = signalKey
            self.kindRaw = kindRaw
            self.windowRaw = windowRaw
            self.payload = payload
            self.computedAt = computedAt
            self.fingerprint = fingerprint
        }
    }

    /// LEGACY, no longer written (issue #41): 1.1.0 kept one row per imported Health sample in the
    /// synced store. Imports now live in the local store, one row per day and domain; rows found here
    /// are deleted (`removeLegacyDerivedRows`).
    @Model
    final class ImportedSample {
        var id: UUID = UUID()
        var hkSampleUUID: String? = nil
        var day: Date = Date()
        var domainRaw: String? = nil
        var flowRaw: String? = nil
        var sleepHours: Double? = nil
        var sleepQualityRaw: String? = nil
        var activityTypeRaw: String? = nil
        var activityMinutes: Double? = nil
        var ateThatDay: Bool? = nil
        var importedAt: Date = Date()

        init(id: UUID = UUID(), hkSampleUUID: String? = nil, day: Date = Date(),
             domainRaw: String? = nil, flowRaw: String? = nil,
             sleepHours: Double? = nil, sleepQualityRaw: String? = nil,
             activityTypeRaw: String? = nil, activityMinutes: Double? = nil,
             ateThatDay: Bool? = nil, importedAt: Date = .now) {
            self.id = id
            self.hkSampleUUID = hkSampleUUID
            self.day = day
            self.domainRaw = domainRaw
            self.flowRaw = flowRaw
            self.sleepHours = sleepHours
            self.sleepQualityRaw = sleepQualityRaw
            self.activityTypeRaw = activityTypeRaw
            self.activityMinutes = activityMinutes
            self.ateThatDay = ateThatDay
            self.importedAt = importedAt
        }
    }
}
