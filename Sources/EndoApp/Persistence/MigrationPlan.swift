// Requirement: D-11/D-10/D-14/D-01 — a SwiftData SchemaMigrationPlan with LIGHTWEIGHT V1→V2, V2→V3,
// V3→V4, V4→V5, V5→V6 stages.
//
// The Phase-2 schema delta is purely additive (BleedingEvent gains an optional `clots`; two new
// models are introduced); the Phase-3 V2→V3 delta is also purely additive (two new models,
// FactorReading + Medication); the Phase-6 V3→V4 delta is purely additive (one new model,
// DismissedInsight — INST-04); the Phase-8 V4→V5 delta is purely additive (one new model,
// CachedInsight — D-02/D-14); the Phase-9 V5→V6 delta is purely additive (one new model,
// ImportedSample — DATA-05/D-01), so `MigrationStage.lightweight` is correct AND sufficient for all.
//
// Pitfall 3 / T-02-02 — why NOT `.custom`: a custom stage's `willMigrate`/`didMigrate` closures do
// NOT fire once CloudKit is enabled (Phase 4). Any data-transform logic placed there would silently
// never run on synced users. For a CloudKit-bound store the forever-rule is: additive + lightweight,
// never custom. (Apple Developer Forums 742899 / 744491 / 748049.)
import Foundation
import SwiftData

/// The app's schema migration plan: V1 → … → V7, all lightweight (additive only). No custom hooks.
enum EndoMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self]
    }

    static var stages: [MigrationStage] {
        [v1toV2, v2toV3, v3toV4, v4toV5, v5toV6, v6toV7]
    }

    /// Purely additive → lightweight. NEVER `.custom` (its hooks don't fire under CloudKit, Phase 4).
    static let v1toV2 = MigrationStage.lightweight(
        fromVersion: SchemaV1.self,
        toVersion: SchemaV2.self
    )

    /// Phase-3 additive stage (FactorReading + Medication). Lightweight; NEVER `.custom`.
    static let v2toV3 = MigrationStage.lightweight(
        fromVersion: SchemaV2.self,
        toVersion: SchemaV3.self
    )

    /// Phase-6 additive stage (DismissedInsight, INST-04). Lightweight; NEVER `.custom`.
    static let v3toV4 = MigrationStage.lightweight(
        fromVersion: SchemaV3.self,
        toVersion: SchemaV4.self
    )

    /// Phase-8 additive stage (CachedInsight, D-02/D-14). Lightweight; NEVER `.custom` — its
    /// `willMigrate`/`didMigrate` hooks do NOT fire under CloudKit (Phase 4), and the delta is purely
    /// additive (one new model), so lightweight is correct AND sufficient. The cache is rebuilt by
    /// recompute at runtime, so no backfill migration is ever needed (RESEARCH Pitfall 3 / T-08-03).
    static let v4toV5 = MigrationStage.lightweight(
        fromVersion: SchemaV4.self,
        toVersion: SchemaV5.self
    )

    /// Phase-9 additive stage (ImportedSample, DATA-05/D-01). Lightweight; NEVER `.custom` — its
    /// `willMigrate`/`didMigrate` hooks do NOT fire under CloudKit (Phase 4), and the delta is purely
    /// additive (one new model), so lightweight is correct AND sufficient. ImportedSample is populated
    /// at RUNTIME by the import service (09-02), so no backfill migration is ever needed (Pitfall 3).
    static let v5toV6 = MigrationStage.lightweight(
        fromVersion: SchemaV5.self,
        toVersion: SchemaV6.self
    )

    /// V6 → V7 (issues #35/#36): the first step onto model classes of their own (`SchemaV7.*`). The delta
    /// is six new optional `dayKey` columns, so lightweight is correct AND sufficient. Existing rows get
    /// their key at RUNTIME (`SwiftDataRepository.backfillDayKeys`), never in a custom stage: custom
    /// stage hooks do not run reliably on a CloudKit-mirrored store, and rows that arrive later from a
    /// device still on 1.1.0 need the same backfill anyway.
    static let v6toV7 = MigrationStage.lightweight(
        fromVersion: SchemaV6.self,
        toVersion: SchemaV7.self
    )
}
