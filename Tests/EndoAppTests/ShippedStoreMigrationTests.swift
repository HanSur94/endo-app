// Issue #35/#36/#41 — the proof that a store written by the version on the App Store (1.1.0, schema
// V6) opens with this build, keeps every row, and that the frozen V6 model is still the shipped one.
//
// `Fixtures/shipped-1.1.0-v6.store` was written by the model definitions of the 1.1.0 tag (see
// `ShippedStoreFixtureGenerator`); it is never regenerated from the current sources.
import Testing
import Foundation
import SwiftData
import CoreData
@testable import EndoApp

@Suite("A store written by 1.1.0 opens, migrates and keeps its data")
struct ShippedStoreMigrationTests {

    private static var fixtureURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/shipped-1.1.0-v6.store")
    }

    /// A private copy of the fixture, so a test never changes the committed file.
    private func copyOfShippedStore() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shipped-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("default.store")
        try FileManager.default.copyItem(at: Self.fixtureURL, to: url)
        return url
    }

    private func versionHashes(at url: URL) throws -> [String: Data] {
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        return try #require(metadata[NSStoreModelVersionHashesKey] as? [String: Data])
    }

    // MARK: - The frozen V6 model is the shipped one

    @Test func frozenV6HashesLikeTheShippedStore() throws {
        // Write an empty store with today's frozen SchemaV6 and compare the per-entity version hashes
        // Core Data recorded in it with those in the store 1.1.0 wrote. Any edit to a frozen model
        // (a property added, renamed, retyped) changes its hash and fails here.
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("frozen-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("v6.store")
        do {
            let schema = Schema(versionedSchema: SchemaV6.self)
            let container = try ModelContainer(
                for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let context = ModelContext(container)
            context.insert(SchemaV1.DayEntry(date: .now))
            try context.save()
        }
        let frozen = try versionHashes(at: url)
        let shipped = try versionHashes(at: Self.fixtureURL)
        #expect(!shipped.isEmpty)
        #expect(Set(frozen.keys) == Set(shipped.keys))
        for (entity, hash) in shipped {
            #expect(frozen[entity] == hash, "The frozen model of \(entity) no longer matches what 1.1.0 shipped.")
        }
    }

    @Test func currentSchemaKeepsEveryEntityNameAndOnlyAddsDayKey() throws {
        // CloudKit record types are `CD_<entity name>`: the names must not change, and V7 may only ADD
        // optional fields to what V6 has.
        let v6 = Schema(versionedSchema: SchemaV6.self)
        let v7 = Schema(versionedSchema: SchemaV7.self)
        #expect(Set(v7.entities.map(\.name)) == Set(v6.entities.map(\.name)))
        let withDayKey: Set<String> = ["DayEntry", "BleedingEvent", "SymptomReading", "PainPoint", "FactorReading", "TreatmentState"]
        for old in v6.entities {
            let new = try #require(v7.entities.first { $0.name == old.name })
            let oldNames = Set(old.attributes.map(\.name))
            let newNames = Set(new.attributes.map(\.name))
            #expect(newNames.subtracting(oldNames) == (withDayKey.contains(old.name) ? ["dayKey"] : []), "\(old.name)")
            #expect(oldNames.subtracting(newNames).isEmpty, "\(old.name) lost a field")
            for attribute in new.attributes where !oldNames.contains(attribute.name) {
                #expect(attribute.isOptional, "A new synced field must be optional (CloudKit).")
            }
        }
    }

    @Test func migrationPlanEndsAtTheCurrentSchema() {
        #expect(EndoMigrationPlan.schemas.last?.versionIdentifier == CurrentSchema.versionIdentifier)
        #expect(EndoMigrationPlan.stages.count == EndoMigrationPlan.schemas.count - 1)
    }

    // MARK: - Opening the shipped store

    @Test func shippedStoreOpensAndKeepsEveryRow() throws {
        let url = try copyOfShippedStore()
        let container = try makeModelContainer(url: url)     // the app's own factory + migration plan
        let context = ModelContext(container)

        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DayEntry>()) == ShippedStoreFixture.days.count)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>()) == ShippedStoreFixture.days.count)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.PainPoint>()) == ShippedStoreFixture.days.count)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.BleedingEvent>()) == ShippedStoreFixture.bleedingDays.count)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.FactorReading>()) == ShippedStoreFixture.days.count * 4)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.Medication>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.TreatmentState>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DismissedInsight>()) == 1)
        // The derived rows 1.1.0 kept in the synced store are still there after the migration …
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.CachedInsight>()) == ShippedStoreFixture.cachedInsightCount)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.ImportedSample>()) == ShippedStoreFixture.importedSampleCount)

        // Values, not just counts.
        let noteDay = ShippedStoreFixture.berlinMidnight(
            ShippedStoreFixture.noteDay.year, ShippedStoreFixture.noteDay.month, ShippedStoreFixture.noteDay.day)
        let entries = try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>())
        #expect(entries.first { $0.date == noteDay }?.note == "synthetic note")
        #expect(try context.fetch(FetchDescriptor<CurrentSchema.Medication>()).first?.id == ShippedStoreFixture.medicationID)
        // No row has a day key yet: 1.1.0 did not write one.
        #expect(entries.allSatisfy { $0.dayKey == nil })
    }

    @Test func migratedRowsGetTheDayTheyWereLoggedOn() throws {
        let url = try copyOfShippedStore()
        let container = try makeModelContainer(url: url)
        // The fixture was logged in Berlin; the device is still there when it updates.
        let repo = SwiftDataRepository(context: ModelContext(container), calendar: ShippedStoreFixture.berlinCalendar)

        let total = ShippedStoreFixture.days.count * 7 + ShippedStoreFixture.bleedingDays.count + 2
        #expect(try repo.backfillDayKeys() == total)
        #expect(try repo.backfillDayKeys() == 0, "A second run finds nothing to do and writes nothing.")

        let expected = ShippedStoreFixture.days.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) }
        let context = ModelContext(container)
        let entries = try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>())
        #expect(entries.compactMap(\.dayKey).sorted() == expected)
        // The old date is untouched (a device still on 1.1.0 keeps reading it).
        for entry in entries {
            #expect(entry.dayKey == DayKey.key(for: entry.date, calendar: ShippedStoreFixture.berlinCalendar))
        }
        // The period that crosses the change to summer time (29 March 2026) is five consecutive days.
        let bleeding = try repo.bleedingDays().map { DayKey.key(for: $0.day, calendar: ShippedStoreFixture.berlinCalendar) }
        #expect(bleeding == ShippedStoreFixture.bleedingDays.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) })
        // The no-cycle period 1.1.0 recorded starts on the day the mode was switched on (issue #28).
        let periods = try repo.noCyclePeriods()
        #expect(periods.count == 1)
        #expect(periods.first?.startKey == DayKey.key(for: ShippedStoreFixture.suppressedSince, calendar: ShippedStoreFixture.berlinCalendar))
        #expect(periods.first?.endKey == nil)
    }

    @Test func derivedRowsOf110AreRemovedOnceAndUserDataStays() throws {
        let url = try copyOfShippedStore()
        let container = try makeModelContainer(url: url)
        let context = ModelContext(container)
        let repo = SwiftDataRepository(context: context, calendar: ShippedStoreFixture.berlinCalendar)
        let defaults = UserDefaults(suiteName: "legacy-\(UUID().uuidString)")!
        let now = Date(timeIntervalSince1970: 1_790_000_000)

        let removed = try repo.removeLegacyDerivedRows(defaults: defaults, now: now)
        #expect(removed == ShippedStoreFixture.cachedInsightCount + ShippedStoreFixture.importedSampleCount)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.CachedInsight>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.ImportedSample>()) == 0)
        // Nothing the user entered is touched.
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DayEntry>()) == ShippedStoreFixture.days.count)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.FactorReading>()) == ShippedStoreFixture.days.count * 4)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.DismissedInsight>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CurrentSchema.TreatmentState>()) == 2)

        // A device still on 1.1.0 uploads its cache again: the rows are left alone for 30 days (no
        // two-device delete/re-create loop), and never read by this version.
        context.insert(CurrentSchema.CachedInsight())
        context.insert(CurrentSchema.ImportedSample(hkSampleUUID: UUID().uuidString, day: .now))
        try context.save()
        #expect(try repo.removeLegacyDerivedRows(defaults: defaults, now: now.addingTimeInterval(86_400)) == 0)
        #expect(try repo.loadCachedInsights().isEmpty)
        #expect(try repo.importedDaysByKey().isEmpty)
        #expect(try repo.removeLegacyDerivedRows(defaults: defaults, now: now.addingTimeInterval(31 * 86_400)) == 2)
        // With nothing left there is nothing to do, whenever it runs.
        #expect(try repo.removeLegacyDerivedRows(defaults: defaults, now: now.addingTimeInterval(90 * 86_400)) == 0)
    }

    @Test func snapshotsOfTheMigratedStoreMatchWhatWasLogged() throws {
        let url = try copyOfShippedStore()
        let container = try makeModelContainer(url: url)
        let repo = SwiftDataRepository(context: ModelContext(container), calendar: ShippedStoreFixture.berlinCalendar)
        // Even BEFORE the backfill the days are read correctly on a device that stayed in its zone.
        let snapshots = try repo.daySnapshots()
        #expect(snapshots.count == ShippedStoreFixture.days.count)
        #expect(snapshots.map { DayKey.key(for: $0.day, calendar: ShippedStoreFixture.berlinCalendar) }
                == ShippedStoreFixture.days.map { String(format: "%04d-%02d-%02d", $0.year, $0.month, $0.day) })
        // The imported sleep rows of 1.1.0 are no longer read (the local store is refilled from Health);
        // the manually logged 7.5 h are.
        #expect(snapshots.allSatisfy { $0.sleepHours == 7.5 })
    }
}
