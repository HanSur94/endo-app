// Issue #28 (app side) — no-cycle mode is a period of time, not one switch for the whole history.
import Testing
import Foundation
import SwiftData
import EndoInsights
@testable import EndoApp

@Suite("No-cycle periods: derived from the mode history, per day")
struct NoCyclePeriodTests {

    static let berlin = DayKey.gregorian(in: TimeZone(identifier: "Europe/Berlin")!)

    static func noon(_ key: String) -> Date { DayKey.date(for: key, calendar: berlin)!.addingTimeInterval(12 * 3600) }

    private func makeRepo() throws -> (SwiftDataRepository, ModelContext) {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        return (SwiftDataRepository(context: context, calendar: Self.berlin), context)
    }

    /// A mode change as 1.1.0 wrote it: a timestamp and a mode, no day key.
    private func change(_ key: String, suppressed: Bool, in context: ModelContext) {
        context.insert(CurrentSchema.TreatmentState(
            startedAt: Self.noon(key), modeRaw: suppressed ? "suppressed" : "naturallyCycling"))
    }

    @Test func noHistoryMeansNoPeriods() throws {
        let (repo, _) = try makeRepo()
        #expect(try repo.noCyclePeriods().isEmpty)
        #expect(try repo.isSuppressed() == false)
    }

    @Test func theSwitchOf110BecomesAnOpenPeriodFromTheDayItWasSet() throws {
        let (repo, context) = try makeRepo()
        change("2026-02-10", suppressed: true, in: context)
        try context.save()

        let periods = try repo.noCyclePeriods()
        #expect(periods.map(\.startKey) == ["2026-02-10"])
        #expect(periods.first?.endKey == nil)
        #expect(try repo.isSuppressed())
        // Days before the switch are natural days: they are no longer swept into the mode.
        #expect(periods[0].contains(dayKey: "2026-02-09") == false)
        #expect(periods[0].contains(dayKey: "2026-02-10"))
        #expect(periods[0].contains(dayKey: "2030-01-01"))
    }

    @Test func switchingOffEndsThePeriodTheDayBefore() throws {
        let (repo, context) = try makeRepo()
        change("2026-02-10", suppressed: true, in: context)
        change("2026-02-12", suppressed: true, in: context)      // switched on twice: still one period
        change("2026-05-01", suppressed: false, in: context)
        change("2026-08-15", suppressed: true, in: context)
        try context.save()

        let periods = try repo.noCyclePeriods()
        #expect(periods.map(\.startKey) == ["2026-02-10", "2026-08-15"])
        #expect(periods.map(\.endKey) == ["2026-04-30", nil])
        #expect(periods[0].stateIDs.count == 3)
        #expect(periods[0].start == DayKey.date(for: "2026-02-10", calendar: Self.berlin))
        #expect(periods[0].end == DayKey.date(for: "2026-04-30", calendar: Self.berlin))
    }

    @Test func snapshotsAreFlaggedPerDay() throws {
        let (repo, context) = try makeRepo()
        for key in ["2026-02-01", "2026-03-01", "2026-04-30", "2026-05-01", "2026-06-01"] {
            try repo.setStress(3, on: Self.noon(key))
        }
        change("2026-02-10", suppressed: true, in: context)
        change("2026-05-01", suppressed: false, in: context)
        try context.save()

        let flags = try repo.daySnapshots().map(\.suppressed)
        #expect(flags == [false, true, true, false, false])
        #expect(try repo.isSuppressed() == false)
    }

    @Test func theStartOfTheCurrentPeriodCanBeMovedButNotBeforeThePreviousChange() throws {
        let (repo, context) = try makeRepo()
        change("2026-02-10", suppressed: true, in: context)
        change("2026-05-01", suppressed: false, in: context)
        try context.save()
        try repo.setSuppressed(true)                                   // today
        let today = DayKey.key(for: .now, calendar: Self.berlin)
        #expect(try repo.noCyclePeriods().last?.startKey == today)

        // The treatment really began in July.
        try repo.setCurrentNoCyclePeriodStart(Self.noon("2026-07-01"))
        #expect(try repo.noCyclePeriods().map(\.startKey) == ["2026-02-10", "2026-07-01"])

        // Asking for a day before the previous change keeps the history in order.
        try repo.setCurrentNoCyclePeriodStart(Self.noon("2026-01-01"))
        let periods = try repo.noCyclePeriods()
        #expect(periods.count == 2)
        #expect(periods[0].endKey == "2026-04-30")
        #expect(periods[1].startKey == "2026-05-01")
        // A day in the future is not accepted either.
        try repo.setCurrentNoCyclePeriodStart(Date.now.addingTimeInterval(40 * 86_400))
        #expect(try repo.noCyclePeriods().last?.startKey == today)
    }

