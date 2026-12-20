// Requirement: DATA-05 / D-12 / T-09-08 (Phase 9), issue #40 — the import orchestration contract,
// isolated from the real store via SPY closures so the assertions are deterministic and store-free:
//   (a) an import that changes stored days fires the recompute seam EXACTLY ONCE (D-12), one that
//       changes nothing does not fire it,
//   (b) an empty/denied import calls through without crashing and stores nothing (SC3),
//   (c) the consent guard is honored (T-09-08),
//   (d) a failed read or a failed write KEEPS the anchor, so nothing is lost and nothing is re-imported
//       in full,
//   (e) only the affected days are read again, and automatic refreshes are throttled.
import Testing
import Foundation
import HealthKit
@testable import EndoApp

@Suite("DATA-05 import service: affected days, anchor kept on errors, recompute on change, consent-gated")
struct HealthImportServiceTests {

    static var berlin: Calendar { DayKey.gregorian(in: TimeZone(identifier: "Europe/Berlin")!) }

    /// 12:00 on the given Berlin day.
    static func noon(_ key: String) -> Date { DayKey.date(for: key, calendar: berlin)!.addingTimeInterval(12 * 3600) }

    /// A night ending on `key`: 23:00 the evening before to 06:00.
    static func night(_ key: String) -> HealthSample {
        let midnight = DayKey.date(for: key, calendar: berlin)!
        return HealthSample(start: midnight.addingTimeInterval(-3600), end: midnight.addingTimeInterval(6 * 3600), kind: .asleep)
    }

    /// A call-recording spy box (final class so the @Sendable closures can mutate it across the actor).
    final class Spy: @unchecked Sendable {
        var recomputeCalls = 0
        var persisted: [(domain: HealthDomain, range: ClosedRange<String>, days: [ImportedDayValue])] = []
        var persistReturns = true
        var persistThrows = false
        var now = HealthImportServiceTests.noon("2026-03-20")
        struct Failure: Error {}
    }

    private func makeService(
        reader: FixtureHealthDataReading,
        spy: Spy,
        anchors: sending HealthAnchorStore = HealthAnchorStore(kv: InMemoryAnchorStore()),
        consent: @escaping @Sendable () -> Bool = { true }
    ) -> HealthImportService {
        HealthImportService(
            reader: reader,
            anchorStore: anchors,
            persist: { domain, range, days in
                if spy.persistThrows { throw Spy.Failure() }
                spy.persisted.append((domain, range, days))
                return spy.persistReturns
            },
            recompute: { spy.recomputeCalls += 1 },
            consentGuard: consent,
            now: { spy.now },
            calendar: { Self.berlin })
    }

    // MARK: - D-12: recompute fires once after an import that changed something

    @Test func successfulImport_firesRecomputeExactlyOnce() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")]))
        let service = makeService(reader: reader, spy: spy)

        let outcome = await service.importNew(for: .sleep)

