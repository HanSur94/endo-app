// Requirement: DATA-05 (Phase 9) — the Sendable value contracts of the Health import. NOTHING here
// references an `HK*` type: this file imports ONLY Foundation (RESEARCH Pitfall 2 / threat T-09-04).
// A non-`Sendable` `HKSample`/`HKHealthStore` must NEVER escape the isolation domain — the reader maps
// samples to `HealthSample` values BEFORE resuming its continuation.
//
// PROVENANCE (D-03): `ValueSource` is the per-field "where did this come from" flag the merge in 09-02
// stamps onto each `DaySnapshot` field so the UI can render the "from Apple Health" badge.
import Foundation

/// Per-field provenance flag (D-03). A `DaySnapshot` field carries this so the UI knows whether a value
/// was logged manually or imported from Apple Health. (`.none` — "neither present" — is modeled at the
/// merge site, not here; the source of a present value is one of these two cases.)
enum ValueSource: String, Sendable {
    case manual
    case appleHealth
}

/// Per-field provenance for one merged day (D-03). A SEPARATE, app-side read the badge UI (09-03)
/// consumes — kept OUT of the package's `DaySnapshot` so the `EndoInsights` contract (and its engine
/// tests) stay untouched (minimal blast radius). Each field is `.manual` when the day's winning value
/// came from manual logging, `.appleHealth` when it came from an imported sample, or `nil` when NEITHER
/// source contributed (so a denied/empty day fabricates no badge — SC3 honesty extends to provenance).
struct DaySnapshotSource: Sendable, Equatable {
    var flow: ValueSource?
    var sleep: ValueSource?
    var activity: ValueSource?
    var food: ValueSource?
}

/// One raw Health sample as it crosses the `HealthDataReading` seam: a pure `Sendable` value, no `HK*`
/// type. Deliberately small: when it happened and the one thing this app reads from it.
struct HealthSample: Sendable, Equatable {
    /// The stable `HKSample.uuid`.
    let uuid: UUID
    let start: Date
    let end: Date
    let kind: Kind

    enum Kind: Sendable, Equatable {
        /// Cycle (D-14): a menstrual-flow sample that maps to a flow intensity ("no flow" is dropped
        /// by the reader, never fabricated).
        case flow(FlowIntensity)
        /// Sleep (D-15): one sleep-analysis segment in an ASLEEP stage (in-bed and awake segments are
        /// dropped by the reader).
        case asleep
        /// Workouts (D-15): the mapped activity type; the duration is `end - start`.
        case workout(ActivityType)
        /// Nutrition (D-16): a dietary-energy sample. Only its existence is used ("ate that day").
        case dietaryEnergy
    }

    init(uuid: UUID = UUID(), start: Date, end: Date, kind: Kind) {
        self.uuid = uuid
        self.start = start
        self.end = end
        self.kind = kind
    }
}

/// The value of ONE calendar day in ONE domain, aggregated from that day's samples (issue #40). This
/// is what the local store keeps: one row per day and domain instead of one per sample.
enum ImportedPayload: Sendable, Equatable {
    /// Cycle: the day's flow (the heaviest reported that day), as the `FlowIntensity` raw string.
    case cycle(flowRaw: String)
    /// Sleep: the night's asleep hours, overlapping sources merged, counted for the wake-up day.
    case sleep(hours: Double)
    /// Workouts: the day's total minutes (overlaps merged) and the type of the longest session.
    case workout(type: ActivityType, minutes: Double)
    /// Nutrition: presence only. NEVER a fabricated FoodTag or a micronutrient breakdown.
    case nutrition(ateThatDay: Bool)
}

/// One aggregated day as the import service hands it to the store.
struct ImportedDayValue: Sendable, Equatable {
    /// The calendar day, `yyyy-MM-dd`. For sleep: the wake-up day.
    let dayKey: String
    let domain: HealthDomain
    let payload: ImportedPayload
}
