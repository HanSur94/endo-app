// GitHub issue #32 — the same day logged on two devices leaves two rows after sync.
//
// `collapseDuplicates()` folds each group onto one survivor chosen from the rows alone, so two devices
// running it independently keep the same row.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("#32 duplicate collapse")
struct DuplicateCollapseTests {

    private let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
    private let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let highID = UUID(uuidString: "FFFFFFFF-0000-0000-0000-000000000001")!

    private func makeRepo() throws -> (SwiftDataRepository, ModelContext) {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        return (SwiftDataRepository(context: context), context)
    }

    @Test func sameSymptomTwice_keepsOne_theSameOneWhateverTheInsertOrder() throws {
        for reversed in [false, true] {
            let (repo, context) = try makeRepo()
            var rows = [
                SchemaV1.SymptomReading(id: highID, occurredOn: day, typeRaw: SymptomType.fatigue.rawValue, severity: 3),
                SchemaV1.SymptomReading(id: lowID, occurredOn: day.addingTimeInterval(3600),
                                        typeRaw: SymptomType.fatigue.rawValue, severity: 8),
            ]
            if reversed { rows.reverse() }
            rows.forEach(context.insert)
            try context.save()

            #expect(try repo.collapseDuplicates() == 1)
            let left = try repo.symptomReadings(on: day)
            #expect(left.count == 1)
            #expect(left.first?.id == lowID, "Both carry a severity, so the smaller id survives on every device.")
        }
    }

    @Test func rowWithMoreValues_winsOverSmallerID() throws {
        let (repo, context) = try makeRepo()
        context.insert(SchemaV1.DayEntry(id: lowID, date: day))
        context.insert(SchemaV1.DayEntry(id: highID, date: day, note: "rough day"))
        try context.save()

        #expect(try repo.collapseDuplicates() == 1)
        let entries = try repo.allDayEntries()
        #expect(entries.count == 1)
        #expect(entries.first?.note == "rough day", "The note must not be lost to an empty duplicate.")
    }

    @Test func differentThings_onTheSameDay_areNotDuplicates() throws {
        let (repo, context) = try makeRepo()
        try repo.upsertSymptom(type: .fatigue, severity: 4, on: day)
        try repo.upsertSymptom(type: .headache, severity: 5, on: day)
        try repo.setFood(tags: Array(FoodTag.allCases.prefix(2)), freeText: nil, on: day)
        try repo.setMedicationTaken(medID: UUID(), taken: true, on: day)
        try repo.setPRN(true, on: day)
        // The same symptom on the next day is a separate entry.
        try repo.upsertSymptom(type: .fatigue, severity: 4, on: day.addingTimeInterval(86_400 * 2))
        let before = try context.fetch(FetchDescriptor<SchemaV1.FactorReading>()).count

        #expect(try repo.collapseDuplicates() == 0)
        #expect(try context.fetch(FetchDescriptor<SchemaV1.FactorReading>()).count == before)
        #expect(try repo.symptomReadings(on: day).count == 2)
    }

    @Test func singlePerDayFactors_collapse_evenWithDifferentValues() throws {
        let (repo, context) = try makeRepo()
        context.insert(SchemaV1.FactorReading(id: highID, occurredOn: day, kindRaw: FactorKind.sleep.rawValue,
                                              valueRaw: SleepQuality.poor.rawValue, amount: 5))
        context.insert(SchemaV1.FactorReading(id: lowID, occurredOn: day, kindRaw: FactorKind.sleep.rawValue,
                                              valueRaw: SleepQuality.good.rawValue, amount: 8))
        // Two identical food tags are a duplicate; two different ones are not.
        let tags = Array(FoodTag.allCases.prefix(2))
        for tag in [tags[0], tags[0], tags[1]] {
            context.insert(SchemaV1.FactorReading(occurredOn: day, kindRaw: FactorKind.food.rawValue, valueRaw: tag.rawValue))
        }
        try context.save()

        #expect(try repo.collapseDuplicates() == 2)
        let left = try repo.factorReadings(on: day)
        #expect(left.filter { $0.kindRaw == FactorKind.sleep.rawValue }.map(\.id) == [lowID])
        #expect(left.filter { $0.kindRaw == FactorKind.food.rawValue }.count == 2)
    }

    @Test func sameHealthSampleImportedTwice_isCountedOnce_beforeAndAfterCollapse() throws {
        let (repo, context) = try makeRepo()
        let sample = UUID().uuidString
        for _ in 0..<2 {
            let row = SchemaV1.ImportedSample(hkSampleUUID: sample)
            row.day = day
            row.domainRaw = HealthDomain.sleep.rawValue
            row.sleepHours = 7
            context.insert(row)
        }
        try context.save()

        // Before the collapse the read side already counts the sample once.
        let snapshot = try #require(try repo.daySnapshots().first)
        #expect(snapshot.sleepHours == 7, "Two rows for one sample must not add up to 14 hours.")

        #expect(try repo.collapseDuplicates() == 1)
        #expect(try repo.importedSamples(on: day).count == 1)
        #expect(try repo.collapseDuplicates() == 0, "A second pass finds nothing left to fold.")
    }
}
