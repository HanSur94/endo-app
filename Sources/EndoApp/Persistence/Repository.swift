// Requirement: DATA-01 / D-22 — the testable persistence seam.
//
// `Repository` is the protocol the rest of the app talks to instead of touching `ModelContext`
// directly, so persistence can be injected and mocked in later phases. `SwiftDataRepository` is the
// concrete SwiftData-backed implementation.
//
// CONSENT PRECONDITION (ONBD-01, D-02): no health record may be read or written before
// `ConsentState == .consented`. The gate is ENFORCED upstream in `AppGate` (the only path that
// constructs the health-data UI is the `.consented` branch). The repository documents and, in
// debug builds, asserts that precondition as a defence-in-depth check — it must never be called
// pre-consent.
import Foundation
import SwiftData
// EndoInsights is the Foundation-only insights package (SC1). The Repository — and ONLY the
// Repository — imports BOTH SwiftData and EndoInsights so it can project `@Model` rows → the
// package's `DaySnapshot` value contract. The package itself never imports SwiftData (D-10/D-14).
import EndoInsights

/// A Sendable, SwiftData-free value snapshot of a calendar day's bleeding (D-12 seam).
///
/// This is the value type Plan 03's pure `CycleMath` and Plan 04's cycle summary consume — it
/// deliberately carries NO `@Model` reference so it can cross actor/concurrency boundaries and be
/// reasoned about without a store. `hadFlow` is `true` when the day has a flow-bearing
/// `BleedingEvent` (a recorded `FlowIntensity`).
struct BleedingDay: Sendable, Equatable {
    /// The calendar day (start-of-day) this snapshot represents.
    var day: Date
    /// Whether the day carries a flow-bearing bleeding event.
    var hadFlow: Bool
}

/// The persistence seam (D-22). Minimal CRUD the walking skeleton needs; grows in later phases.
///
/// Phase 2 (D-12) extends this additively with the symptom / pain-point / bleeding / note / day
/// CRUD the day-log editor writes through, plus the Sendable value-snapshot reads (`bleedingDays`,
/// `isSuppressed`) the derived-cycle math (Plan 03) and cycle summary (Plan 04) consume. Every
/// method MUST NOT be called before consent (ONBD-01); the concrete impl asserts it (V4).
protocol Repository {
    /// Persist a new day entry. MUST NOT be called before consent (ONBD-01).
    func add(_ entry: CurrentSchema.DayEntry) throws
    /// Fetch all persisted day entries. MUST NOT be called before consent (ONBD-01).
    func allDayEntries() throws -> [CurrentSchema.DayEntry]

    // MARK: Phase 2 — day-log write seam (D-12). Severity clamped 0...10; note bounded; consent-gated.

    /// Insert or update the day's reading for `type` (one reading per (day, type)). Severity is
    /// clamped to `0...10` at the seam (V5 input validation).
    func upsertSymptom(type: SymptomType, severity: Int, on day: Date) throws
    /// Remove the day's reading for `type`, if any.
    func removeSymptom(type: SymptomType, on day: Date) throws
    /// Insert or update the day's pain point for `region` (consumed by Plan 04's body map).
    /// Severity clamped `0...10`.
    func setPainPoint(region: BodyRegion, severity: Int, on day: Date) throws
    /// Remove the day's pain point for `region`, if any (an unmarked body-map region).
    func removePainPoint(region: BodyRegion, on day: Date) throws
    /// Upsert (when `intensity != nil`) or remove (when `intensity == nil`) the day's bleeding event.
    func setBleeding(intensity: FlowIntensity?, clots: Bool, on day: Date) throws
    /// Set the day's free-text note on its `DayEntry` (created if absent). Bounded to `maxNoteLength`;
    /// empty -> nil (T-01-05 pattern, T-02-07 DoS guard).
    func setNote(_ text: String?, on day: Date) throws
    /// Delete a whole day's log — symptoms, pain points, bleeding, and the `DayEntry` (Plan 04).
    func deleteDay(_ day: Date) throws

    // MARK: Phase 2 — value-snapshot reads (D-12). Consumed by Plan 03 CycleMath / Plan 04 summary.

    /// One `BleedingDay` per calendar day that has a flow-bearing bleeding event, ascending by day.
    func bleedingDays() throws -> [BleedingDay]
    /// `true` when the latest `TreatmentState` is "suppressed" (CYCL-03 no-cycle mode): the user is in
    /// a no-cycle period NOW. Past days are judged by `noCyclePeriods()` (issue #28).
    func isSuppressed() throws -> Bool
    /// Start (`true`) or end (`false`) a no-cycle period today (CYCL-03, D-09). Appends a timestamped
    /// `TreatmentState`; earlier periods are not changed.
    func setSuppressed(_ suppressed: Bool) throws
    /// Every no-cycle period, oldest first (issue #28). The last one is open-ended while the mode is on.
    func noCyclePeriods() throws -> [NoCyclePeriod]

