// Requirement: DATA-05 / D-09 / D-13 (Phase 9, Plan 09-03) — the REAL `HealthDataReading`: the only
// conformer that touches an actual `HKHealthStore`. It is the production counterpart to the 09-02
// `FixtureHealthDataReading` test double; `AppDependencies` selects this one on a normal launch and the
// fixture under `-uitest-health-*`.
//
// SWIFT 6 ISOLATION (RESEARCH Pattern 1 / Pitfall 2 / threat T-09-04+T-09-11): `HKHealthStore` and
// `HKSample` are NOT `Sendable`. They MUST never escape an isolation domain. This file wraps the store
// in a dedicated `@globalActor` (`HealthStoreActor`) so every store touch is serialized on one isolated
// executor, and the anchored query's results handler MAPS `HKSample` → `Sendable` `ImportedSampleValue`
// BEFORE resuming the continuation (Pitfall 2). The only `HK*` value that crosses the seam is the opaque
// `HKQueryAnchor` cursor — exactly as the `HealthDataReading` contract promises.
//
// READ-ONLY (threat T-09-14): `requestAuthorization` passes `toShare: []` — never a write/share set —
// matching the read-only entitlement + the share-only Info.plist usage string. We do NOT request, and
// the app does NOT carry, any HealthKit write capability (write-back is PLAT-01, deferred).
//
// READ-STATUS HONESTY (Pitfall 1, SC3): a successful `requestAuthorization` return does NOT mean
// "granted" for reads — Apple hides read status. We NEVER branch on `authorizationStatus(for:)` for
// reads. We attempt the `pull`; an empty result contributes nothing (every snapshot field stays nil),
// which is NOT a "no symptoms" signal.
//
// AVAILABILITY (RESEARCH): `HKHealthStore.isHealthDataAvailable()` is false on iPad/Mac/unsupported
// devices — there `requestAuthorization` no-ops and `pull` returns empty, so the app stays fully usable.
//
// SDK NOTE (RESEARCH A4): the `requestAuthorization(toShare:read:)` async overload (iOS 15+) and the
// `HKAnchoredObjectQuery` results-handler init are confirmed against the Xcode 26 / iOS 18 SDK at build.
import Foundation
import HealthKit

/// The dedicated isolation domain for every `HKHealthStore` touch (RESEARCH Pattern 1). A `@globalActor`
/// (rather than wrapping the store inside `SystemHealthDataReading` itself as an actor) lets the store be
/// a single, serialized, app-wide resource while `SystemHealthDataReading` stays a plain `Sendable` seam.
@globalActor
actor HealthStoreActor {
    static let shared = HealthStoreActor()
}

/// The real, `HKHealthStore`-backed `HealthDataReading` (DATA-05). `Sendable` so it can be held across
/// isolation domains like the fixture; the non-`Sendable` store lives entirely behind `@HealthStoreActor`.
final class SystemHealthDataReading: HealthDataReading {

    /// The one `HKHealthStore`. Isolated to `@HealthStoreActor` so it is only ever touched on that
    /// actor's executor — it never escapes, satisfying the Swift 6 non-`Sendable` constraint (Pitfall 2).
    @HealthStoreActor private let store = HKHealthStore()

    init() {}