    @Test func aFinishedPeriodCanBeRemovedAndTheOthersStay() throws {
        let (repo, context) = try makeRepo()
        change("2026-02-10", suppressed: true, in: context)
        change("2026-05-01", suppressed: false, in: context)
        change("2026-08-15", suppressed: true, in: context)
        try context.save()

        let first = try #require(try repo.noCyclePeriods().first)
        try repo.deleteNoCyclePeriod(first)
        #expect(try repo.noCyclePeriods().map(\.startKey) == ["2026-08-15"])
        #expect(try repo.isSuppressed())

        // The current one is ended with the switch, not removed here.
        let current = try #require(try repo.noCyclePeriods().first)
        try repo.deleteNoCyclePeriod(current)
        #expect(try repo.noCyclePeriods().count == 1)
    }

    @Test func aPeriodSwitchedOnAndOffOnTheSameDayCoversNoDay() throws {
        let (repo, _) = try makeRepo()
        try repo.setSuppressed(true)
        try repo.setSuppressed(false)
        #expect(try repo.noCyclePeriods().isEmpty)
    }

    @Test func cycleEstimatesStartOverAfterAFinishedPeriod() {
        let periods = [
            NoCyclePeriod(startKey: "2026-02-10", endKey: "2026-04-30", stateIDs: [], start: .distantPast, end: .distantPast),
        ]
        let bleeding = ["2026-01-05", "2026-03-01", "2026-04-30", "2026-05-20", "2026-06-18"]
        #expect(NoCyclePeriod.daysForCycleEstimate(bleeding, periods: periods) == ["2026-05-20", "2026-06-18"])
        // No finished period: every day counts (an open one is handled by the "off" state itself).
        let open = [NoCyclePeriod(startKey: "2026-02-10", endKey: nil, stateIDs: [], start: .distantPast, end: nil)]
        #expect(NoCyclePeriod.daysForCycleEstimate(bleeding, periods: open) == bleeding)
        #expect(NoCyclePeriod.daysForCycleEstimate(bleeding, periods: []) == bleeding)
    }

    @Test func modeChangesWrittenNowCarryADayKey() throws {
        let (repo, context) = try makeRepo()
        try repo.setSuppressed(true)
        let state = try #require(try context.fetch(FetchDescriptor<CurrentSchema.TreatmentState>()).first)
        #expect(state.dayKey == DayKey.key(for: state.startedAt, calendar: Self.berlin))
        #expect(state.modeRaw == "suppressed")   // what a device on 1.1.0 reads
    }

    // MARK: - What the engine gets (issues #28, #30)

    @Test func theEngineContextCarriesThePeriodsAndTheMedicationNames() throws {
        let (repo, context) = try makeRepo()
        change("2026-02-10", suppressed: true, in: context)
        change("2026-05-01", suppressed: false, in: context)
        try context.save()
        let kept = try repo.addMedication(name: "Ibuprofen", note: nil)
        let archived = try repo.addMedication(name: "  Naproxen ", note: nil)
        try repo.archiveMedication(archived)

        let engineContext = try repo.insightsContext()
        #expect(engineContext.suppression?.count == 1)
        #expect(engineContext.suppression?.first?.start == DayKey.date(for: "2026-02-10", calendar: Self.berlin))
        #expect(engineContext.suppression?.first?.end == DayKey.date(for: "2026-04-30", calendar: Self.berlin))
        // Archived medications keep their name: past days can still refer to them.
        #expect(engineContext.medicationNames == [kept: "Ibuprofen", archived: "Naproxen"])
    }

    @Test func aUserWhoNeverUsedTheModeIsNeverSuppressed() throws {
        let (repo, _) = try makeRepo()
        // An empty list, not nil: the periods are the source of truth even when there are none.
        #expect(try repo.insightsContext().suppression == [])
    }

    @Test func theFingerprintFollowsThePeriodsAndTheNames() throws {
        let (repo, context) = try makeRepo()
        try repo.setStress(3, on: Self.noon("2026-01-05"))
        let snapshots = try repo.daySnapshots()
        let id = try repo.addMedication(name: "Ibuprofen", note: nil)
        func fingerprint() throws -> String {
            InsightFingerprint.make(snapshots: snapshots, dismissed: [], asOf: Self.noon("2026-12-01"),
                                    context: try repo.insightsContext(), calendar: Self.berlin, language: .en)
        }
        let before = try fingerprint()
        #expect(try fingerprint() == before)

        // A period that touches no logged day still changes what the engine may conclude.
        change("2026-02-10", suppressed: true, in: context)
        change("2026-05-01", suppressed: false, in: context)
        try context.save()
        let withPeriod = try fingerprint()
        #expect(withPeriod != before)

        // Renaming a medication changes the card text.
        let medication = try #require(try context.fetch(FetchDescriptor<CurrentSchema.Medication>()).first { $0.id == id })
        medication.name = "Ibuprofen 400"
        try context.save()
        let renamed = try fingerprint()
        #expect(renamed != withPeriod)
        // The name itself is not in the stored fingerprint.
        #expect(!renamed.contains("Ibuprofen"))
        // Without a context the fingerprint is what it was before this change.
        #expect(InsightFingerprint.make(snapshots: snapshots, dismissed: [], asOf: Self.noon("2026-12-01"), calendar: Self.berlin, language: .en)
                == String(before[..<before.lastIndex(of: "|")!]))
    }
}
