// GitHub issue #31 — between the store and the backup format: read everything into a `BackupEnvelope`,
// and write an envelope back by id.
//
// Units are converted here and nowhere else:
//  - a day-scoped row's date ⇄ `yyyy-MM-dd` (the calendar day in the device's time zone),
//  - a moment ⇄ an ISO-8601 instant,
//  - a row id ⇄ a lowercase UUID string (Android writes lowercase; iOS reads either case).
import Foundation
import SwiftData
import SwiftUI
import CryptoKit
import UniformTypeIdentifiers

enum BackupService {

    /// What an import did, for the message shown afterwards.
    struct ImportSummary: Equatable, Sendable {
        /// Distinct calendar days that have at least one day-scoped row in the file.
        var days = 0
        /// Rows written (inserted or updated).
        var rows = 0
        /// Rows left out because their day or time could not be read.
        var skipped = 0
    }

    // MARK: - Unit conversions

    /// The Gregorian calendar in the device's time zone: the file's days are ISO dates whatever
    /// calendar the device is set to.
    static var isoCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func dayString(_ date: Date, calendar: Calendar = isoCalendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(fromDay text: String, calendar: Calendar = isoCalendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              dayString(date, calendar: calendar) == text   // rejects 2026-02-31 and the like
        else { return nil }
        return calendar.startOfDay(for: date)
    }

    /// Whole milliseconds, worked out in integers: formatting the fractional seconds of a `Double`
    /// directly can turn .123 into .122, and the same moment must give the same text every time.
    static func instantString(_ date: Date) -> String {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let seconds = Int64((Double(milliseconds) / 1000).rounded(.down))
        let whole = Date(timeIntervalSince1970: TimeInterval(seconds)).formatted(Date.ISO8601FormatStyle())
        return whole.dropLast() + String(format: ".%03dZ", Int(milliseconds - seconds * 1000))
    }

    static func instant(_ text: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text))
            ?? (try? Date.ISO8601FormatStyle().parse(text))
    }

    static func idString(_ id: UUID) -> String { id.uuidString.lowercased() }

    /// The row id for a file id. A UUID in either case is used as it is; any other string gets a UUID
    /// derived from it, so the same file always maps to the same rows.
    static func uuid(fromID text: String) -> UUID {
        if let uuid = UUID(uuidString: text) { return uuid }
        var bytes = Array(SHA256.hash(data: Data(text.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x50   // marked as a name-based UUID
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// A taken-medication row names the medication by its id. iOS matches that text in upper case,
    /// Android in lower case, so it is written lower-case to the file and upper-case to the store.
    private static func medicationValue(_ value: String?, kindRaw: String?, forFile: Bool) -> String? {
        guard kindRaw == FactorKind.medication.rawValue, let value, let uuid = UUID(uuidString: value) else { return value }
        return forFile ? uuid.uuidString.lowercased() : uuid.uuidString
    }

    // MARK: - Store → envelope

    static func makeEnvelope(context: ModelContext, now: Date = .now) throws -> BackupEnvelope {
        var envelope = BackupEnvelope(exportedAt: instantString(now))
        envelope.dayEntries = try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()).map {
            .init(id: idString($0.id), day: DayKey.resolve($0.dayKey, fallback: $0.date, calendar: isoCalendar), note: $0.note)
        }
        envelope.symptomReadings = try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()).map {
            .init(id: idString($0.id), day: DayKey.resolve($0.dayKey, fallback: $0.occurredOn, calendar: isoCalendar), typeRaw: $0.typeRaw, severity: $0.severity, note: $0.note)
        }
        envelope.painPoints = try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>()).map {
            .init(id: idString($0.id), day: DayKey.resolve($0.dayKey, fallback: $0.occurredOn, calendar: isoCalendar), regionRaw: $0.regionRaw, severity: $0.severity)
        }
        envelope.bleedingEvents = try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>()).map {
            .init(id: idString($0.id), day: DayKey.resolve($0.dayKey, fallback: $0.occurredAt, calendar: isoCalendar), flowRaw: $0.flowRaw, note: $0.note, clots: $0.clots)
        }
        envelope.factorReadings = try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>()).map {
            .init(id: idString($0.id), day: DayKey.resolve($0.dayKey, fallback: $0.occurredOn, calendar: isoCalendar), kindRaw: $0.kindRaw,
                  valueRaw: medicationValue($0.valueRaw, kindRaw: $0.kindRaw, forFile: true),
                  amount: $0.amount, level: $0.level, note: $0.note)
        }
        envelope.medications = try context.fetch(FetchDescriptor<CurrentSchema.Medication>()).map {
            .init(id: idString($0.id), name: $0.name, note: $0.note, createdAt: instantString($0.createdAt), isArchived: $0.isArchived)
        }
        envelope.treatmentStates = try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()).map {
            .init(id: idString($0.id), startedAt: instantString($0.startedAt), modeRaw: $0.modeRaw)
        }
        // Imported Health values live in the local store, one row per day and domain (issue #40/#41).
        // They are written in the file's per-sample shape, one entry per row, with an id derived from
        // the day and domain so two exports of the same data are identical.
        let local = ModelContext(LocalStore.container(for: context.container))
        envelope.importedSamples = try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>()).map {
            .init(id: idString(uuid(fromID: "health-day|\($0.dayKey)|\($0.domainRaw)")), hcRecordId: nil,
                  day: $0.dayKey, domainRaw: $0.domainRaw, flowRaw: $0.flowRaw, sleepHours: $0.sleepHours,
                  sleepQualityRaw: $0.sleepHours.map { HealthSampleMapping.sleepQuality(forAsleepHours: $0).rawValue },
                  activityTypeRaw: $0.activityTypeRaw, activityMinutes: $0.activityMinutes,
                  ateThatDay: $0.ateThatDay, importedAt: instantString($0.updatedAt))
        }
        envelope.dismissedInsights = try context.fetch(FetchDescriptor<CurrentSchema.DismissedInsight>()).map {
            .init(id: idString($0.id), signalKey: $0.signalKey, dismissedAt: instantString($0.dismissedAt))
        }
        // A stable order, so two exports of the same data differ only in salt and nonce.
        envelope.dayEntries.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.symptomReadings.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.painPoints.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.bleedingEvents.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.factorReadings.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.medications.sort { $0.id < $1.id }
        envelope.treatmentStates.sort { ($0.startedAt, $0.id) < ($1.startedAt, $1.id) }
        envelope.importedSamples.sort { ($0.day, $0.id) < ($1.day, $1.id) }
        envelope.dismissedInsights.sort { $0.id < $1.id }
        return envelope
    }

    // MARK: - Envelope → store

    /// Write every row of `envelope` by id: a row that exists is updated, any other is inserted. Rows
    /// already in the store and not in the file are left alone, so importing ADDS to what is there, and
    /// importing the same file twice changes nothing the second time. One save; nothing is kept if it
    /// fails. Afterwards rows that say the same thing twice (the same day logged on both sides) are
    /// folded by the rule that also folds duplicates from two synced devices.
    @discardableResult
    static func restore(_ envelope: BackupEnvelope, into context: ModelContext) throws -> ImportSummary {
        var summary = ImportSummary()
        var days = Set<String>()
        let local = ModelContext(LocalStore.container(for: context.container))
        do {
            func existing<Row: PersistentModel>(_ type: Row.Type, id: KeyPath<Row, UUID>) throws -> [UUID: Row] {
                Dictionary(try context.fetch(FetchDescriptor<Row>()).map { ($0[keyPath: id], $0) }, uniquingKeysWith: { first, _ in first })
            }
            func clamped(_ severity: Int?) -> Int? { severity.map { min(10, max(0, $0)) } }
            func bounded(_ note: String?) -> String? {
                note.map { String($0.prefix(SwiftDataRepository.maxNoteLength)) }.flatMap { $0.isEmpty ? nil : $0 }
            }

            var entries = try existing(CurrentSchema.DayEntry.self, id: \.id)
            for dto in envelope.dayEntries {
                guard let day = date(fromDay: dto.day) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = entries[id] ?? { let new = CurrentSchema.DayEntry(id: id); context.insert(new); entries[id] = new; return new }()
                row.date = day
                row.dayKey = dto.day
                row.note = bounded(dto.note)
                days.insert(dto.day); summary.rows += 1
            }

            var symptoms = try existing(CurrentSchema.SymptomReading.self, id: \.id)
            for dto in envelope.symptomReadings {
                guard let day = date(fromDay: dto.day) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = symptoms[id] ?? { let new = CurrentSchema.SymptomReading(id: id); context.insert(new); symptoms[id] = new; return new }()
                row.occurredOn = day
                row.dayKey = dto.day
                row.typeRaw = dto.typeRaw
                row.severity = clamped(dto.severity)
                row.note = bounded(dto.note)
                days.insert(dto.day); summary.rows += 1
            }

            var points = try existing(CurrentSchema.PainPoint.self, id: \.id)
            for dto in envelope.painPoints {
                guard let day = date(fromDay: dto.day) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = points[id] ?? { let new = CurrentSchema.PainPoint(id: id); context.insert(new); points[id] = new; return new }()
                row.occurredOn = day
                row.dayKey = dto.day
                row.regionRaw = dto.regionRaw
                row.severity = clamped(dto.severity)
                days.insert(dto.day); summary.rows += 1
            }

            var bleeding = try existing(CurrentSchema.BleedingEvent.self, id: \.id)
            for dto in envelope.bleedingEvents {
                guard let day = date(fromDay: dto.day) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = bleeding[id] ?? { let new = CurrentSchema.BleedingEvent(id: id); context.insert(new); bleeding[id] = new; return new }()
                row.occurredAt = day
                row.dayKey = dto.day
                row.flowRaw = dto.flowRaw
                row.note = bounded(dto.note)
                row.clots = dto.clots
                days.insert(dto.day); summary.rows += 1
            }

            var factors = try existing(CurrentSchema.FactorReading.self, id: \.id)
            for dto in envelope.factorReadings {
                guard let day = date(fromDay: dto.day) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = factors[id] ?? { let new = CurrentSchema.FactorReading(id: id); context.insert(new); factors[id] = new; return new }()
                row.occurredOn = day
                row.dayKey = dto.day
                row.kindRaw = dto.kindRaw
                row.valueRaw = medicationValue(dto.valueRaw, kindRaw: dto.kindRaw, forFile: false)
                row.amount = dto.amount
                row.level = dto.level
                row.note = bounded(dto.note)
                days.insert(dto.day); summary.rows += 1
            }

            var medications = try existing(CurrentSchema.Medication.self, id: \.id)
            for dto in envelope.medications {
                guard let createdAt = instant(dto.createdAt) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = medications[id] ?? { let new = CurrentSchema.Medication(id: id); context.insert(new); medications[id] = new; return new }()
                row.name = dto.name
                row.note = dto.note
                row.createdAt = createdAt
                row.isArchived = dto.isArchived
                summary.rows += 1
            }

            var states = try existing(CurrentSchema.TreatmentState.self, id: \.id)
            for dto in envelope.treatmentStates {
                guard let startedAt = instant(dto.startedAt) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = states[id] ?? { let new = CurrentSchema.TreatmentState(id: id); context.insert(new); states[id] = new; return new }()
                row.startedAt = startedAt
                row.dayKey = DayKey.key(for: startedAt)
                row.modeRaw = dto.modeRaw
                summary.rows += 1
            }

            // Imported Health values (from this app, or Health Connect records in an Android file): the
            // file has one entry per source record, the local store one row per day and domain. A day and
            // domain that already has a local row is left alone — this device's own Apple Health wins.
            var healthDays: [String: [BackupEnvelope.ImportedSampleDTO]] = [:]
            for dto in envelope.importedSamples {
                guard date(fromDay: dto.day) != nil, instant(dto.importedAt) != nil,
                      let domain = dto.domainRaw, HealthDomain(rawValue: domain) != nil else { summary.skipped += 1; continue }
                healthDays["\(dto.day)|\(domain)", default: []].append(dto)
                days.insert(dto.day); summary.rows += 1
            }
            let existingHealth = Set(try local.fetch(FetchDescriptor<LocalSchema.HealthDayRecord>()).map { "\($0.dayKey)|\($0.domainRaw)" })
            for (key, dtos) in healthDays where !existingHealth.contains(key) {
                guard let first = dtos.first, let domain = first.domainRaw else { continue }
                var seen = Set<String>()
                let unique = dtos.filter { dto in dto.hcRecordId.map { seen.insert($0).inserted } ?? true }
                let row = LocalSchema.HealthDayRecord(dayKey: first.day, domainRaw: domain)
                row.flowRaw = unique.compactMap(\.flowRaw).last
                let sleep = unique.compactMap(\.sleepHours)
                row.sleepHours = sleep.isEmpty ? nil : sleep.reduce(0, +)
                let minutes = unique.compactMap(\.activityMinutes)
                row.activityMinutes = minutes.isEmpty ? nil : minutes.reduce(0, +)
                row.activityTypeRaw = unique.max { ($0.activityMinutes ?? -1) < ($1.activityMinutes ?? -1) }?.activityTypeRaw
                row.ateThatDay = unique.contains { $0.ateThatDay == true } ? true : nil
                row.updatedAt = unique.compactMap { instant($0.importedAt) }.max() ?? .now
                local.insert(row)
            }

            var dismissed = try existing(CurrentSchema.DismissedInsight.self, id: \.id)
            for dto in envelope.dismissedInsights {
                guard let dismissedAt = instant(dto.dismissedAt) else { summary.skipped += 1; continue }
                let id = uuid(fromID: dto.id)
                let row = dismissed[id] ?? { let new = CurrentSchema.DismissedInsight(id: id); context.insert(new); dismissed[id] = new; return new }()
                row.signalKey = dto.signalKey
                row.dismissedAt = dismissedAt
                summary.rows += 1
            }

            try context.save()
            try local.save()
        } catch {
            context.rollback()
            local.rollback()
            throw error
        }
        summary.days = days.count
        _ = try? SwiftDataRepository(context: context).collapseDuplicates()
        return summary
    }
}

/// A backup as a file the system file exporter can save.
struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.data]
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
