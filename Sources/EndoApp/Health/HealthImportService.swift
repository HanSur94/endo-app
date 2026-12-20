// Requirement: DATA-05 / D-09 / D-12 (Phase 9) — the app-side import orchestrator. It composes the
// injected `HealthDataReading` seam (which already returns ONLY Sendable values — no `HKSample` escapes,
// Pitfall 2), the per-domain `HealthAnchorStore`, a persist closure (the Repository CRUD from Task 2),
// and the Phase-8 `InsightsCoordinator.dataChanged()` recompute seam (D-12 — REUSE it, no new machinery).
//
// SWIFT 6 ISOLATION (RESEARCH Pattern 1): an `actor`. Because the seam returns Sendable values, the
// service itself NEVER touches a non-`Sendable` `HKSample`/`HKHealthStore` — it only sequences seam
// calls. Every injected dependency is `Sendable` so they can be held across the actor's isolation.
//
// CONSENT DEFENCE-IN-DEPTH (threat T-09-08): a `consentGuard` closure gates the whole import. Even
// though the UI is gated behind the `.consented` AppGate branch (09-03) and the Repository CRUD is
// `assertConsented()`-gated, the service refuses to pull or persist when consent is false — never process
// HK data pre-consent.
//
// PRIVACY LOGGING (threat T-09-07): the service NEVER logs sample contents. On a pull error only the
// error TYPE is surfaced (and even that is swallowed gracefully — a failed pull contributes nothing,
// never crashes). Mirrors the InsightsCoordinator no-content-logging posture (T-08-05).
//
// ONE ROW PER DAY AND DOMAIN (issue #40): the service asks the reader what changed, reads the affected
// days in full, aggregates them with the pure `HealthDayAggregation`, and hands whole days to the store.
// The anchor only moves after the days are stored, and it is KEPT when a read fails: a locked phone or
// a busy Health database must not cost a full re-import.
//
// READ-STATUS HONESTY (Pitfall 1, SC3): an empty/denied pull persists nothing and leaves every snapshot
// field nil downstream — it is NOT a "no symptoms" signal.
import Foundation
import SwiftData
import HealthKit   // ONLY for the opaque HKQueryAnchor cursor type the seam vends.

