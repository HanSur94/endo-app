// Issue #36 — a logged day is a calendar day, not an instant. These tests log in one time zone and
// read in another, and cross both daylight-saving changes.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("Day keys: a logged day survives time-zone and daylight-saving changes")
struct DayKeyTimeZoneTests {

    static let berlin = DayKey.gregorian(in: TimeZone(identifier: "Europe/Berlin")!)
    static let losAngeles = DayKey.gregorian(in: TimeZone(identifier: "America/Los_Angeles")!)
    static let auckland = DayKey.gregorian(in: TimeZone(identifier: "Pacific/Auckland")!)

    /// `hour`:00 on the given day in `calendar`'s zone.
    static func at(_ key: String, hour: Int = 12, in calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: 0, second: 0, of: DayKey.date(for: key, calendar: calendar)!)!
    }

    private func makeContainer() throws -> ModelContainer { try makeModelContainer(inMemory: true) }

    private func repo(_ container: ModelContainer, _ calendar: Calendar) -> SwiftDataRepository {
        SwiftDataRepository(context: ModelContext(container), calendar: calendar)
    }

    // MARK: - The key itself

    @Test func keyIsTheLocalCalendarDay() {
        let instant = Self.at("2026-03-10", hour: 1, in: Self.berlin)       // 01:00 in Berlin
        #expect(DayKey.key(for: instant, calendar: Self.berlin) == "2026-03-10")
        #expect(DayKey.key(for: instant, calendar: Self.losAngeles) == "2026-03-09")   // still the 9th there
        #expect(DayKey.date(for: "2026-03-10", calendar: Self.berlin) == Self.berlin.startOfDay(for: instant))
    }

    @Test func keysAreGregorianWhateverTheDeviceCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = TimeZone(identifier: "Asia/Bangkok")!
        let instant = Self.at("2026-03-10", in: DayKey.gregorian(in: buddhist.timeZone))
        #expect(DayKey.key(for: instant, calendar: buddhist) == "2026-03-10")   // not 2569-03-10
    }

    @Test func badKeysAreRejected() {
        #expect(DayKey.date(for: "2026-02-31") == nil)
        #expect(DayKey.date(for: "2026-2-3") == nil)
        #expect(DayKey.date(for: "yesterday") == nil)
        #expect(DayKey.key("nonsense", addingDays: 1) == nil)
    }

    @Test func addingDaysCrossesMonthsYearsAndClockChanges() {
        #expect(DayKey.key("2026-02-28", addingDays: 1) == "2026-03-01")
        #expect(DayKey.key("2028-02-28", addingDays: 1) == "2028-02-29")
        #expect(DayKey.key("2026-01-01", addingDays: -1) == "2025-12-31")
        #expect(DayKey.key("2026-03-28", addingDays: 2) == "2026-03-30")   // across 29 March (23-hour day in Berlin)
        #expect(DayKey.resolve("2026-03-10", fallback: .distantPast) == "2026-03-10")
        #expect(DayKey.resolve(nil, fallback: Self.at("2026-03-10", in: Self.berlin), calendar: Self.berlin) == "2026-03-10")
    }

    // MARK: - Berlin → Los Angeles

    @Test func aDayLoggedInBerlinIsTheSameDayInLosAngeles() throws {
        let container = try makeContainer()
        let inBerlin = repo(container, Self.berlin)
        let day = Self.at("2026-03-10", hour: 8, in: Self.berlin)
        try inBerlin.upsertSymptom(type: .pelvicPain, severity: 6, on: day)
        try inBerlin.setBleeding(intensity: .medium, clots: false, on: day)
        try inBerlin.setSleep(hours: 7, quality: .good, on: day)
        try inBerlin.setNote("flight tomorrow", on: day)

        // The user lands in Los Angeles. Berlin midnight is 15:00 or 16:00 of the day BEFORE there.
        let inLA = repo(container, Self.losAngeles)
        let sameDay = Self.at("2026-03-10", in: Self.losAngeles)
        let dayBefore = Self.at("2026-03-09", in: Self.losAngeles)

        #expect(try inLA.symptomReadings(on: sameDay).count == 1)
        #expect(try inLA.symptomReadings(on: dayBefore).isEmpty)
        #expect(try inLA.bleedingEvents(on: sameDay).count == 1)
        #expect(try inLA.dayEntry(on: sameDay)?.note == "flight tomorrow")
        #expect(try inLA.factorDay(on: sameDay)?.sleepHours == 7)
        #expect(try inLA.dayForm(on: sameDay).severities == [.pelvicPain: 6])
        #expect(try inLA.dayForm(on: dayBefore).hasExistingLog == false)

        let snapshots = try inLA.daySnapshots()
        #expect(snapshots.count == 1)
        #expect(snapshots.first?.day == DayKey.date(for: "2026-03-10", calendar: Self.losAngeles))
        #expect(try inLA.bleedingDays().map(\.day) == [DayKey.date(for: "2026-03-10", calendar: Self.losAngeles)!])
        let summaries = try inLA.historySummaries(
            from: DayKey.date(for: "2026-03-09", calendar: Self.losAngeles)!,
            to: DayKey.date(for: "2026-03-11", calendar: Self.losAngeles)!)
        #expect(summaries.keys.sorted() == [DayKey.date(for: "2026-03-10", calendar: Self.losAngeles)!])
    }

    @Test func editingInTheNewZoneUpdatesTheSameRowsInsteadOfDuplicating() throws {
        let container = try makeContainer()
        let inBerlin = repo(container, Self.berlin)
        try inBerlin.upsertSymptom(type: .fatigue, severity: 4, on: Self.at("2026-03-10", in: Self.berlin))
        try inBerlin.setBleeding(intensity: .light, clots: false, on: Self.at("2026-03-10", in: Self.berlin))
        try inBerlin.setStress(3, on: Self.at("2026-03-10", in: Self.berlin))
        try inBerlin.setNote("a", on: Self.at("2026-03-10", in: Self.berlin))

        let inLA = repo(container, Self.losAngeles)
        let day = Self.at("2026-03-10", in: Self.losAngeles)
        try inLA.upsertSymptom(type: .fatigue, severity: 8, on: day)
        try inLA.setBleeding(intensity: .heavy, clots: true, on: day)
        try inLA.setStress(7, on: day)
        try inLA.setNote("b", on: day)

        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.BleedingEvent>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DayEntry>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.FactorReading>()) == 1)
        #expect(try inLA.symptomReadings(on: day).first?.severity == 8)

        // Deleting the day in the new zone removes the rows written in the old one.
        try inLA.deleteDay(day)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DayEntry>()) == 0)
    }

    @Test func aPeriodLoggedInBerlinIsStillOneRunInLosAngelesAndAuckland() throws {
        let container = try makeContainer()
        let inBerlin = repo(container, Self.berlin)
        let keys = ["2026-03-27", "2026-03-28", "2026-03-29", "2026-03-30", "2026-03-31"]   // across 29 March
        for key in keys { try inBerlin.setBleeding(intensity: .medium, clots: false, on: Self.at(key, in: Self.berlin)) }

        for calendar in [Self.berlin, Self.losAngeles, Self.auckland] {
            let days = try repo(container, calendar).bleedingDays().map(\.day)
            #expect(days.map { DayKey.key(for: $0, calendar: calendar) } == keys, "\(calendar.timeZone.identifier)")
            // Consecutive calendar days in that zone: one period, not two fragments or a day lost.
            for (a, b) in zip(days, days.dropFirst()) {
                #expect(calendar.dateComponents([.day], from: a, to: b).day == 1)
            }
        }
    }

    @Test func theOldDateIsStillWrittenForDevicesOn110() throws {
        let container = try makeContainer()
        let day = Self.at("2026-03-10", hour: 20, in: Self.berlin)
        try repo(container, Self.berlin).upsertSymptom(type: .fatigue, severity: 4, on: day)
        try repo(container, Self.berlin).setNote("n", on: day)
        let context = ModelContext(container)
        let reading = try #require(try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()).first)
        #expect(reading.occurredOn == Self.berlin.startOfDay(for: day))   // what 1.1.0 reads and writes
        #expect(reading.dayKey == "2026-03-10")
        let entry = try #require(try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()).first)
        #expect(entry.date == Self.berlin.startOfDay(for: day))
        #expect(entry.dayKey == "2026-03-10")
        #expect(entry.resolvedDayKey == "2026-03-10")
    }

    // MARK: - Daylight saving

    @Test func springForwardAndFallBackDaysEachCountOnce() throws {
        let container = try makeContainer()
        let inBerlin = repo(container, Self.berlin)
        // 29 March 2026 has 23 hours in Berlin, 25 October 2026 has 25.
        for key in ["2026-03-28", "2026-03-29", "2026-03-30", "2026-10-24", "2026-10-25", "2026-10-26"] {
            // Logged late in the evening, the riskiest moment for an instant-based day.
            try inBerlin.upsertSymptom(type: .pelvicPain, severity: 5, on: Self.at(key, hour: 23, in: Self.berlin))
        }
        let snapshots = try inBerlin.daySnapshots()
        #expect(snapshots.map { DayKey.key(for: $0.day, calendar: Self.berlin) }
                == ["2026-03-28", "2026-03-29", "2026-03-30", "2026-10-24", "2026-10-25", "2026-10-26"])
        for key in ["2026-03-29", "2026-10-25"] {
            #expect(try inBerlin.symptomReadings(on: Self.at(key, hour: 1, in: Self.berlin)).count == 1)
            #expect(try inBerlin.symptomReadings(on: Self.at(key, hour: 22, in: Self.berlin)).count == 1)
        }
        // The summaries of the long October day: one day, one symptom.
        let summaries = try inBerlin.historySummaries(
            from: DayKey.date(for: "2026-10-24", calendar: Self.berlin)!,
            to: DayKey.date(for: "2026-10-27", calendar: Self.berlin)!)
        #expect(summaries.count == 3)
        #expect(summaries.values.allSatisfy { $0.symptomCount == 1 })
    }

    // MARK: - Rows written by 1.1.0 (no key)

    @Test func rowsWithoutAKeyAreBackfilledWithTheDeviceDayAndThenStayPut() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        // As 1.1.0 wrote it in Berlin: local midnight, no key.
        let midnight = DayKey.date(for: "2026-03-10", calendar: Self.berlin)!
        context.insert(CurrentSchema.SymptomReading(occurredOn: midnight, typeRaw: SymptomType.fatigue.rawValue, severity: 4))
        context.insert(CurrentSchema.DayEntry(date: midnight))
        try context.save()

        // The update is installed while the device is still in Berlin.
        #expect(try repo(container, Self.berlin).backfillDayKeys() == 2)

        // Later, in Los Angeles, the day has not moved.
        let inLA = repo(container, Self.losAngeles)
        #expect(try inLA.symptomReadings(on: Self.at("2026-03-10", in: Self.losAngeles)).count == 1)
        #expect(try inLA.backfillDayKeys() == 0)
        // Logging the same symptom for that day updates the row from 1.1.0, it does not add a second.
        try inLA.upsertSymptom(type: .fatigue, severity: 9, on: Self.at("2026-03-10", in: Self.losAngeles))
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>()) == 1)
    }

    @Test func duplicatesAcrossZonesAreFoldedByDayKey() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        // Two devices logged the same day and symptom; their instants differ by nine hours.
        context.insert(CurrentSchema.SymptomReading(
            occurredOn: DayKey.date(for: "2026-03-10", calendar: Self.berlin)!,
            typeRaw: SymptomType.fatigue.rawValue, severity: 4, dayKey: "2026-03-10"))
        context.insert(CurrentSchema.SymptomReading(
            occurredOn: DayKey.date(for: "2026-03-10", calendar: Self.losAngeles)!,
            typeRaw: SymptomType.fatigue.rawValue, severity: 7, dayKey: "2026-03-10"))
        // The same instant-day in Berlin but ANOTHER logged day: must not be folded.
        context.insert(CurrentSchema.SymptomReading(
            occurredOn: DayKey.date(for: "2026-03-11", calendar: Self.berlin)!,
            typeRaw: SymptomType.fatigue.rawValue, severity: 2, dayKey: "2026-03-11"))
        try context.save()

        #expect(try repo(container, Self.berlin).collapseDuplicates() == 1)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>()) == 2)
    }

    // MARK: - Export

    @Test func exportsUseTheLoggedDayInAnyZone() throws {
        let container = try makeContainer()
        try repo(container, Self.berlin).upsertSymptom(type: .fatigue, severity: 4, on: Self.at("2026-03-10", in: Self.berlin))
        let csv = try DataExportCSV.make(context: ModelContext(container), calendar: Self.losAngeles)
        #expect(csv.contains("2026-03-10"))
        #expect(!csv.contains("2026-03-09"))
        let envelope = try BackupService.makeEnvelope(context: ModelContext(container))
        #expect(envelope.symptomReadings.map(\.day) == ["2026-03-10"])
    }
}
