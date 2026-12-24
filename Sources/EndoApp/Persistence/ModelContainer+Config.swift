// Requirement: DATA-01/02/03 — SwiftData container behind the account-aware SyncMode flag (D-10, D-21, D-03).
//
// One enum (`SyncMode`) IS the D-10 feature flag that decides whether the container is local-only
// (Simulator-friendly, no signing, no account) or private-CloudKit synced. The flag lives in
// code/`UserDefaults`, NEVER in the synced store (D-15 / threat T-04-04).
//
// PHASE 4 POSTURE (D-03): `SyncMode` is now ACCOUNT-AWARE. `SyncMode.resolve(_:)` consults the
// injectable `AccountAvailability` seam (NOT Foundation directly) and returns `.cloudKit` only when an
// iCloud account is signed in — otherwise `.localOnly`. The CALLER (composition root, AppDependencies)
// resolves the mode and passes it into `makeModelContainer(syncMode:)` BEFORE construction
// (RESEARCH Pattern 2 / Pitfall P-2). The default `.localOnly` keeps every existing test caller
// compiling unchanged and the local path builds a genuinely `.none` store even with the entitlement
// shipping in the target (P-2 guard, asserted by SyncModeTests).
import Foundation
import SwiftData

/// The local-vs-sync feature flag (D-10). `.localOnly` is the safe default (no entitlement needed).
enum SyncMode {
    case localOnly
    case cloudKit

    /// Account-aware resolution (D-03): `.cloudKit` iff the injected seam reports an iCloud account is
    /// available, else `.localOnly`. The seam (`AccountAvailability`) is mockable so resolution is
    /// unit-tested and CI/UI tests pin `.localOnly` deterministically.
    static func resolve(_ availability: AccountAvailability) -> SyncMode {
        availability.isICloudAvailable ? .cloudKit : .localOnly
    }

    /// Account- AND consent-aware resolution (issue #34): the entries are mirrored to iCloud only
    /// while the user has given consent. `eraseUploadPending` keeps sync on for the short time a
    /// "withdraw and erase" needs to upload its deletions (see `SyncConsent`).
    static func resolve(_ availability: AccountAvailability, consented: Bool, eraseUploadPending: Bool = false) -> SyncMode {
        guard consented || eraseUploadPending else { return .localOnly }
        return resolve(availability)
    }
}

/// The CloudKit container identifier for the private database (D-02/D-21). MUST match the
/// `com.apple.developer.icloud-container-identifiers` value in EndoApp.entitlements. Used only when
/// the caller resolved `syncMode == .cloudKit`.
private let cloudKitContainerIdentifier = "iCloud.app.openendo.ios"

/// Builds the app's `ModelContainer` for the CURRENT schema (`CurrentSchema`) behind the `SyncMode`
/// flag, wiring the additive `EndoMigrationPlan` so a store written by any earlier version migrates
/// forward. This is the SYNCED store (the user's entries); derived and device-local data lives in the
/// separate local store (`LocalStore`).
///
/// - Parameters:
///   - inMemory: when `true`, the store is in-memory only (the test seam used by the round-trip
///     tests — fast, deterministic, no Simulator/iCloud needed). Note: in-memory does NOT exercise
///     migration across a reopen; the migration test uses the `url:` overload below.
///   - url: an explicit on-disk store URL (used by the V1→V2 migration test to reopen the SAME
///     file at a newer schema). When `nil`, SwiftData uses its default store location.
func makeModelContainer(
    syncMode: SyncMode = .localOnly,   // resolved by the caller (composition root) BEFORE construction (P-2)
    inMemory: Bool = false,
    url: URL? = nil
) throws -> ModelContainer {
    let schema = Schema(versionedSchema: CurrentSchema.self)

    // The D-10/D-21 switch: `.private(_:)` ONLY when the CALLER resolved `.cloudKit` (an iCloud account
    // is signed in AND a Team ID is set); `.none` (local-first, no entitlement needed) otherwise. The
    // decision is supplied as a parameter — NOT read from a global — so the local path is genuinely
    // `.none` even with the entitlement shipping in the target (P-2 guard).
    let cloudKitDatabase: ModelConfiguration.CloudKitDatabase =
        (syncMode == .cloudKit) ? .private(cloudKitContainerIdentifier)
                                : .none

    let configuration: ModelConfiguration
    if let url {
        // On-disk at an explicit URL (migration test seam). MUST stay genuinely local: pass
        // `cloudKitDatabase: .none` EXPLICITLY (P-2 guard). Since Phase 4 ships the CloudKit
        // entitlement in the target, the `ModelConfiguration(schema:url:)` initializer would
        // otherwise INFER `.automatic` CloudKit mirroring from the entitlement and silently activate
        // sync on this local-only migration path — the exact P-2 mis-activation. The url overload is
        // local-only by contract, so force `.none` regardless of `syncMode`.
        configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    } else {
        // `groupContainer: .none`, said explicitly (issue #46). The default is `.automatic`: as soon as
        // the app carries an App Group entitlement (it does, for the widget), SwiftData puts the default
        // store into the GROUP container. Users' entries must stay where every version kept them, in the
        // app's own Application Support.
        configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            groupContainer: .none,
            cloudKitDatabase: cloudKitDatabase
        )
    }

    return try ModelContainer(
        for: schema,
        migrationPlan: EndoMigrationPlan.self,
        configurations: configuration
    )
}