    // MARK: Phase 3 — factor write seam (D-11). Calendar-bucketed; free-text bounded; consent-gated.

    /// Set the day's food tags (LIFE-01). Replaces the day's existing `.food` readings: one row per
    /// tag, plus one note-bearing `.food` row when `freeText` is non-empty (bounded to `maxNoteLength`).
    func setFood(tags: [FoodTag], freeText: String?, on day: Date) throws
    /// Upsert (or clear, when `type == nil`) the day's single `.activity` reading (LIFE-02).
    func setActivity(type: ActivityType?, minutes: Double?, intensity: ActivityIntensity?, on day: Date) throws
    /// Upsert (or clear, when both `hours` and `quality` are nil) the day's single `.sleep` reading (LIFE-03).
    func setSleep(hours: Double?, quality: SleepQuality?, on day: Date) throws
    /// Insert (taken) or remove (not taken) a `.medication` reading keyed by `medID.uuidString` (D-06).
    func setMedicationTaken(medID: UUID, taken: Bool, on day: Date) throws
    /// Insert (took) or remove (didn't) the day's PRN pain-relief marker (`valueRaw == "prn"`).
    func setPRN(_ took: Bool, on day: Date) throws
    /// Set the day's stress level 0...10 (D-07). `nil` CLEARS — absence ≠ 0. Non-nil clamps 0...10.
    func setStress(_ level: Int?, on day: Date) throws
    /// Set the day's mood 1...5 (D-08). `nil` CLEARS — absence ≠ neutral. Non-nil clamps 1...5.
    func setMood(_ level: Int?, on day: Date) throws
    /// Set the day's feelings (quick 261212-dar). Replaces the day's existing `.emotion` readings: one
    /// row per distinct tag. An empty list CLEARS — a day without feelings carries no `.emotion` row.
    func setEmotions(_ tags: [EmotionTag], on day: Date) throws
    /// Ensure a `DayEntry` anchor exists for the day WITHOUT inventing symptom/factor data (D-15).
    func checkInMarker(on day: Date) throws

    // MARK: Phase 3 — saved-medication CRUD (D-06). Soft-archive only, never hard-delete.

    /// Add a saved medication; returns its new id. Both strings bounded to `maxNoteLength`.
    @discardableResult
    func addMedication(name: String?, note: String?) throws -> UUID
    /// Soft-archive a saved medication (sets `isArchived = true`). Prior `.medication` readings keyed
    /// by its id remain valid — history is never changed (D-06).
    func archiveMedication(_ id: UUID) throws
    /// The non-archived saved medications, sorted by `createdAt` ascending.
    func savedMedications() throws -> [CurrentSchema.Medication]

    // MARK: Phase 3 — factor value-snapshot reads (D-11). Consumed by Phases 5–8 insights.

    /// All `FactorReading`s recorded on `day` (the per-day bucket helper, mirrors `symptomReadings`).
    func factorReadings(on day: Date) throws -> [CurrentSchema.FactorReading]
    /// One `FactorDay` per calendar day with any factor reading, ascending by day. Defensive decode;
    /// honest nil≠0 for stress/mood (D-07/D-08).
    func factorDays() throws -> [FactorDay]

    // MARK: Phase 5 — the @Model → DaySnapshot mapping seam (D-10/D-14, INST-01).

    /// One `EndoInsights.DaySnapshot` per calendar day that carries any logged signal, ascending by
    /// day. This is the ONLY place SwiftData `@Model` rows become the package's value contract (SC1):
    /// symptoms/pain/bleeding/factors → the snapshot, app-enum → package-enum (same raw value), honest
    /// nil≠0, `hasNote` presence-only, `suppressed` set per day from the no-cycle periods (#28). The
    /// insights engine consumes only `[DaySnapshot]` and never touches the store. Consent-gated.
    func daySnapshots() throws -> [DaySnapshot]

    // MARK: Phase 6 — dismissal CRUD (INST-04, D-09/D-10). Consent-gated; append-only; dedupe-on-read.

