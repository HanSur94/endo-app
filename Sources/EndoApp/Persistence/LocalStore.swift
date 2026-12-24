// The LOCAL store: derived and device-local data that must never be mirrored to iCloud (issue #41).
//
// The app has two SwiftData stores:
//
//   • the SYNCED store (`makeModelContainer`, `CurrentSchema`): what the user entered. Mirrored to the
//     user's private iCloud database when sync is on.
//   • this LOCAL store (`OpenEndoLocal.store`, `LocalSchemaV1`): the insight cache and the per-day
//     values imported from Apple Health. `cloudKitDatabase: .none`, a file of its own. Both can be
//     rebuilt at any time (by recomputing, or by importing from Health again), so every device keeps
//     its own copy and nothing here is ever uploaded.
//
// Why a second CONTAINER rather than a second configuration of the same container: the synced store
// has a versioned schema and a migration plan that must stay exactly compatible with what 1.1.0
// wrote. Keeping the local models out of that schema means they can change freely, and if the local
// file is ever unreadable it is simply deleted and rebuilt.
import Foundation
import SwiftData

/// The local store's schema. Not synced, so the CloudKit model rules do not apply here; properties are
/// defaulted anyway to keep lightweight changes possible.
enum LocalSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [InsightCacheEntry.self, HealthDayRecord.self] }
}

typealias LocalSchema = LocalSchemaV1

extension LocalSchemaV1 {

    /// One cached, already gated insight of the last computation (replaced as a whole on recompute).
    @Model
    final class InsightCacheEntry {
        var signalKey: String = ""
        var kindRaw: String = ""
        var windowRaw: String = ""
        /// The whole `Insight`, JSON-encoded. Never a `DaySnapshot`, never note text.
        var payload: Data = Data()
        var computedAt: Date = Date()
        var fingerprint: String = ""

        init(signalKey: String, kindRaw: String, windowRaw: String, payload: Data, computedAt: Date, fingerprint: String) {
            self.signalKey = signalKey
            self.kindRaw = kindRaw
            self.windowRaw = windowRaw
            self.payload = payload
            self.computedAt = computedAt
            self.fingerprint = fingerprint
        }
    }

    /// What Apple Health says about ONE calendar day in ONE domain (issue #40): at most one row per
    /// `dayKey` and `domainRaw`, already aggregated (a night's merged sleep, a day's workouts, …).
    /// Only the columns of the row's domain are set.
    @Model
    final class HealthDayRecord {
        /// The calendar day, `yyyy-MM-dd`. For sleep: the day the night ENDS on (the wake-up day).
        var dayKey: String = ""
        var domainRaw: String = ""
        var flowRaw: String?
        var sleepHours: Double?
        var activityTypeRaw: String?
        var activityMinutes: Double?
        var ateThatDay: Bool?
        var updatedAt: Date = Date()

        init(dayKey: String, domainRaw: String) {
            self.dayKey = dayKey
            self.domainRaw = domainRaw
        }
    }
}

enum LocalStore {

    static let fileName = "OpenEndoLocal.store"

    /// Where the local store lives: Application Support, next to (not inside) the synced store.
    static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: fileName)
    }

    /// Build a local container. Always `cloudKitDatabase: .none`, said explicitly: the app ships the
    /// CloudKit entitlement, and an unspecified configuration would be mirrored.
    static func makeContainer(inMemory: Bool, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: LocalSchema.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(
                "OpenEndoLocal", schema: schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        } else {
            let url = url ?? defaultURL
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            configuration = ModelConfiguration("OpenEndoLocal", schema: schema, url: url, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// Open the on-disk local store for the app. It only holds data that can be rebuilt, so a file
    /// that cannot be opened is deleted and created again; if even that fails the app runs on an
    /// in-memory local store for this launch (the cache and the Health import are redone next time).
    static func open(inMemory: Bool, url: URL? = nil) -> ModelContainer {
        if !inMemory {
            if let container = try? makeContainer(inMemory: false, url: url) { return container }
            let url = url ?? defaultURL
            for suffix in ["", "-shm", "-wal"] {
                try? FileManager.default.removeItem(atPath: url.path + suffix)
            }
            if let container = try? makeContainer(inMemory: false, url: url) { return container }
            print("⚠️ OpenEndo: local store could not be opened; using an in-memory one this launch.")
        }
        do {
            return try makeContainer(inMemory: true)
        } catch {
            fatalError("Failed to build an in-memory local ModelContainer: \(type(of: error))")
        }
    }

    // MARK: - Which local store belongs to which synced store

    /// A `SwiftDataRepository` is created from a `ModelContext` of the synced store in many places
    /// (views, the insights coordinator, the import service, tests). Instead of handing a second
    /// context to each of them, the pairing is kept here: the app registers its on-disk local store
    /// for its synced container at launch, and any other container (a test's in-memory store) gets an
    /// in-memory local store of its own the first time it is asked for.
    private final class Pair {
        weak var main: ModelContainer?
        let local: ModelContainer
        init(main: ModelContainer, local: ModelContainer) { self.main = main; self.local = local }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var pairs: [ObjectIdentifier: Pair] = [:]

    /// Pair `local` with the synced container `main` (done once per launch by `AppDependencies`).
    static func register(_ local: ModelContainer, for main: ModelContainer) {
        lock.lock(); defer { lock.unlock() }
        pairs = pairs.filter { $0.value.main != nil }
        pairs[ObjectIdentifier(main)] = Pair(main: main, local: local)
    }

    /// The local container paired with `main`; an in-memory one is created if none was registered.
    static func container(for main: ModelContainer) -> ModelContainer {
        lock.lock(); defer { lock.unlock() }
        // The identifier of a deallocated container can be reused: only a pair whose synced container
        // is still this very object counts.
        if let pair = pairs[ObjectIdentifier(main)], pair.main === main { return pair.local }
        pairs = pairs.filter { $0.value.main != nil }
        let local = open(inMemory: true)
        pairs[ObjectIdentifier(main)] = Pair(main: main, local: local)
        return local
    }
}
