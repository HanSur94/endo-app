// Requirement: DATA-05 / D-02 / D-04 / SC3 (Phase 9) — the make-or-break manual-wins, per-field,
// nil-honest merge in `Repository.daySnapshots()`. These are the LOAD-BEARING honesty tests:
// `manualWinsOverImported` and `emptyImportLeavesFieldsNil` are non-skippable — manual entry ALWAYS
// wins, imported fills only ABSENT fields, and a denied/empty import NEVER reads as "no symptoms".
//
// The store is an in-memory container (fast, deterministic, no Simulator HealthKit / iCloud); imported
// days are written to the paired local store (issue #41) via `replaceImportedDays` and merged into the SAME `[DaySnapshot]` the engine
// consumes — proving SC1 (imported data reaches the engine) and SC3 (empty/denied contributes nothing).
import Testing
import Foundation
import SwiftData
@testable import EndoApp
import EndoInsights

@Suite("DATA-05 manual-wins, per-field, nil-honest merge (D-02/D-04/SC3)")
struct HealthImportMergeTests {

    private func makeRepo() throws -> SwiftDataRepository {
        let container = try makeModelContainer(inMemory: true)
        return SwiftDataRepository(context: ModelContext(container))
    }

    // A stable, calendar-safe anchor.
    private let day0 = Date(timeIntervalSince1970: 1_700_000_000)

    /// Store one imported day (what the import service does after aggregating a day's samples).
    private func importDay(_ payload: ImportedPayload, domain: HealthDomain, on day: Date, into repo: SwiftDataRepository) throws {
        let key = DayKey.key(for: day)
        try repo.replaceImportedDays(domain: domain, in: key...key,
                                     with: [ImportedDayValue(dayKey: key, domain: domain, payload: payload)])
    }

    // MARK: - importedFillsAbsentManualFields (SC1)

    @Test func importedFillsAbsentManualFields() throws {
        let repo = try makeRepo()
        // No manual sleep/activity/flow/food on the day — only imported values.
        try importDay(.sleep(hours: 7.5), domain: .sleep, on: day0, into: repo)
        try importDay(.workout(type: .cardio, minutes: 30), domain: .workouts, on: day0, into: repo)
        try importDay(.cycle(flowRaw: EndoApp.FlowIntensity.medium.rawValue), domain: .cycle, on: day0, into: repo)
        try importDay(.nutrition(ateThatDay: true), domain: .nutrition, on: day0, into: repo)

        let snap = try #require(try repo.daySnapshots().first)
        #expect(snap.sleepHours == 7.5)
        #expect(snap.sleepQuality == .good)
        #expect(snap.activityType == .cardio)
        #expect(snap.activityMinutes == 30)
        #expect(snap.flow == .medium)
        #expect(!snap.foodTags.isEmpty)   // nutrition presence → a food-presence signal
    }

    // MARK: - manualWinsOverImported (D-02, load-bearing)

    @Test func manualWinsOverImported() throws {
        let repo = try makeRepo()
        // Manual entries across sleep, activity, flow, food.
        try repo.setSleep(hours: 6, quality: .poor, on: day0)
        try repo.setActivity(type: .walking, minutes: 15, intensity: .low, on: day0)
        try repo.setBleeding(intensity: .light, clots: false, on: day0)
        try repo.setFood(tags: [.dairy], freeText: nil, on: day0)
        // Conflicting imported values on the SAME day — must be IGNORED (manual wins, D-02).
        try importDay(.sleep(hours: 9), domain: .sleep, on: day0, into: repo)
        try importDay(.workout(type: .strength, minutes: 90), domain: .workouts, on: day0, into: repo)
        try importDay(.cycle(flowRaw: EndoApp.FlowIntensity.heavy.rawValue), domain: .cycle, on: day0, into: repo)
        try importDay(.nutrition(ateThatDay: true), domain: .nutrition, on: day0, into: repo)

        let snap = try #require(try repo.daySnapshots().first)
        #expect(snap.sleepHours == 6)              // MANUAL, not 9
        #expect(snap.sleepQuality == .poor)        // MANUAL, not .good
        #expect(snap.activityType == .walking)     // MANUAL, not .strength
        #expect(snap.activityMinutes == 15)        // MANUAL, not 90
        #expect(snap.flow == .light)               // MANUAL, not .heavy
        #expect(snap.foodTags == [.dairy])         // MANUAL only, no imported food signal added

        // Every winning field is sourced .manual in the provenance read.
        let sources = try #require(try repo.daySnapshotSources(on: day0))
        #expect(sources.sleep == .manual)
        #expect(sources.activity == .manual)
        #expect(sources.flow == .manual)
        #expect(sources.food == .manual)
    }

    // MARK: - emptyImportLeavesFieldsNil (SC3, the make-or-break)

    @Test func emptyImportLeavesFieldsNil() throws {
        let repo = try makeRepo()
        // A manual-only baseline: only a stress reading on the day, nothing else.
        try repo.setStress(4, on: day0)
        let baseline = try #require(try repo.daySnapshots().first)

        // A denied/empty import = no imported days. It must change NOTHING.
        let changed = try repo.replaceImportedDays(domain: .sleep, in: "2000-01-01"..."2100-01-01", with: [])
        #expect(!changed)

        let after = try #require(try repo.daySnapshots().first)
        // Every field that was nil stays nil — never 0, never a fabricated reading.
        #expect(after.sleepHours == nil)
        #expect(after.sleepQuality == nil)
        #expect(after.activityType == nil)
        #expect(after.activityMinutes == nil)
        #expect(after.flow == nil)
        #expect(after.foodTags.isEmpty)
        #expect(after == baseline)   // the empty import is a no-op against the manual baseline
    }

