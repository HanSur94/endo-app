// Opening the SwiftData store at launch, and what happens when it cannot be opened (issue #33).
import Foundation
import SwiftData

extension AppDependencies {

    /// Open the store for this launch. Never crashes and never loses data silently:
    ///   • local-only: an unreadable store is SET ASIDE (renamed, kept on disk) and a fresh on-disk
    ///     store is created, so logging persists again → `.startedFresh`.
    ///   • CloudKit: the store may be mid-sync, so it is left untouched and the app runs on an
    ///     in-memory store this launch → `.memoryOnly`.
    /// Both states are shown to the user by `StoreHealthBanner`.
    static func openStore(syncMode: SyncMode, inMemory: Bool) -> (container: ModelContainer, health: StoreHealth) {
        do {
            return (try makeModelContainer(syncMode: syncMode, inMemory: inMemory), .persistent)
        } catch {
            // A failure here means the on-disk store could not be opened/migrated at all (e.g. a corrupt
            // or pre-versioning store left by an interrupted run, or an irrecoverable migration error —
            // SwiftData error 134504 "unknown model version").
            //
            // NOTE: only the error TYPE is logged (never `error` verbatim) — SwiftDataError describes
            // the store/migration, not record contents, so no health values are surfaced.
            print("⚠️ OpenEndo: \(syncMode) ModelContainer failed to open (\(type(of: error))); recovering.")
            if setAsideUnreadableStore(syncMode: syncMode, inMemory: inMemory) {
                do {
                    return (try makeModelContainer(syncMode: syncMode, inMemory: inMemory), .startedFresh)
                } catch {
                    print("⚠️ OpenEndo: on-disk recovery failed (\(type(of: error))); using in-memory store.")
                }
            } else {
                print("⚠️ OpenEndo: \(syncMode) store left intact; using in-memory store this launch.")
            }
            do {
                // A UI-test launch asked for an in-memory store; that is not a degraded state.
                return (try makeModelContainer(syncMode: syncMode, inMemory: true),
                        inMemory ? .persistent : .memoryOnly)
            } catch {
                // An in-memory container should never fail; if it does the schema itself is invalid.
                fatalError("Failed to build even an in-memory ModelContainer: \(type(of: error))")
            }
        }
    }

    /// Set an unreadable on-disk store ASIDE so a fresh one can be created — the store is renamed and
    /// kept, never deleted (issue #33). A user (or a later version) can still recover from the kept file.
    ///
    /// Only the `.localOnly` store is touched. With CloudKit sync on, the failing store may be MID-SYNC,
    /// so it is left exactly where it is and `false` is returned: the caller falls back to an in-memory
    /// store for this launch and says so, instead of looping on the same store or pretending it healed.
    ///
    /// The store location is DISCOVERED from a `ModelConfiguration` (the URL SwiftData actually uses)
    /// rather than hardcoding `default.store`; `storeURL` overrides it for tests.
    ///
    /// - Returns: `true` when the on-disk location is free for a fresh store; `false` when the store was
    ///   deliberately left alone (CloudKit, in-memory) or could not be moved.
    static func setAsideUnreadableStore(
        syncMode: SyncMode,
        inMemory: Bool,
        storeURL: URL? = nil,
        now: Date = .now
    ) -> Bool {
        // Nothing on disk for an in-memory (UI-test) store.
        guard !inMemory else { return false }
        guard syncMode == .localOnly else { return false }

        let fm = FileManager.default
        let url = storeURL ?? ModelConfiguration(
            schema: Schema(versionedSchema: CurrentSchema.self), isStoredInMemoryOnly: false,
            groupContainer: .none,   // the same location `makeModelContainer` uses (issue #46)
            cloudKitDatabase: .none
        ).url
        let stamp = Int(now.timeIntervalSince1970)
        // The store plus its SQLite WAL/SHM sidecars (same basename, suffixed) move together.
        for suffix in ["", "-shm", "-wal"] {
            let source = url.deletingLastPathComponent().appending(path: url.lastPathComponent + suffix)
            guard fm.fileExists(atPath: source.path) else { continue }
            let kept = url.deletingLastPathComponent()
                .appending(path: "\(url.lastPathComponent).unreadable-\(stamp)\(suffix)")
            do {
                try fm.moveItem(at: source, to: kept)
            } catch {
                // The main store file must move for a fresh store to be created; a stuck sidecar alone
                // does not block that.
                if suffix.isEmpty { return false }
            }
        }
        return true
    }}