        #expect(outcome == .imported(changedStore: true))
        #expect(spy.recomputeCalls == 1)
        #expect(spy.persisted.count == 1)
        #expect(spy.persisted.first?.days == [ImportedDayValue(dayKey: "2026-03-19", domain: .sleep, payload: .sleep(hours: 7))])
    }

    @Test func importThatChangesNothingDoesNotRecompute() async throws {
        let spy = Spy()
        spy.persistReturns = false
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")]))
        let service = makeService(reader: reader, spy: spy)

        #expect(await service.importNew(for: .sleep) == .imported(changedStore: false))
        #expect(spy.recomputeCalls == 0)
    }

    // MARK: - The first import covers the whole window; later ones only the affected days

    @Test func firstImportReplacesTheWholeWindow() async throws {
        let spy = Spy()
        let service = makeService(reader: FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")])), spy: spy)
        await service.importNew(for: .sleep)
        // 365 days back from 20 March 2026, up to tomorrow.
        #expect(spy.persisted.first?.range == "2025-03-20"..."2026-03-21")
    }

    @Test func laterImportReadsOnlyTheAffectedDays() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-10")]))
        let service = makeService(reader: reader, spy: spy)
        await service.importNew(for: .sleep)

        // Nothing new: no read, no write, no recompute.
        #expect(await service.importNew(for: .sleep) == .unchanged)
        #expect(spy.persisted.count == 1)
        #expect(await reader.sampleReadsForTests().count == 1)

        // A new night: only its days are read and replaced (start day … day after the end).
        await reader.applyForTests(added: [Self.night("2026-03-19")])
        #expect(await service.importNew(for: .sleep) == .imported(changedStore: true))
        #expect(spy.persisted.last?.range == "2026-03-18"..."2026-03-20")
        #expect(spy.persisted.last?.days.map(\.dayKey) == ["2026-03-19"])
        // The read starts early enough for the night before the first day to be complete.
        let read = try #require(await reader.sampleReadsForTests().last)
        #expect(read.start == DayKey.date(for: "2026-03-17", calendar: Self.berlin))
        #expect(read.end == DayKey.date(for: "2026-03-21", calendar: Self.berlin))
        #expect(spy.recomputeCalls == 2)
    }

    @Test func aSecondSourceForTheSameNightDoesNotAddUp() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")]))
        let service = makeService(reader: reader, spy: spy)
        await service.importNew(for: .sleep)
        // The phone reports the same night a little longer than the watch did.
        let midnight = DayKey.date(for: "2026-03-19", calendar: Self.berlin)!
        await reader.applyForTests(added: [
            HealthSample(start: midnight.addingTimeInterval(-2 * 3600), end: midnight.addingTimeInterval(6 * 3600), kind: .asleep),
        ])
        await service.importNew(for: .sleep)
        #expect(spy.persisted.last?.days == [ImportedDayValue(dayKey: "2026-03-19", domain: .sleep, payload: .sleep(hours: 8))])
    }

    @Test func deletionsRebuildTheWholeWindow() async throws {
        let spy = Spy()
        let sample = Self.night("2026-03-19")
        let reader = FixtureHealthDataReading(.seed(samples: [sample]))
        let service = makeService(reader: reader, spy: spy)
        await service.importNew(for: .sleep)

        await reader.applyForTests(deleted: [sample.uuid])
        await service.importNew(for: .sleep)
        // A deleted sample carries no date, so every day is rebuilt; the night is gone.
        #expect(spy.persisted.last?.range == "2025-03-20"..."2026-03-21")
        #expect(spy.persisted.last?.days.isEmpty == true)
    }

    // MARK: - Anchor handling on errors (issue #40)

    @Test func failedChangeQueryKeepsTheAnchor() async throws {
        let spy = Spy()
        nonisolated(unsafe) let anchors = HealthAnchorStore(kv: InMemoryAnchorStore())   // only touched between awaits
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-10")]))
        let service = makeService(reader: reader, spy: spy, anchors: anchors)
        await service.importNew(for: .sleep)
        let anchor = try #require(anchors.anchor(for: .sleep))

        await reader.applyForTests(added: [Self.night("2026-03-19")])
        await reader.setChangesFailForTests(true)
        #expect(await service.importNew(for: .sleep) == .failed)
        #expect(anchors.anchor(for: .sleep) == anchor)       // kept, not reset
        #expect(spy.persisted.count == 1)

        // Once Health answers again the new night arrives, as an incremental import.
        await reader.setChangesFailForTests(false)
        #expect(await service.importNew(for: .sleep) == .imported(changedStore: true))
        #expect(spy.persisted.last?.range == "2026-03-18"..."2026-03-20")
    }

    @Test func failedSampleReadKeepsTheAnchorAndRetriesTheSameDays() async throws {
        let spy = Spy()
        nonisolated(unsafe) let anchors = HealthAnchorStore(kv: InMemoryAnchorStore())   // only touched between awaits
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-10")]))
        let service = makeService(reader: reader, spy: spy, anchors: anchors)
        await service.importNew(for: .sleep)
        let anchor = try #require(anchors.anchor(for: .sleep))

        await reader.applyForTests(added: [Self.night("2026-03-19")])
        await reader.setSampleReadsFailForTests(true)
        #expect(await service.importNew(for: .sleep) == .failed)
        #expect(anchors.anchor(for: .sleep) == anchor)
        #expect(spy.recomputeCalls == 1)
    }

    @Test func failedWriteKeepsTheAnchor() async throws {
        let spy = Spy()
        spy.persistThrows = true
        nonisolated(unsafe) let anchors = HealthAnchorStore(kv: InMemoryAnchorStore())   // only touched between awaits
        let service = makeService(reader: FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")])), spy: spy, anchors: anchors)

        #expect(await service.importNew(for: .sleep) == .failed)
        #expect(anchors.anchor(for: .sleep) == nil)          // never advanced past what was not stored
        #expect(spy.recomputeCalls == 0)

        spy.persistThrows = false
        #expect(await service.importNew(for: .sleep) == .imported(changedStore: true))
        #expect(anchors.anchor(for: .sleep) != nil)
    }

    // MARK: - SC3: empty/denied import is crash-free and stores nothing

    @Test func emptyImport_callsThroughWithoutCrashingAndPersistsNothing() async throws {
        let spy = Spy()
        spy.persistReturns = false   // what the store answers when nothing changed
        let service = makeService(reader: FixtureHealthDataReading(.empty), spy: spy)

        await service.importNew(for: .sleep)   // must not crash

        #expect(spy.persisted.allSatisfy { $0.days.isEmpty })   // nothing of substance stored (SC3)
        #expect(spy.recomputeCalls == 0)
    }

    // MARK: - T-09-08: consent guard blocks all processing

    @Test func consentDenied_persistsNothingAndDoesNotRecompute() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.seed(samples: [Self.night("2026-03-19")]))
        let service = makeService(reader: reader, spy: spy, consent: { false })

        #expect(await service.importNew(for: .sleep) == .skipped)
        await service.refreshAll(automatic: false)

        #expect(spy.persisted.isEmpty)      // T-09-08 — never process HK data pre-consent
        #expect(spy.recomputeCalls == 0)
        #expect(await reader.changesCountForTests() == 0)
    }

    @Test func requestAuthorization_isNoOpWhenConsentDenied() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.empty)
        let service = makeService(reader: reader, spy: spy, consent: { false })

        try await service.requestAuthorization(for: .sleep)

        #expect(await reader.authorizationCountForTests() == 0)   // gated out pre-consent
    }

    // MARK: - Automatic refresh is throttled; the button is not

    @Test func automaticRefreshRunsAtMostEvery15Minutes() async throws {
        let spy = Spy()
        let reader = FixtureHealthDataReading(.empty)
        let service = makeService(reader: reader, spy: spy)
        let domains = HealthDomain.allCases.count

        await service.refreshAll(automatic: true)
        #expect(await reader.changesCountForTests() == domains)

        spy.now += 5 * 60
        await service.refreshAll(automatic: true)                 // too soon: skipped
        #expect(await reader.changesCountForTests() == domains)

        await service.refreshAll(automatic: false)                // the Settings button always runs
        #expect(await reader.changesCountForTests() == 2 * domains)

        spy.now += 11 * 60
        await service.refreshAll(automatic: true)                 // 16 minutes after the first
        #expect(await reader.changesCountForTests() == 3 * domains)
    }

    // MARK: - Which days are read (pure)

    @Test func dayRangeIsClampedToTheWindow() {
        let now = Self.noon("2026-03-20")
        let old = DateInterval(start: Self.noon("2024-01-01"), end: Self.noon("2026-03-19"))
        let changes = HealthChanges(addedSpan: old, hasDeletions: false, newAnchor: nil)
        let range = HealthImportService.dayRange(anchor: HKQueryAnchor(fromValue: 1), changes: changes, now: now, calendar: Self.berlin)
        #expect(range == "2025-03-20"..."2026-03-20")
    }
}
