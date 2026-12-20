// Requirement: DATA-05 (Phase 9) — the deterministic `HealthDataReading` test double. This is the seam
// that makes the WHOLE import path testable on the Simulator with no real device, no HealthKit grant,
// and no real `HKHealthStore` (RESEARCH Pattern 2). 09-03 selects it under a `-uitest-health-*` launch
// arg for the E2E tests; 09-02 unit tests drive it directly.
//
// PRIVACY/ISOLATION BOUNDARY (threat T-09-06): this fixture NEVER constructs an `HKHealthStore` and
// NEVER runs a real query. It returns ONLY in-memory `HealthSample`s scripted by the test. It is
// the only `HealthDataReading` conformer that can run on a Simulator with no Health data, so it can
// never leak real health data into a store — it has none.
//
// READ-STATUS HONESTY (RESEARCH Pitfall 1, SC3): `.empty` returns NO values — modeling a denied OR a
// granted-but-empty read IDENTICALLY (the two are indistinguishable for reads). A `.empty` import must
// therefore leave every `DaySnapshot` field nil downstream — never fabricate a "no symptoms" reading.
//
// SWIFT 6: `HealthDataReading` is `Sendable`; this conformer holds its scripted state behind an actor so
// the two-pull script (pull #1 = seed, pull #2 = incremental delta) is observed deterministically across
// `await`s without data races. No `HK*` type is produced except the opaque synthetic anchor.
import Foundation
import HealthKit

/// A deterministic, in-memory `HealthDataReading` for tests (RESEARCH Pattern 2). Holds scripted
/// `HealthSample`s and NEVER touches `HKHealthStore` (T-09-06).
///
/// It behaves like HealthKit's anchored query: the first `changes` call of a domain (no anchor) reports
/// everything present; later calls report what tests added or deleted since with `applyForTests`.
final class FixtureHealthDataReading: HealthDataReading {

    enum Fixture: Sendable {
        /// Health "contains" these samples at the start.
        case seed(samples: [HealthSample])
        /// Empty/denied (SC3 / Pitfall 1): nothing. Models a denied OR empty read.
        case empty
    }

    struct ScriptedFailure: Error {}

    private actor State {
        var samples: [HealthSample]
        /// Every later change, in order; each domain remembers how far it has read.
        var log: [(added: [HealthSample], deletedDomains: Set<HealthDomain>)] = []
        var cursor: [HealthDomain: Int] = [:]
        var changesCalls = 0
        var sampleReads: [DateInterval] = []
        var authorizationCalls = 0
        var failChanges = false
        var failSampleReads = false

        init(_ fixture: Fixture) {
            switch fixture {
            case .empty: samples = []
            case let .seed(samples): self.samples = samples
            }
        }

        func recordAuthorization() { authorizationCalls += 1 }

        func apply(added: [HealthSample], deleted: [UUID]) {
            let gone = Set(deleted)
            let deletedDomains = Set(samples.filter { gone.contains($0.uuid) }.map { Self.domain(of: $0) })
            samples.removeAll { gone.contains($0.uuid) }
            samples.append(contentsOf: added)
            log.append((added, deletedDomains))
        }

        func nextChanges(_ domain: HealthDomain, anchor: HKQueryAnchor?) throws -> HealthChanges {
            changesCalls += 1
            if failChanges { throw ScriptedFailure() }
            let newAnchor = HKQueryAnchor(fromValue: changesCalls)
            let from = anchor == nil ? nil : cursor[domain]
            cursor[domain] = log.count
            guard let from else {
                // No anchor: everything present counts as new (the first import, or after a reset).
                return HealthChanges(addedSpan: Self.span(of: samples.filter { Self.domain(of: $0) == domain }),
                                     hasDeletions: false, newAnchor: newAnchor)
            }
            let pending = log[min(from, log.count)...]
            let added = pending.flatMap(\.added).filter { Self.domain(of: $0) == domain }
            return HealthChanges(addedSpan: Self.span(of: added),
                                 hasDeletions: pending.contains { $0.deletedDomains.contains(domain) },
                                 newAnchor: newAnchor)
        }

        func read(_ domain: HealthDomain, in interval: DateInterval) throws -> [HealthSample] {
            sampleReads.append(interval)
            if failSampleReads { throw ScriptedFailure() }
            return samples.filter {
                Self.domain(of: $0) == domain && $0.start < interval.end && $0.end >= interval.start
            }
        }

        func setFailChanges(_ fails: Bool) { failChanges = fails }
        func setFailSampleReads(_ fails: Bool) { failSampleReads = fails }

        static func domain(of sample: HealthSample) -> HealthDomain {
            switch sample.kind {
            case .flow:          return .cycle
            case .asleep:        return .sleep
            case .workout:       return .workouts
            case .dietaryEnergy: return .nutrition
            }
        }

        static func span(of samples: [HealthSample]) -> DateInterval? {
            guard let first = samples.map(\.start).min(), let last = samples.map(\.end).max() else { return nil }
            return DateInterval(start: first, end: max(first, last))
        }
    }

    private let state: State

    init(_ fixture: Fixture) {
        self.state = State(fixture)
    }

    /// No-op authorization that only RECORDS it was called (read status is hidden — Pitfall 1).
    func requestAuthorization(for domain: HealthDomain) async throws {
        await state.recordAuthorization()
    }

    func requestAuthorization() async throws {
        await state.recordAuthorization()
    }

    func changes(_ domain: HealthDomain, since anchor: HKQueryAnchor?) async throws -> HealthChanges {
        try await state.nextChanges(domain, anchor: anchor)
    }

    func samples(_ domain: HealthDomain, in interval: DateInterval) async throws -> [HealthSample] {
        try await state.read(domain, in: interval)
    }

    // MARK: - Test scripting and introspection

    /// Change what Health "contains": the next `changes` call of each affected domain reports it.
    func applyForTests(added: [HealthSample] = [], deleted: [UUID] = []) async {
        await state.apply(added: added, deleted: deleted)
    }
    /// Make every following `changes` call throw (a transient failure).
    func setChangesFailForTests(_ fails: Bool) async { await state.setFailChanges(fails) }
    /// Make every following `samples` read throw (a transient failure after `changes` succeeded).
    func setSampleReadsFailForTests(_ fails: Bool) async { await state.setFailSampleReads(fails) }
    /// How many times `changes` was asked (one per import and domain).
    func changesCountForTests() async -> Int { await state.changesCalls }
    /// The intervals `samples` was asked for, in order.
    func sampleReadsForTests() async -> [DateInterval] { await state.sampleReads }
    /// How many times `requestAuthorization` was called.
    func authorizationCountForTests() async -> Int { await state.authorizationCalls }
}
