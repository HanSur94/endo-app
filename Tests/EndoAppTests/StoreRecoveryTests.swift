// Requirement: D-22 resilience — store-recovery safety once CloudKit private sync is live (WR-02), and
// GitHub issue #33: an unreadable store is never deleted and never lost without the user being told.
//
// `AppDependencies.setAsideUnreadableStore` runs when a ModelContainer fails to open. It RENAMES the
// local-only store (kept on disk) so a fresh one can be created; with CloudKit sync on the store may be
// mid-sync, so it is left untouched and the caller falls back to an in-memory store and says so.
import Testing
import Foundation
import SwiftUI
@testable import EndoApp

@MainActor
@Suite("WR-02 / #33 store-recovery safety")
struct StoreRecoveryTests {

    /// A throwaway directory holding a fake store plus its SQLite sidecars.
    private func makeFakeStore() throws -> (dir: URL, store: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = dir.appendingPathComponent("default.store")
        for suffix in ["", "-shm", "-wal"] {
            try Data("bytes\(suffix)".utf8).write(to: dir.appendingPathComponent("default.store" + suffix))
        }
        return (dir, store)
    }

    private func names(in dir: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
    }

    // Local-only: the store is renamed, not deleted, and the original location is free again.
    @Test func localOnly_keepsTheUnreadableStore_underANewName() throws {
        let (dir, store) = try makeFakeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let freed = AppDependencies.setAsideUnreadableStore(
            syncMode: .localOnly, inMemory: false, storeURL: store, now: Date(timeIntervalSince1970: 1_800_000_000))

        #expect(freed)
        #expect(try names(in: dir) == [
            "default.store.unreadable-1800000000",
            "default.store.unreadable-1800000000-shm",
            "default.store.unreadable-1800000000-wal",
        ])
        let kept = dir.appendingPathComponent("default.store.unreadable-1800000000")
        #expect(try Data(contentsOf: kept) == Data("bytes".utf8), "The kept file is the original, byte for byte.")
    }

    // Nothing on disk yet (a first launch that fails for another reason): still fine to create a store.
    @Test func localOnly_withNoStoreOnDisk_isFree() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(AppDependencies.setAsideUnreadableStore(
            syncMode: .localOnly, inMemory: false, storeURL: dir.appendingPathComponent("default.store")))
        #expect(try names(in: dir).isEmpty)
    }

    // CloudKit: the store may be mid-sync — never touch it; signal the caller to fall back.
    @Test func cloudKit_leavesTheStoreUntouched() throws {
        let (dir, store) = try makeFakeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(!AppDependencies.setAsideUnreadableStore(syncMode: .cloudKit, inMemory: false, storeURL: store))
        #expect(try names(in: dir) == ["default.store", "default.store-shm", "default.store-wal"])
    }

    // In-memory (UI-test) store: nothing on disk to move.
    @Test func inMemory_leavesTheStoreUntouched() throws {
        let (dir, store) = try makeFakeStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(!AppDependencies.setAsideUnreadableStore(syncMode: .localOnly, inMemory: true, storeURL: store))
        #expect(try names(in: dir) == ["default.store", "default.store-shm", "default.store-wal"])
    }

    // The environment default is the normal state, so previews and tests show no banner.
    @Test func storeHealth_defaultsToPersistent() {
        #expect(EnvironmentValues().storeHealth == .persistent)
    }
}