    /// Durably record that the user dismissed the insight identified by `signalKey` (D-09). APPEND-ONLY:
    /// inserts ONE `DismissedInsight` row — never mutates/dedupes on write (cross-device duplicates
    /// collapse harmlessly on read). MUST NOT be called before consent (ONBD-01).
    func dismissInsight(signalKey: String) throws
    /// The deduped set of all dismissed signalKeys (D-10/D-12). Read-side `Set` dedupe collapses any
    /// append-only duplicates. The insights engine consumes this `Set` in Phase 8. Consent-gated.
    func dismissedSignalKeys() throws -> Set<String>

    // MARK: Phase 8 — cached-insight CRUD (D-02/D-14/D-18). Consent-gated; replace-all on recompute.

    /// Load the cached gated insights (D-02/D-04) — decodes each `CachedInsight.payload` blob back into
    /// an `Insight`. A `nil`/corrupt/undecodable blob is SKIPPED (compactMap), never fatal (T-08-04): a
    /// corrupt cache degrades to "recompute", never a crash. MUST NOT be called before consent (ONBD-01).
    func loadCachedInsights() throws -> [Insight]
    /// Replace the WHOLE cache (D-04 / D-14): delete every existing `CachedInsight` row, then persist one
    /// row per insight (flat `signalKey`/`kindRaw`/`windowRaw` identity columns + a `Codable` `payload`
    /// blob carrying the WHOLE `Insight`). Replace-all (not upsert) so a stale or dismissed insight can
    /// never linger. The blob encodes ONLY the gated `Insight`, never a `DaySnapshot` (T-08-01).
    /// MUST NOT be called before consent (ONBD-01).
    func replaceCachedInsights(_ insights: [Insight], computedAt: Date, fingerprint: String) throws

    // MARK: Phase 9 — imported Health days (DATA-05, D-01/D-02; issues #40/#41). Consent-gated; local store.

    /// Replace the imported days of `domain` inside the inclusive day-key `range` with `days` (one row
    /// per day and domain). NEVER mutates manual-logging rows (D-01). Returns whether anything changed.
    @discardableResult
    func replaceImportedDays(domain: HealthDomain, in range: ClosedRange<String>, with days: [ImportedDayValue]) throws -> Bool
    /// Per-field provenance for `day` (D-03 badge): `.manual` when manual logging supplied the winning
    /// value, `.appleHealth` when an imported value did, `nil` when neither — the merge's source half.
    func daySnapshotSources(on day: Date) throws -> DaySnapshotSource
}

/// SwiftData-backed `Repository` over a `ModelContext`.
struct SwiftDataRepository: Repository {
    let context: ModelContext

    /// - Parameter consentGuard: a closure returning whether consent has been granted. Used only
    ///   for the debug precondition (defence-in-depth); the real gate is `AppGate`. Defaults to
    ///   `true` so call sites that are already inside the consented branch need no extra wiring.
    private let consentGuard: () -> Bool

    /// The calendar whose time zone decides which calendar day "now" is and where a day starts.
    /// Injected so the time-zone behaviour is testable (issue #36); the app uses the device calendar.
    let calendar: Calendar

    init(context: ModelContext, calendar: Calendar = .current, consentGuard: @escaping () -> Bool = { true }) {
        self.context = context
        self.calendar = calendar
        self.consentGuard = consentGuard
    }

    // MARK: - The local store (issue #41)

    /// Created on first use, on the thread that uses it (a `ModelContext` stays on its thread).
    private final class LocalContext { var context: ModelContext? }
    private let localContext = LocalContext()

    /// A context of the LOCAL store paired with this repository's synced store: the insight cache and
    /// the imported Health days. Never mirrored to iCloud. See `LocalStore`.
    var local: ModelContext {
        if let context = localContext.context { return context }
        let context = ModelContext(LocalStore.container(for: self.context.container))
        localContext.context = context
        return context
    }

    // MARK: - One save per edit (issue #39)

    /// Shared by copies of this value, so a setter called inside `saveTogether` sees the open group.
    private final class SaveGroup { var depth = 0 }
    private let saveGroup = SaveGroup()

    /// Every write goes through here: saves at once, or waits for the end of an open `saveTogether`.
    func commit() throws {
        if saveGroup.depth == 0 { try context.save() }
    }

    /// Run several writes and save ONCE at the end. If any of them throws, or the save fails, every
    /// pending change in the context is discarded and the error is rethrown, so the store never keeps
    /// half of an edit and the caller can tell the user.
    func saveTogether(_ changes: () throws -> Void) throws {
        saveGroup.depth += 1
        do {
            try changes()
            saveGroup.depth -= 1
            try commit()
        } catch {
            if saveGroup.depth > 0 { saveGroup.depth -= 1 }
            if saveGroup.depth == 0 { context.rollback() }
            throw error
        }
    }