    // MARK: - importedDayJoinsTheUnion (SC1)

    @Test func importedDayJoinsTheUnion() throws {
        let repo = try makeRepo()
        let manualDay = day0
        let importedOnlyDay = day0.addingTimeInterval(5 * 24 * 60 * 60)   // +5 days, no manual signal
        try repo.setStress(3, on: manualDay)
        try importDay(.sleep(hours: 8), domain: .sleep, on: importedOnlyDay, into: repo)

        let snaps = try repo.daySnapshots()
        #expect(snaps.count == 2, "An imported-only day still produces a DaySnapshot (SC1).")
        let importedSnap = try #require(snaps.first { Calendar.current.isDate($0.day, inSameDayAs: importedOnlyDay) })
        #expect(importedSnap.sleepHours == 8)
    }

    // MARK: - sourceFlagged (D-03)

    @Test func sourceFlagged() throws {
        let repo = try makeRepo()
        // Imported-only sleep — the field must be distinguishable as .appleHealth for the badge.
        try importDay(.sleep(hours: 7), domain: .sleep, on: day0, into: repo)

        let sources = try #require(try repo.daySnapshotSources(on: day0))
        #expect(sources.sleep == .appleHealth)
        // A field with neither manual nor imported data has no source (nil) — never fabricated.
        #expect(sources.flow == nil)
    }

    // MARK: - the sleep band follows the night's total (CR-01)

    @Test func sleepBandFollowsTheNightsTotal() throws {
        let repo = try makeRepo()
        // A night arrives as ONE row with the merged total (see HealthDayAggregationTests for the
        // merging); the coarse band is derived from that total, never from a fragment.
        try importDay(.sleep(hours: 7.5), domain: .sleep, on: day0, into: repo)
        let snap = try #require(try repo.daySnapshots().first)
        #expect(snap.sleepHours == 7.5)
        #expect(snap.sleepQuality == EndoInsights.SleepQuality.good)
    }

    // MARK: - one row per day and domain; a range is replaced as a whole (issue #40)

    @Test func replacingARangeUpdatesInsertsAndRemovesDays() throws {
        let repo = try makeRepo()
        let first = [
            ImportedDayValue(dayKey: "2026-03-01", domain: .sleep, payload: .sleep(hours: 7)),
            ImportedDayValue(dayKey: "2026-03-02", domain: .sleep, payload: .sleep(hours: 6)),
            ImportedDayValue(dayKey: "2026-03-09", domain: .sleep, payload: .sleep(hours: 5)),
        ]
        #expect(try repo.replaceImportedDays(domain: .sleep, in: "2026-03-01"..."2026-03-09", with: first))
        try repo.replaceImportedDays(domain: .workouts, in: "2026-03-02"..."2026-03-02", with: [
            ImportedDayValue(dayKey: "2026-03-02", domain: .workouts, payload: .workout(type: .cardio, minutes: 30)),
        ])

        // Days 1–3 are read again: day 1 unchanged, day 2 changed, day 3 new. Day 9 is outside the range.
        let changed = try repo.replaceImportedDays(domain: .sleep, in: "2026-03-01"..."2026-03-03", with: [
            ImportedDayValue(dayKey: "2026-03-01", domain: .sleep, payload: .sleep(hours: 7)),
            ImportedDayValue(dayKey: "2026-03-02", domain: .sleep, payload: .sleep(hours: 8)),
            ImportedDayValue(dayKey: "2026-03-03", domain: .sleep, payload: .sleep(hours: 4)),
        ])
        #expect(changed)

        let byDay = try repo.importedDaysByKey()
        func sleep(_ key: String) -> Double? { byDay[key]?.first { $0.domainRaw == HealthDomain.sleep.rawValue }?.sleepHours }
        #expect(sleep("2026-03-01") == 7)
        #expect(sleep("2026-03-02") == 8)
        #expect(sleep("2026-03-03") == 4)
        #expect(sleep("2026-03-09") == 5)                       // outside the range: untouched
        #expect(byDay["2026-03-02"]?.count == 2)                // the workout row of another domain survives
        #expect(byDay.values.flatMap { $0 }.count == 5)         // one row per day and domain

        // The samples of day 2 disappear from Health: reading the range again removes the row.
        #expect(try repo.replaceImportedDays(domain: .sleep, in: "2026-03-02"..."2026-03-02", with: []))
        #expect(try repo.importedDaysByKey()["2026-03-02"]?.count == 1)
    }

    @Test func storingTheSameDaysAgainChangesNothing() throws {
        let repo = try makeRepo()
        let days = [ImportedDayValue(dayKey: "2026-03-01", domain: .sleep, payload: .sleep(hours: 7))]
        #expect(try repo.replaceImportedDays(domain: .sleep, in: "2026-03-01"..."2026-03-01", with: days))
        #expect(try !repo.replaceImportedDays(domain: .sleep, in: "2026-03-01"..."2026-03-01", with: days))
    }

    @Test func importedDaysAreNotInTheSyncedStore() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        try importDay(.sleep(hours: 7), domain: .sleep, on: day0, into: repo)
        // The synced store's legacy table stays empty; the row is in the paired local store.
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<CurrentSchema.ImportedSample>()) == 0)
        let local = ModelContext(LocalStore.container(for: container))
        #expect(try local.fetchCount(FetchDescriptor<LocalSchema.HealthDayRecord>()) == 1)
    }
}
