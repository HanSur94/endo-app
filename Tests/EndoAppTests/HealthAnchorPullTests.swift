// Requirement: DATA-05 / D-09 (Phase 9) — the anchored-pull end-to-end behaviour, driven entirely
// through the `FixtureHealthDataReading` seam against a real in-memory store. Proves the
// load-bearing Pitfall-5 contracts (dedupe-by-uuid across re-pull, honor HealthKit deletions) and the
// SC3 honesty contract (an empty/denied import writes NOTHING), plus the anchor round-trip + corruption
// safety (T-09-09). No real `HKHealthStore`, no Simulator HealthKit grant.
import Testing
import Foundation
import SwiftData
import HealthKit
@testable import EndoApp

@Suite("DATA-05 anchored pull: dedupe, deletions, empty-safe, anchor round-trip")
struct HealthAnchorPullTests {

    /// An in-memory SchemaV6 container + consent-defaulted repository (consentGuard defaults true).
    private func makeRepo() throws -> SwiftDataRepository {
        let container = try makeModelContainer(inMemory: true)
        return SwiftDataRepository(context: ModelContext(container))
    }

    /// A 7-hour night that ended this morning (counts for today, the wake-up day).
    private func lastNight(uuid: UUID = UUID()) -> HealthSample {
        let midnight = Calendar.current.startOfDay(for: Date())
        return HealthSample(uuid: uuid, start: midnight.addingTimeInterval(-3600), end: midnight.addingTimeInterval(6 * 3600), kind: .asleep)
    }

    /// Wraps the non-Sendable `SwiftDataRepository` so the `@Sendable` persist closure can reach it. The
    /// test single-threads every `await importNew(...)`, so there is no real concurrent access — this
    /// mirrors how `AppDependencies` confines its import repository.
    private final class RepoBox: @unchecked Sendable {
        let repo: SwiftDataRepository
        init(_ repo: SwiftDataRepository) { self.repo = repo }
    }

    /// Build a service wired to a real repo via the production persist seam.
    private func makeService(reader: FixtureHealthDataReading, repo: SwiftDataRepository) -> HealthImportService {
        let box = RepoBox(repo)
        return HealthImportService(
            reader: reader,
            anchorStore: HealthAnchorStore(kv: InMemoryAnchorStore()),
            persist: { domain, range, days in
                try box.repo.replaceImportedDays(domain: domain, in: range, with: days)
            },
            recompute: {})
    }

    // MARK: - Pitfall 5: importing again does not duplicate

    @Test func importingAgain_doesNotDuplicate() async throws {
        let repo = try makeRepo()
        let reader = FixtureHealthDataReading(.seed(samples: [lastNight()]))
        let service = makeService(reader: reader, repo: repo)

        await service.importNew(for: .sleep)
        await service.importNew(for: .sleep)
        // Even a full re-import (a second service with no anchor) leaves one row for the night.
        await makeService(reader: reader, repo: repo).importNew(for: .sleep)

        let rows = try repo.importedDays(on: Date())
        #expect(rows.count == 1)
        #expect(rows.first?.sleepHours == 7)
    }

    // MARK: - Pitfall 5: honor deletions

    @Test func deletedSample_removesTheDay() async throws {
        let repo = try makeRepo()
        let uuid = UUID()
        let reader = FixtureHealthDataReading(.seed(samples: [lastNight(uuid: uuid)]))
        let service = makeService(reader: reader, repo: repo)

        await service.importNew(for: .sleep)
        #expect(try repo.importedDays(on: Date()).count == 1)   // present after the first import

        await reader.applyForTests(deleted: [uuid])
        await service.importNew(for: .sleep)
        #expect(try repo.importedDays(on: Date()).isEmpty)      // deletion honored
    }

    // MARK: - SC3: empty/denied writes nothing

    @Test func emptyFixture_writesNothing() async throws {
        let repo = try makeRepo()
        let service = makeService(reader: FixtureHealthDataReading(.empty), repo: repo)

        await service.importNew(for: .sleep)

        #expect(try repo.importedDaysByKey().isEmpty)   // a denied/empty read contributes NOTHING (SC3)
    }

    // MARK: - T-09-09: anchor round-trip + corruption safety

    @Test func anchor_roundTripsThroughArchiver() async throws {
        let store = HealthAnchorStore(kv: InMemoryAnchorStore())
        #expect(store.anchor(for: .sleep) == nil)   // nothing stored yet

        let anchor = HKQueryAnchor(fromValue: 42)
        store.setAnchor(anchor, for: .sleep)

        #expect(store.anchor(for: .sleep) == anchor)   // survives NSKeyedArchiver → unarchive
        #expect(store.anchor(for: .cycle) == nil)      // per-domain isolation: cycle untouched
    }

    @Test func corruptAnchorBlob_degradesToNilWithoutCrashing() async throws {
        let kv = InMemoryAnchorStore()
        // Write a garbage blob under the sleep anchor key (simulates a corrupt archive, T-09-09).
        kv.set(Data([0x00, 0x01, 0x02, 0x03]), forKey: "health.anchor.sleep")
        let store = HealthAnchorStore(kv: kv)

        #expect(store.anchor(for: .sleep) == nil)   // discard-and-re-backfill — never crashes
    }

    // MARK: - Anchors from the 1.1.0 import format are discarded once (issue #41)

    @Test func anchorsOfAnOlderFormatAreResetOnce() async throws {
        let kv = InMemoryAnchorStore()
        let store = HealthAnchorStore(kv: kv)
        store.setAnchor(HKQueryAnchor(fromValue: 7), for: .sleep)     // as left behind by 1.1.0

        store.resetAnchorsIfFormatChanged()
        #expect(store.anchor(for: .sleep) == nil)                     // the first import starts over

        store.setAnchor(HKQueryAnchor(fromValue: 8), for: .sleep)
        HealthAnchorStore(kv: kv).resetAnchorsIfFormatChanged()       // every later launch: nothing happens
        #expect(store.anchor(for: .sleep) == HKQueryAnchor(fromValue: 8))
    }
}