/// The isolated import orchestrator (D-09/D-12). Authorize → what changed → read the affected days →
/// aggregate → store whole days → keep the new anchor → fire the Phase-8 recompute seam. All behind
/// injected, Sendable seams so tests need no real `HKHealthStore`, store, or clock.
actor HealthImportService {

    /// Replace the stored days of one domain inside an inclusive day-key range with `days` (days of the
    /// range that are not in `days` are removed). Returns whether anything in the store changed.
    typealias Persist = @Sendable (_ domain: HealthDomain, _ range: ClosedRange<String>, _ days: [ImportedDayValue]) throws -> Bool

    /// How far back the first import (and a re-read after deletions) goes (D-13).
    static let backfillDays = 365
    /// Automatic refreshes (launch, return to the app) run at most this often.
    static let automaticRefreshInterval: TimeInterval = 15 * 60

    private let reader: HealthDataReading
    /// Per-domain anchor persistence outside CloudKit (D-09).
    private let anchorStore: HealthAnchorStore
    private let persist: Persist
    /// The Phase-8 recompute trigger — `InsightsCoordinator.dataChanged()` (D-12). Called once after an
    /// import that changed stored days.
    private let recompute: @Sendable () -> Void
    /// Defence-in-depth consent gate (T-09-08). `false` ⇒ the service does nothing.
    private let consentGuard: @Sendable () -> Bool
    private let now: @Sendable () -> Date
    private let calendar: @Sendable () -> Calendar

    private var lastAutomaticRefresh: Date?
    private var isRefreshing = false

    init(
        reader: HealthDataReading,
        anchorStore: HealthAnchorStore,
        persist: @escaping Persist,
        recompute: @escaping @Sendable () -> Void,
        consentGuard: @escaping @Sendable () -> Bool = { true },
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: @escaping @Sendable () -> Calendar = { .current }
    ) {
        self.reader = reader
        self.anchorStore = anchorStore
        self.persist = persist
        self.recompute = recompute
        self.consentGuard = consentGuard
        self.now = now
        self.calendar = calendar
    }

    /// Request READ access for `domain` (D-05/D-06). Called ONLY after the in-app rationale "Continue"
    /// (09-03). Consent-gated: pre-consent it is a no-op (T-09-08). A successful return does NOT imply a
    /// grant (read status is hidden, Pitfall 1) — the caller proceeds to `importNew` regardless.
    func requestAuthorization(for domain: HealthDomain) async throws {
        guard consentGuard() else { return }
        try await reader.requestAuthorization(for: domain)
    }

    /// Request READ access for the UNION of every domain in ONE call (WR-05) — at most one system sheet.
    func requestAuthorization() async throws {
        guard consentGuard() else { return }
        try await reader.requestAuthorization()
    }

    /// What one import did, for callers and tests.
    enum Outcome: Equatable, Sendable {
        /// Consent is not given: nothing was read.
        case skipped
        /// Nothing new in Health since the last import.
        case unchanged
        /// The affected days were read and stored; `changedStore` says whether any stored day changed.
        case imported(changedStore: Bool)
        /// Reading or storing failed. The anchor is unchanged, so the next import tries the same again.
        case failed
    }

    /// Import what is new in `domain`. Consent-gated; never crashes on an error (T-09-09/T-09-07).
    @discardableResult
    func importNew(for domain: HealthDomain) async -> Outcome {
        // T-09-08: refuse to process HK data pre-consent.
        guard consentGuard() else { return .skipped }

        let anchor = anchorStore.anchor(for: domain)
        let calendar = calendar()
        let now = now()

        let changes: HealthChanges
        do {
            changes = try await reader.changes(domain, since: anchor)
        } catch {
            // T-09-07: no sample contents are logged. The anchor is KEPT (issue #40): most failures are
            // transient (the Health database is locked while the phone is, a query was interrupted), and
            // discarding the anchor would turn each of them into a full re-import.
            return .failed
        }

        // With an anchor and nothing new there is nothing to read.
        if anchor != nil, changes.isEmpty {
            anchorStore.setAnchor(changes.newAnchor, for: domain)
            return .unchanged
        }

        let range = Self.dayRange(anchor: anchor, changes: changes, now: now, calendar: calendar)
        let values: [ImportedDayValue]
        do {
            let samples = try await reader.samples(domain, in: Self.readInterval(for: range, calendar: calendar))
            // The read interval is wider than the range so every day IN the range is complete; days
            // outside it may be cut off, so they are not stored from this read.
            values = HealthDayAggregation.days(domain, from: samples, calendar: calendar)
                .filter { range.contains($0.dayKey) }
        } catch {
            return .failed   // anchor kept: the same days are read again next time
        }

        let changedStore: Bool
        do {
            // Store BEFORE advancing the anchor — if storing throws, the cursor has not moved past
            // samples we failed to keep, so the next import delivers them again (no silent data loss).
            changedStore = try persist(domain, range, values)
        } catch {
            return .failed
        }
        anchorStore.setAnchor(changes.newAnchor, for: domain)

        // D-12: recompute the insights, but only when a stored day really changed.
        if changedStore { recompute() }
        return .imported(changedStore: changedStore)
    }

    /// Import every domain. `automatic` runs (launch, return to the app) are skipped while another
    /// refresh is running and when the last automatic one is less than 15 minutes old; the Settings
    /// button passes `false` and always runs.
    func refreshAll(automatic: Bool) async {
        guard consentGuard() else { return }
        if automatic {
            if isRefreshing { return }
            if let last = lastAutomaticRefresh, now().timeIntervalSince(last) < Self.automaticRefreshInterval { return }
            lastAutomaticRefresh = now()
        }
        isRefreshing = true
        defer { isRefreshing = false }
        for domain in HealthDomain.allCases {
            await importNew(for: domain)
        }
    }

    // MARK: - Which days an import re-reads (pure, unit-tested)

    /// The inclusive day-key range whose stored days are replaced by this import.
    ///   • first import (no anchor) or deletions: the whole backfill window up to tomorrow — deleted
    ///     samples carry no date, so every day has to be rebuilt;
    ///   • otherwise: from the day of the earliest new sample to the day AFTER the latest one (a sleep
    ///     segment in the evening counts for the next day).
    static func dayRange(anchor: HKQueryAnchor?, changes: HealthChanges, now: Date, calendar: Calendar) -> ClosedRange<String> {
        let today = DayKey.key(for: now, calendar: calendar)
        let tomorrow = DayKey.key(today, addingDays: 1) ?? today
        let windowStart = DayKey.key(today, addingDays: -backfillDays) ?? today
        guard anchor != nil, !changes.hasDeletions, let span = changes.addedSpan else {
            return windowStart...tomorrow
        }
        let first = max(windowStart, DayKey.key(for: span.start, calendar: calendar))
        let lastDay = DayKey.key(for: span.end, calendar: calendar)
        let last = max(first, DayKey.key(lastDay, addingDays: 1) ?? lastDay)
        return first...last
    }

    /// The time span to read so that every day of `range` is complete: from 18:00 two evenings before
    /// the first day (a night belongs to the day it ends on) to the end of the last day.
    static func readInterval(for range: ClosedRange<String>, calendar: Calendar) -> DateInterval {
        let start = DayKey.date(for: DayKey.key(range.lowerBound, addingDays: -1) ?? range.lowerBound, calendar: calendar)
            ?? Date(timeIntervalSince1970: 0)
        let end = DayKey.date(for: DayKey.key(range.upperBound, addingDays: 1) ?? range.upperBound, calendar: calendar)
            ?? start
        return DateInterval(start: start, end: max(start, end))
    }
}
