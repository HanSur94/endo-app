// Insight state in `SwiftDataRepository`: the dismissed-insight log (INST-04) and the cached, already
// gated insights of the last computation (D-02/D-14).
import Foundation
import SwiftData
import EndoInsights

extension SwiftDataRepository {

    // MARK: - Phase 6 dismissal CRUD (INST-04, D-09/D-10)

    func dismissInsight(signalKey: String) throws {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling write.
        // APPEND-ONLY: a dismissal is a new event row (the CloudKit "prefer append-only events" rule).
        // Cross-device duplicates collapse harmlessly on read via `Set` (dismissedSignalKeys) — we NEVER
        // dedupe or delete on write.
        context.insert(SchemaV1.DismissedInsight(signalKey: signalKey))
        try commit()
    }

    func dismissedSignalKeys() throws -> Set<String> {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read.
        // Dedupe-on-read: a `Set` collapses any append-only duplicates; drop nil keys (CloudKit-optional).
        return Set(try context.fetch(FetchDescriptor<SchemaV1.DismissedInsight>()).compactMap(\.signalKey))
    }

    // MARK: - Phase 8 cached-insight CRUD (D-02/D-14/D-18)

    func loadCachedInsights() throws -> [Insight] {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling read (T-08-02).
        // Decode each row's payload blob back into an Insight. A nil/corrupt blob is compactMap-SKIPPED
        // (T-08-04 / V5 input validation): a corrupt cache degrades to "recompute", never a fatal read.
        return try context.fetch(FetchDescriptor<SchemaV1.CachedInsight>())
            .compactMap(\.payload)
            .compactMap { try? JSONDecoder().decode(Insight.self, from: $0) }
    }

    func replaceCachedInsights(_ insights: [Insight], computedAt: Date, fingerprint: String) throws {
        assertConsented()   // ONBD-01 / V4 — first statement, like every sibling write (T-08-02).
        // Replace-all (D-04/D-14): delete every existing cache row first so a stale/dismissed insight
        // can never linger, then re-insert one row per insight.
        for old in try context.fetch(FetchDescriptor<SchemaV1.CachedInsight>()) { context.delete(old) }
        for insight in insights {
            // T-08-01: encode ONLY the gated `Insight` (non-causal copy + category signalKey + numeric
            // points) — NEVER a `DaySnapshot` and never note prose.
            let payload = try JSONEncoder().encode(insight)
            context.insert(SchemaV1.CachedInsight(
                signalKey: insight.signalKey,
                kindRaw: insight.kind.rawValue,
                windowRaw: insight.window.rawValue,
                payload: payload,
                computedAt: computedAt,
                fingerprint: fingerprint))
        }
        try commit()
    }
}