    func add(_ entry: CurrentSchema.DayEntry) throws {
        assertConsented()
        if entry.dayKey == nil { entry.dayKey = key(entry.date) }
        context.insert(entry)
        try commit()
    }

    func allDayEntries() throws -> [CurrentSchema.DayEntry] {
        assertConsented()
        return try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>())
    }

    // MARK: - Day-bucketing helpers (Calendar-based; no epoch math — research §Don't Hand-Roll)

    static func clampSeverity(_ value: Int) -> Int { min(10, max(0, value)) }

    /// The half-open range `[start of day, start of next day)` in the user's calendar. Same day
    /// semantics as `Calendar.isDate(_:inSameDayAs:)`.
    static func dayBounds(_ day: Date, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return (start, end)
    }

    // MARK: - Calendar days (issue #36)
    //
    // A row belongs to the calendar day in its `dayKey` (`yyyy-MM-dd`). Every write sets the key AND
    // the old date property (local midnight of that day, for devices still on 1.1.0). Rows without a
    // key (written by 1.1.0, or synced from a device still on it) count for the day their stored
    // instant falls on in the current time zone, exactly as before, until `backfillDayKeys` gives them
    // a key that then stays fixed.

    /// The key of the calendar day `day` falls on.
    func key(_ day: Date) -> String { DayKey.key(for: day, calendar: calendar) }

    /// The start of the calendar day `day` falls on: the value written to the old date properties.
    func dayStart(_ day: Date) -> Date { calendar.startOfDay(for: day) }

    /// The start, in the current time zone, of the day a key names (how a stored day is shown).
    func date(forKey key: String) -> Date {
        DayKey.date(for: key, calendar: calendar) ?? calendar.startOfDay(for: .distantPast)
    }

    /// The day a row belongs to: its key, or for a row without one the day of its stored instant.
    func rowKey(_ stored: String?, _ date: Date) -> String {
        DayKey.resolve(stored, fallback: date, calendar: calendar)
    }

    /// How far a row's stored instant can lie from the start of its day in another time zone (zones
    /// span 26 hours), with room to spare. Per-day reads load this window by date, which the store
    /// can filter, then keep the rows whose day key matches.
    static let lookupSlack: TimeInterval = 2 * 86_400

    /// The key of `day` and the instant window that surely contains every row of that day.
    func lookup(_ day: Date) -> (key: String, from: Date, to: Date) {
        let key = key(day)
        let start = date(forKey: key)
        return (key, start.addingTimeInterval(-Self.lookupSlack), start.addingTimeInterval(86_400 + Self.lookupSlack))
    }

    /// All symptom readings recorded on `day` (consumed by the editor preload + edit/delete tests).
    func symptomReadings(on day: Date) throws -> [CurrentSchema.SymptomReading] {
        let (key, from, to) = lookup(day)
        return try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>(
            predicate: #Predicate { $0.occurredOn >= from && $0.occurredOn < to }))
            .filter { rowKey($0.dayKey, $0.occurredOn) == key }
    }

    /// All pain points recorded on `day` (consumed by the body-map preload + SYMP-02 binding tests).
    func painPoints(on day: Date) throws -> [CurrentSchema.PainPoint] {
        let (key, from, to) = lookup(day)
        return try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>(
            predicate: #Predicate { $0.occurredOn >= from && $0.occurredOn < to }))
            .filter { rowKey($0.dayKey, $0.occurredOn) == key }
    }

    func bleedingEvents(on day: Date) throws -> [CurrentSchema.BleedingEvent] {
        let (key, from, to) = lookup(day)
        return try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>(
            predicate: #Predicate { $0.occurredAt >= from && $0.occurredAt < to }))
            .filter { rowKey($0.dayKey, $0.occurredAt) == key }
    }

    func dayEntries(on day: Date) throws -> [CurrentSchema.DayEntry] {
        let (key, from, to) = lookup(day)
        return try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>(
            predicate: #Predicate { $0.date >= from && $0.date < to }))
            .filter { rowKey($0.dayKey, $0.date) == key }
    }

    func dayEntry(on day: Date) throws -> CurrentSchema.DayEntry? {
        try dayEntries(on: day).first
    }

    /// Debug-only defence-in-depth: the repository must never be reached before consent (ONBD-01).
    func assertConsented() {
        assert(consentGuard(), "Repository accessed before consent — health-data processing is gated by AppGate (ONBD-01).")
    }
}
