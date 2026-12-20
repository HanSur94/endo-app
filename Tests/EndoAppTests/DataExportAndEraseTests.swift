// GitHub issue #31 — a CSV export of the user's own log, and "erase all data".
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("#31 CSV export and erase all")
struct DataExportAndEraseTests {

    private let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))

    private func makeRepo() throws -> (SwiftDataRepository, ModelContext) {
        let context = ModelContext(try makeModelContainer(inMemory: true))
        return (SwiftDataRepository(context: context), context)
    }

    private func rows(_ csv: String) -> [[String]] {
        csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }.map { $0.components(separatedBy: ",") }
    }

    @Test func emptyStore_exportsTheHeaderOnly() throws {
        let (_, context) = try makeRepo()
        let csv = try DataExportCSV.make(context: context)
        #expect(csv == DataExportCSV.header.joined(separator: ",") + "\r\n")
    }

    @Test func oneRowPerDay_withTheLoggedValuesUnderTheirColumns() throws {
        let (repo, context) = try makeRepo()
        try repo.upsertSymptom(type: .fatigue, severity: 7, on: day)
        try repo.setBleeding(intensity: .medium, clots: true, on: day)
        try repo.setSleep(hours: 6.5, quality: .poor, on: day)
        try repo.setStress(4, on: day)
        try repo.setPRN(true, on: day)
        let med = try repo.addMedication(name: "Ibuprofen", note: nil)
        try repo.setMedicationTaken(medID: med, taken: true, on: day)
        try repo.upsertSymptom(type: .headache, severity: 2, on: day.addingTimeInterval(86_400 * 3))

        let table = rows(try DataExportCSV.make(context: context))
        #expect(table.count == 3, "Header plus two logged days.")
        let header = table[0]
        let first = table[1]
        func cell(_ name: String) throws -> String { first[try #require(header.firstIndex(of: name))] }

        #expect(first.count == header.count)
        #expect(try cell("bleeding") == FlowIntensity.medium.rawValue)
        #expect(try cell("clots") == "yes")
        #expect(try cell("symptom_fatigue") == "7")
        #expect(try cell("symptom_headache") == "", "Not logged that day stays empty, never 0.")
        #expect(try cell("sleep_hours") == "6.50")
        #expect(try cell("sleep_quality") == SleepQuality.poor.rawValue)
        #expect(try cell("stress") == "4")
        #expect(try cell("medications") == "Ibuprofen")
        #expect(try cell("as_needed_medication") == "yes")
        #expect(table[1][0] < table[2][0], "Days ascend.")
    }

    @Test func notes_areQuoted_andCannotRunAsAFormula() throws {
        let (repo, context) = try makeRepo()
        try repo.setNote("=SUM(A1), \"bad\" day", on: day)
        let csv = try DataExportCSV.make(context: context)
        #expect(csv.contains("\"'=SUM(A1), \"\"bad\"\" day\""))
        #expect(DataExportCSV.escape("-3") == "-3", "A plain number keeps its sign.")
        #expect(DataExportCSV.escape("+cmd") == "'+cmd")
        #expect(DataExportCSV.escape("two\nlines") == "\"two\nlines\"")
    }

    @Test func eraseAll_leavesNoRowInAnyTable() throws {
        let (repo, context) = try makeRepo()
        try repo.upsertSymptom(type: .fatigue, severity: 5, on: day)
        try repo.setPainPoint(region: .lowerAbdomenPelvis, severity: 6, on: day)
        try repo.setBleeding(intensity: .medium, clots: false, on: day)
        try repo.setNote("rough day", on: day)
        try repo.setSleep(hours: 6, quality: .poor, on: day)
        try repo.addMedication(name: "Ibuprofen", note: nil)
        try repo.setSuppressed(true)
        try repo.dismissInsight(signalKey: "k")
        context.insert(CurrentSchema.ImportedSample(hkSampleUUID: UUID().uuidString, day: day))
        context.insert(CurrentSchema.CachedInsight())
        try context.save()
        // The local store: an imported Health day and the insight cache.
        let key = DayKey.key(for: day)
        try repo.replaceImportedDays(domain: .sleep, in: key...key,
                                     with: [ImportedDayValue(dayKey: key, domain: .sleep, payload: .sleep(hours: 7))])
        try repo.replaceCachedInsights([], computedAt: .now, fingerprint: "fp")
        let local = ModelContext(LocalStore.container(for: context.container))
        local.insert(LocalSchema.InsightCacheEntry(signalKey: "k", kindRaw: "trend", windowRaw: "last30",
                                                   payload: Data(), computedAt: .now, fingerprint: "fp"))
        try local.save()

        try repo.eraseAllData()

        var left = 0
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.DayEntry>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.BleedingEvent>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.TreatmentState>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.SymptomReading>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.PainPoint>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.FactorReading>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.Medication>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.DismissedInsight>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.CachedInsight>())
        left += try context.fetchCount(FetchDescriptor<CurrentSchema.ImportedSample>())
        let localAfter = ModelContext(LocalStore.container(for: context.container))
        left += try localAfter.fetchCount(FetchDescriptor<LocalSchema.HealthDayRecord>())
        left += try localAfter.fetchCount(FetchDescriptor<LocalSchema.InsightCacheEntry>())
        #expect(left == 0)
        #expect(try repo.isSuppressed() == false)
        #expect(try DataExportCSV.make(context: context) == DataExportCSV.header.joined(separator: ",") + "\r\n")
    }

    // The erase must cover every model the store holds; a model added later has to be added there too.
    @Test func eraseAll_coversEveryModelOfTheCurrentSchema() {
        #expect(CurrentSchema.models.count == 10)
    }
}
