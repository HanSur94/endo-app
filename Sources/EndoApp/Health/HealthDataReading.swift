// Requirement: DATA-05 (Phase 9) — the injectable HealthKit boundary seam. EVERY HealthKit touch in
// the app goes through this protocol; the real `HKHealthStore`-backed conformer (and its actor
// isolation) lands in 09-02, and a deterministic fixture conformer behind a `-uitest-health-*` launch
// arg makes the whole import path E2E-testable on the Simulator (RESEARCH Pattern 2).
//
// SWIFT 6 SEAM CONTRACT (RESEARCH Pitfall 2 / threat T-09-04): the protocol is `Sendable`, and the only
// `HK*` type it references is `HKQueryAnchor` — an OPAQUE, resumable cursor (NSSecureCoding) treated as
// a black box by callers. Every ESCAPING position is a value type: `[HealthSample]` (Sendable
// value structs) and the opaque anchor. No `HKSample`/`HKHealthStore` ever
// crosses this boundary — the real conformer maps samples to values INSIDE its isolation domain before
// returning.
//
// TWO STEPS (issue #40): `changes` asks HealthKit what is new since the stored anchor; `samples` then
// reads the affected days in full, so each day can be aggregated from ALL of its samples (merged sleep
// intervals need the whole night, not just the newly added segment).
//
// READ-STATUS HONESTY CONTRACT (RESEARCH Pitfall 1, the SC3 anchor): a successful return from
// `requestAuthorization(for:)` does NOT mean "granted" for READ types — Apple deliberately hides read
// authorization status so an app cannot probe what health data a user has. "Denied", "not determined",
// and "no data" are INDISTINGUISHABLE for reads. Callers therefore MUST NOT branch on
// `authorizationStatus(for:)` to decide whether to show data: they attempt the `pull`, and if it
// returns nothing they contribute nothing (leave `DaySnapshot` fields nil — NEVER coerce absence to 0).
// A denied/empty read and a granted-but-empty read are handled IDENTICALLY.
import Foundation
import HealthKit

/// The app-side HealthKit boundary (DATA-05). Injected like `Repository`/`NotificationScheduler`; the
/// real conformer wraps a non-`Sendable` `HKHealthStore` inside an isolation domain (09-02), and a
/// fixture conformer feeds deterministic samples for tests (09-02 / UI tests).
///
/// `Sendable` so the seam can be held across isolation domains. The opaque `HKQueryAnchor?` is the only
/// `HK*` type that appears — a black-box cursor, never inspected by callers.
protocol HealthDataReading: Sendable {

    /// Requests READ access for the given domain's types (D-05/D-06; read-only — `toShare: []`). Called
    /// ONLY after the in-app rationale "Continue" (D-06). A successful return does NOT imply the user
    /// granted reads — read status is hidden (Pitfall 1). Callers attempt `pull` next regardless.
    func requestAuthorization(for domain: HealthDomain) async throws

    /// Requests READ access for the UNION of EVERY domain's read types in ONE call (WR-05; read-only —
    /// `toShare: []`). This is the Apple-recommended pattern: a single `requestAuthorization` for all read
    /// types presents at most ONE system sheet, instead of up to four sequential per-domain prompts. Called
    /// ONLY after the in-app rationale "Continue" (D-06); a successful return does NOT imply a grant
    /// (Pitfall 1). Callers then loop `importNew(for:)` per domain.
    func requestAuthorization() async throws

    /// What changed in `domain` since `anchor` (D-09; `anchor == nil` ⇒ everything in the backfill
    /// window counts as new). Cheap: it reports WHEN the new samples are and WHETHER anything was
    /// deleted, not the samples themselves. The caller then reads the affected days with `samples`.
    func changes(_ domain: HealthDomain, since anchor: HKQueryAnchor?) async throws -> HealthChanges

    /// Every sample of `domain` that overlaps `interval`, mapped to `Sendable` values (NO `HKSample`
    /// escapes — Pitfall 2). An empty result means "contribute nothing" — it is NOT a signal of
    /// "no symptoms" (Pitfall 1).
    func samples(_ domain: HealthDomain, in interval: DateInterval) async throws -> [HealthSample]
}

/// The answer of an anchored "what changed" query (issue #40).
struct HealthChanges: Sendable {
    /// The time span covered by the samples added since the anchor; `nil` when none were added.
    var addedSpan: DateInterval?
    /// HealthKit reported deleted samples. Their dates are not known, so the whole window is re-read.
    var hasDeletions: Bool
    /// The resumable cursor to keep once the affected days are stored (D-09).
    var newAnchor: HKQueryAnchor?

    var isEmpty: Bool { addedSpan == nil && !hasDeletions }
}
