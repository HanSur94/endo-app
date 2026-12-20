// Issue #41 — the second, local-only store for data that can be rebuilt (insight cache, imported
// Health days): how it is paired with the synced store, that it survives on disk, and that a file
// that cannot be read is rebuilt instead of stopping the app.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("Local store: paired with the synced store, on disk, rebuilt when unreadable")
struct LocalStoreTests {

    private func temporaryURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("local-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(LocalStore.fileName)
    }

    @Test func aContextLeadsBackToItsContainer() throws {
        // The pairing is keyed by the container object a repository's context reports.
        let container = try makeModelContainer(inMemory: true)
        #expect(ModelContext(container).container === container)
        #expect(LocalStore.container(for: ModelContext(container).container) === LocalStore.container(for: container))
    }

    @Test func eachSyncedStoreGetsItsOwnLocalStore() throws {
        let first = try makeModelContainer(inMemory: true)
        let second = try makeModelContainer(inMemory: true)
        #expect(LocalStore.container(for: first) !== LocalStore.container(for: second))

        try SwiftDataRepository(context: ModelContext(first))
            .replaceImportedDays(domain: .sleep, in: "2026-03-10"..."2026-03-10",
                                 with: [ImportedDayValue(dayKey: "2026-03-10", domain: .sleep, payload: .sleep(hours: 7))])
        #expect(try SwiftDataRepository(context: ModelContext(first)).importedDaysByKey().count == 1)
        #expect(try SwiftDataRepository(context: ModelContext(second)).importedDaysByKey().isEmpty)
    }

    @Test func aRegisteredLocalStoreIsUsedAndPersistsOnDisk() throws {
        let url = try temporaryURL()
        do {
            let main = try makeModelContainer(inMemory: true)
            LocalStore.register(LocalStore.open(inMemory: false, url: url), for: main)
            let repo = SwiftDataRepository(context: ModelContext(main))
            try repo.replaceImportedDays(domain: .workouts, in: "2026-03-10"..."2026-03-10", with: [
                ImportedDayValue(dayKey: "2026-03-10", domain: .workouts, payload: .workout(type: .cardio, minutes: 30)),
            ])
        }
        // A later launch: another synced container, the same local file.
        let main = try makeModelContainer(inMemory: true)
        LocalStore.register(LocalStore.open(inMemory: false, url: url), for: main)
        let rows = try SwiftDataRepository(context: ModelContext(main)).importedDaysByKey()["2026-03-10"]
        #expect(rows?.first?.activityMinutes == 30)
    }

    @Test func anUnreadableLocalFileIsRebuilt() throws {
        let url = try temporaryURL()
        try Data("this is not a database".utf8).write(to: url)
        let container = LocalStore.open(inMemory: false, url: url)
        let context = ModelContext(container)
        context.insert(LocalSchema.HealthDayRecord(dayKey: "2026-03-10", domainRaw: HealthDomain.sleep.rawValue))
        try context.save()
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<LocalSchema.HealthDayRecord>()) == 1)
    }

    @Test func theLocalSchemaHoldsOnlyDerivedData() {
        let names = Set(Schema(versionedSchema: LocalSchema.self).entities.map(\.name))
        #expect(names == ["InsightCacheEntry", "HealthDayRecord"])
        // No name is shared with the synced schema.
        #expect(names.isDisjoint(with: Schema(versionedSchema: CurrentSchema.self).entities.map(\.name)))
    }
}