    /// Request READ access for `domain` (D-05/D-06; read-only — `toShare: []`). Called ONLY after the
    /// in-app rationale "Continue" (D-06). On a device with no HealthKit (`isHealthDataAvailable()` false)
    /// this is a no-op so the app stays usable. A successful return does NOT imply a grant (Pitfall 1) —
    /// the caller proceeds to `pull` regardless.
    @HealthStoreActor
    func requestAuthorization(for domain: HealthDomain) async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }   // iPad/Mac/unsupported → no-op.
        // READ-ONLY (T-09-14): toShare is empty. We never request write access.
        try await store.requestAuthorization(toShare: [], read: domain.readTypes)
    }

    /// Request READ access for the UNION of every domain's read types in ONE call (WR-05). One
    /// `HKHealthStore.requestAuthorization` over the combined read set presents at most a single system
    /// sheet — the Apple-recommended pattern — instead of up to four sequential per-domain prompts.
    @HealthStoreActor
    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }   // iPad/Mac/unsupported → no-op.
        // Union of all domains' minimum read sets (D-14/D-15/D-16). READ-ONLY (T-09-14): toShare empty.
        let readTypes = Set(HealthDomain.allCases.flatMap { $0.readTypes })
        try await store.requestAuthorization(toShare: [], read: readTypes)
    }

    /// What changed in `domain` since `anchor` (D-09). `anchor == nil` ⇒ the D-13 365-day window. The
    /// results handler reduces the samples to their time span and the deletions to a flag BEFORE
    /// resuming the continuation, so NO `HKSample`/`HKHealthStore` ever escapes (Pitfall 2).
    @HealthStoreActor
    func changes(_ domain: HealthDomain, since anchor: HKQueryAnchor?) async throws -> HealthChanges {
        // No HealthKit on this device → nothing changed (app stays usable, SC3). The anchor is carried
        // through unchanged so we never fabricate a cursor advance.
        guard HKHealthStore.isHealthDataAvailable() else {
            return HealthChanges(addedSpan: nil, hasDeletions: false, newAnchor: anchor)
        }
        let predicate: NSPredicate? = anchor == nil
            ? HKQuery.predicateForSamples(
                withStart: Calendar.current.date(byAdding: .day, value: -HealthImportService.backfillDays, to: .now),
                end: nil,
                options: [])
            : nil

        let healthStore = store   // bound on @HealthStoreActor; the query executes on this isolated store.
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKAnchoredObjectQuery(
                type: domain.sampleType,
                predicate: predicate,
                anchor: anchor,
                limit: HKObjectQueryNoLimit
            ) { _, samples, deleted, newAnchor, error in
                if let error {
                    // T-09-07: surface the error to the caller (which keeps its anchor); no contents.
                    continuation.resume(throwing: error)
                    return
                }
                var span: DateInterval?
                if let samples, let first = samples.map(\.startDate).min(), let last = samples.map(\.endDate).max() {
                    span = DateInterval(start: first, end: max(first, last))
                }
                continuation.resume(returning: HealthChanges(
                    addedSpan: span, hasDeletions: !(deleted ?? []).isEmpty, newAnchor: newAnchor))
            }
            healthStore.execute(query)
        }
    }

    /// Every sample of `domain` overlapping `interval`, mapped to `Sendable` values inside the handler.
    @HealthStoreActor
    func samples(_ domain: HealthDomain, in interval: DateInterval) async throws -> [HealthSample] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: [])
        let healthStore = store
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: domain.sampleType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                // MAP TO VALUE TYPES HERE — inside the handler, before resuming (Pitfall 2). `compactMap`
                // drops any sample that maps to nothing (a "no flow" value, an awake segment), so absence
                // is never coerced into a fabricated value (SC3 honesty at the mapping edge).
                continuation.resume(returning: (samples ?? []).compactMap { Self.value(from: $0, domain: domain) })
            }
            healthStore.execute(query)
        }
    }

    // MARK: - HKSample → HealthSample mapping (runs INSIDE the isolation domain)

    /// Map one `HKSample` to a `Sendable` `HealthSample`, or `nil` when the sample carries nothing this
    /// domain represents. The value decoding is the pure `HealthSampleMapping` tables (D-14/D-15/D-16).
    /// Which calendar day a sample counts for is decided later, by `HealthDayAggregation`.
    private static func value(from sample: HKSample, domain: HealthDomain) -> HealthSample? {
        let kind: HealthSample.Kind
        switch domain {
        case .cycle:
            guard let category = sample as? HKCategorySample,
                  let flow = HealthSampleMapping.flowIntensity(fromMenstrualFlowValue: category.value)
            else { return nil }
            kind = .flow(flow)
        case .sleep:
            // Only ASLEEP stages count; in-bed and awake segments are dropped.
            guard let category = sample as? HKCategorySample,
                  HealthSampleMapping.isAsleep(sleepAnalysisValue: category.value) else { return nil }
            kind = .asleep
        case .workouts:
            guard let workout = sample as? HKWorkout else { return nil }
            kind = .workout(HealthSampleMapping.activityType(from: workout.workoutActivityType))
        case .nutrition:
            guard sample is HKQuantitySample else { return nil }
            kind = .dietaryEnergy
        }
        return HealthSample(uuid: sample.uuid, start: sample.startDate, end: sample.endDate, kind: kind)
    }
}
