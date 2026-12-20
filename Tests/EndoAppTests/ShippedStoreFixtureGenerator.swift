// Writes the binary store fixture `Fixtures/shipped-1.1.0-v6.store` (issue #35).
//
// The fixture was written ONCE, by this generator, from the model definitions as they shipped in App
// Store 1.1.0 (git tag `v1.1.0`, schema V6) and BEFORE the frozen/live split existed. It is the proof
// that today's frozen `SchemaV1.*` types still describe the store real users have: if anyone edits a
// frozen type, opening the fixture stops working and `ShippedStoreMigrationTests` fails.
//
// The generator only runs on request, so the committed fixture is never rewritten by a normal test run:
//   TEST_RUNNER_ENDO_FIXTURE_OUT=/abs/path/shipped-1.1.0-v6.store xcodebuild test … \
//     -only-testing:EndoAppTests/ShippedStoreFixtureGenerator
// Regenerating it from a newer tree would defeat its purpose; check out `v1.1.0` first.
//
// Synthetic demo data only. Every day is stored the way 1.1.0 stored it on a device in Berlin: the
// instant of local midnight (Europe/Berlin), across the spring daylight-saving change of 29 March 2026.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

enum ShippedStoreFixture {
    static let berlin = TimeZone(identifier: "Europe/Berlin")!

    static var berlinCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        return calendar
    }

    /// Berlin local midnight of a day, as 1.1.0 wrote it (`Calendar.current.startOfDay`).
    static func berlinMidnight(_ year: Int, _ month: Int, _ day: Int) -> Date {
        berlinCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// The logged days: 26 March … 1 April 2026 (daylight saving starts on the 29th).
    static let days: [(year: Int, month: Int, day: Int)] =
        [(2026, 3, 26), (2026, 3, 27), (2026, 3, 28), (2026, 3, 29), (2026, 3, 30), (2026, 3, 31), (2026, 4, 1)]
    /// The period run inside them: 27 … 31 March (five days, across the change).
    static let bleedingDays: [(year: Int, month: Int, day: Int)] =
        [(2026, 3, 27), (2026, 3, 28), (2026, 3, 29), (2026, 3, 30), (2026, 3, 31)]

    static let medicationID = UUID(uuidString: "0A000000-0000-4000-8000-000000000001")!
    static let noteDay = (year: 2026, month: 3, day: 29)
    static let suppressedSince = Date(timeIntervalSince1970: 1_780_000_000)   // 28 May 2026
    static let importedSampleCount = 6
    static let cachedInsightCount = 2
}

@Suite("Shipped-store fixture generator (runs on request only)")
struct ShippedStoreFixtureGenerator {

    @Test func writeFixture() throws {
        guard let out = ProcessInfo.processInfo.environment["ENDO_FIXTURE_OUT"], !out.isEmpty else { return }
        let url = URL(fileURLWithPath: out)
        for suffix in ["", "-shm", "-wal"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }

        let schema = Schema(versionedSchema: SchemaV6.self)
        let config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: EndoMigrationPlan.self, configurations: config)
        let ctx = ModelContext(container)
        let F = ShippedStoreFixture.self

        for (index, d) in F.days.enumerated() {
            let midnight = F.berlinMidnight(d.year, d.month, d.day)
            ctx.insert(SchemaV1.DayEntry(date: midnight, note: d == F.noteDay ? "synthetic note" : nil))
            ctx.insert(SchemaV1.SymptomReading(occurredOn: midnight, typeRaw: "pelvicPain", severity: 3 + index))
            ctx.insert(SchemaV1.PainPoint(occurredOn: midnight, regionRaw: "lowerAbdomenPelvis", severity: 2 + index))
            ctx.insert(SchemaV1.FactorReading(occurredOn: midnight, kindRaw: "sleep", valueRaw: "good", amount: 7.5))
            ctx.insert(SchemaV1.FactorReading(occurredOn: midnight, kindRaw: "stress", level: index))
            ctx.insert(SchemaV1.FactorReading(occurredOn: midnight, kindRaw: "food", valueRaw: "dairy"))
            ctx.insert(SchemaV1.FactorReading(occurredOn: midnight, kindRaw: "medication",
                                              valueRaw: F.medicationID.uuidString))
        }
        for d in F.bleedingDays {
            ctx.insert(SchemaV1.BleedingEvent(occurredAt: F.berlinMidnight(d.year, d.month, d.day),
                                              flowRaw: "medium", clots: false))
        }
        ctx.insert(SchemaV1.Medication(id: F.medicationID, name: "Synthetic medication",
                                       createdAt: F.berlinMidnight(2026, 3, 1)))
        ctx.insert(SchemaV1.TreatmentState(startedAt: Date(timeIntervalSince1970: 1_770_000_000),
                                           modeRaw: "naturallyCycling"))
        ctx.insert(SchemaV1.TreatmentState(startedAt: F.suppressedSince, modeRaw: "suppressed"))
        ctx.insert(SchemaV1.DismissedInsight(signalKey: "trend.symptom.fatigue",
                                             dismissedAt: F.berlinMidnight(2026, 4, 1)))
        for index in 0..<F.cachedInsightCount {
            ctx.insert(SchemaV1.CachedInsight(signalKey: "trend.symptom.synthetic\(index)", kindRaw: "trend",
                                              windowRaw: "30", payload: Data("{}".utf8),
                                              computedAt: F.berlinMidnight(2026, 4, 1), fingerprint: "synthetic"))
        }
        for index in 0..<F.importedSampleCount {
            let d = F.days[index]
            ctx.insert(SchemaV1.ImportedSample(
                hkSampleUUID: "0B000000-0000-4000-8000-00000000000\(index)",
                day: F.berlinMidnight(d.year, d.month, d.day), domainRaw: "sleep",
                sleepHours: 1.25, sleepQualityRaw: "poor", importedAt: F.berlinMidnight(2026, 4, 1)))
        }
        try ctx.save()
    }
}
