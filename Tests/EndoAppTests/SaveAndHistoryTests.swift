// GitHub issue #39, second part — one save per edit with a visible failure, one summary read for the
// Home history instead of several per row, and timings on two years of entries.
import Testing
import Foundation
import SwiftData
import EndoInsights
@testable import EndoApp

@Suite("#39 one save per edit, history summaries, two years of data")
struct SaveAndHistoryTests {

    private struct Boom: Error {}

    private func day(_ offset: Int) -> Date {
        let cal = Calendar.current
        let anchor = cal.startOfDay(for: Date(timeIntervalSince1970: 1_750_000_000))
        return cal.date(byAdding: .day, value: offset, to: anchor)!
    }

    // MARK: - saveTogether

    @Test func saveTogether_keepsEverythingOrNothing() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))

        try repo.saveTogether {
            try repo.upsertSymptom(type: .pelvicPain, severity: 4, on: day(0))
            try repo.setNote("kept", on: day(0))
        }

        #expect(throws: Boom.self) {
            try repo.saveTogether {
                try repo.upsertSymptom(type: .pelvicPain, severity: 9, on: day(0))
                try repo.upsertSymptom(type: .fatigue, severity: 7, on: day(0))
                try repo.setNote("lost", on: day(0))
                throw Boom()
            }
        }

        // A second context reads what is really in the store.
        let fresh = SwiftDataRepository(context: ModelContext(container))
        let readings = try fresh.symptomReadings(on: day(0))
        #expect(readings.count == 1)
        #expect(readings.first?.severity == 4)
        #expect(try fresh.allDayEntries().first?.note == "kept")

        // The context that failed is usable again and shows the same.
        #expect(try repo.symptomReadings(on: day(0)).map(\.severity) == [4])
        try repo.upsertSymptom(type: .fatigue, severity: 2, on: day(0))
        #expect(try fresh.symptomReadings(on: day(0)).count == 2)
    }

    @Test func saveTogether_writesNothingUntilTheEnd() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        let other = SwiftDataRepository(context: ModelContext(container))
        try repo.saveTogether {
            try repo.upsertSymptom(type: .pelvicPain, severity: 4, on: day(0))
            #expect(try other.symptomReadings(on: day(0)).isEmpty, "Nothing is in the store before the group ends.")
        }
        #expect(try other.symptomReadings(on: day(0)).count == 1)
    }

    // MARK: - One day's factors

    @Test func factorDay_onOneDay_matchesTheWholeTableRead() throws {
        let container = try makeModelContainer(inMemory: true)
        let repo = SwiftDataRepository(context: ModelContext(container))
        for offset in -3...0 {
            try repo.setSleep(hours: 6 + Double(offset + 3), quality: .okay, on: day(offset))
            try repo.setStress(offset + 5, on: day(offset))
        }
        try repo.setFood(tags: [.caffeine], freeText: "espresso", on: day(-1))

        let all = try repo.factorDays()
        for offset in -3...0 {
            let single = try #require(try repo.factorDay(on: day(offset)))
            let fromAll = try #require(all.first { Calendar.current.isDate($0.day, inSameDayAs: day(offset)) })
            #expect(single == fromAll)
        }
        #expect(try repo.factorDay(on: day(-10)) == nil)
    }

    // MARK: - History summaries

    @Test func historySummaries_countPerDay_andOnlyInsideTheRange() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let repo = SwiftDataRepository(context: context)

        try repo.upsertSymptom(type: .pelvicPain, severity: 4, on: day(0))
        try repo.upsertSymptom(type: .fatigue, severity: 2, on: day(0))
        try repo.setBleeding(intensity: .heavy, clots: false, on: day(0))
        try repo.setEmotions([.sad, .anxious], on: day(0))
        try repo.upsertSymptom(type: .pelvicPain, severity: 1, on: day(-1))
        try repo.setNote("only a note", on: day(-2))
        try repo.upsertSymptom(type: .pelvicPain, severity: 9, on: day(-5))   // outside the range below

        let summaries = try repo.historySummaries(from: day(-2), to: day(1))
        #expect(summaries[day(0)] == HomeDaySummary(symptomCount: 2, flow: .heavy, feelingCount: 2, fromAppleHealth: false))
        #expect(summaries[day(-1)] == HomeDaySummary(symptomCount: 1))
        #expect(summaries[day(-2)] == nil, "A note-only day has no rows to summarise; the row shows 'Note only'.")
        #expect(summaries[day(-5)] == nil)
    }

    @Test func historySummaries_healthBadge_followsTheSameRuleAsTheSingleDayRead() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let repo = SwiftDataRepository(context: context)

        // Day 0: imported sleep only → from Apple Health. Day -1: imported sleep AND manual sleep → manual wins.
        let keys = [DayKey.key(for: day(-1)), DayKey.key(for: day(0))]
        try repo.replaceImportedDays(domain: .sleep, in: keys[0]...keys[1], with: keys.map {
            ImportedDayValue(dayKey: $0, domain: .sleep, payload: .sleep(hours: 7))
        })
        try repo.setSleep(hours: 6, quality: .okay, on: day(-1))

        let summaries = try repo.historySummaries(from: day(-1), to: day(1))
        for offset in [-1, 0] {
            let single = try repo.daySnapshotSources(on: day(offset))
            let expected = [single.flow, single.sleep, single.activity, single.food].contains(.appleHealth)
            #expect(summaries[day(offset)]?.fromAppleHealth == expected)
        }
        #expect(summaries[day(0)]?.fromAppleHealth == true)
        #expect(summaries[day(-1)]?.fromAppleHealth == false)
    }

    // MARK: - Two years of entries

    /// 730 days with three symptoms, sleep, stress, mood, a food tag and a note on every day, and
    /// bleeding on five days in every 28: about 6,000 rows.
    private func seedTwoYears(into context: ModelContext) throws {
        for offset in -729...0 {
            let date = day(offset)
            for (index, type) in [EndoApp.SymptomType.pelvicPain, .fatigue, .headache].enumerated() {
                context.insert(CurrentSchema.SymptomReading(occurredOn: date, typeRaw: type.rawValue, severity: (abs(offset) + index * 3) % 11))
            }
            context.insert(CurrentSchema.FactorReading(occurredOn: date, kindRaw: FactorKind.sleep.rawValue, amount: 6.5, level: 2))
            context.insert(CurrentSchema.FactorReading(occurredOn: date, kindRaw: FactorKind.stress.rawValue, level: abs(offset) % 11))
            context.insert(CurrentSchema.FactorReading(occurredOn: date, kindRaw: FactorKind.mood.rawValue, level: 1 + abs(offset) % 5))
            context.insert(CurrentSchema.FactorReading(occurredOn: date, kindRaw: FactorKind.food.rawValue, valueRaw: EndoApp.FoodTag.caffeine.rawValue))
            if abs(offset) % 28 < 5 {
                context.insert(CurrentSchema.BleedingEvent(occurredAt: date, flowRaw: EndoApp.FlowIntensity.medium.rawValue))
            }
            context.insert(CurrentSchema.DayEntry(date: date, note: offset % 7 == 0 ? "note" : nil))
        }
        try context.save()
    }

    private func seconds(_ work: () throws -> Void) rethrows -> Double {
        let clock = ContinuousClock()
        let start = clock.now
        try work()
        let elapsed = clock.now - start
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    }

    @Test func twoYearsOfEntries_dayReadsAndHistoryStayFast() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        try seedTwoYears(into: context)
        let repo = SwiftDataRepository(context: ModelContext(container))

        var snapshots: [DaySnapshot] = []
        let wholeHistory = try seconds { snapshots = try repo.daySnapshots() }
        #expect(snapshots.count == 730)

        // What opening the day editor reads.
        let oneDay = try seconds {
            _ = try repo.symptomReadings(on: day(-400))
            _ = try repo.painPoints(on: day(-400))
            _ = try repo.factorDay(on: day(-400))
        }
        // What the Home history reads for its first page.
        var page: [Date: HomeDaySummary] = [:]
        let historyPage = try seconds {
            page = try repo.historySummaries(from: day(-(SwiftDataRepository.historyPageSize - 1)), to: day(1))
        }
        #expect(page.count == SwiftDataRepository.historyPageSize)
        #expect(page[day(0)]?.symptomCount == 3)

        // What a save of one day does: every setter of the editor, saved once.
        let oneSave = try seconds {
            try repo.saveTogether {
                for type in EndoApp.SymptomType.allCases { try repo.removeSymptom(type: type, on: day(0)) }
                try repo.upsertSymptom(type: .pelvicPain, severity: 5, on: day(0))
                try repo.setBleeding(intensity: .light, clots: false, on: day(0))
                try repo.setSleep(hours: 7, quality: .good, on: day(0))
                try repo.setStress(3, on: day(0))
                try repo.setMood(4, on: day(0))
                try repo.setNote("today", on: day(0))
            }
        }

        var insights: [Insight] = []
        let engine = seconds { insights = InsightsEngine.insights(from: snapshots, asOf: day(0), dismissed: []) }

        print(String(format: "TWO-YEARS wholeHistory %.3fs · oneDay %.4fs · historyPage %.4fs · oneSave %.4fs · engine %.3fs (%d insights)",
                     wholeHistory, oneDay, historyPage, oneSave, engine, insights.count))

        // Generous ceilings (the simulator on a busy CI machine is slow); the printed numbers are the record.
        #expect(oneDay < 0.25, "Opening a day must not depend on the length of the history.")
        #expect(historyPage < 0.5, "The first history page is four range reads.")
        #expect(oneSave < 0.5, "Saving a day is one save.")
        #expect(wholeHistory < 5)
        #expect(engine < 20)
    }
}
