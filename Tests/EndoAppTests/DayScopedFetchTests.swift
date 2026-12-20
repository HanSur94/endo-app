// GitHub issue #39 — per-day reads ask the store for one day instead of loading the whole table.
//
// The day range is pushed into the fetch as a predicate, so the boundary has to be exact: a row at the
// first instant of the day belongs to it, a row at the first instant of the next day does not.
import Testing
import Foundation
import SwiftData
@testable import EndoApp

@Suite("#39 day-scoped fetches")
struct DayScopedFetchTests {

    @Test func dayBounds_areTheCalendarDay_halfOpen() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // 29 March 2026 is the spring-forward day in Berlin: 23 hours long.
        let noon = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12)))
        let bounds = SwiftDataRepository.dayBounds(noon, calendar: cal)
        #expect(bounds.start == cal.startOfDay(for: noon))
        #expect(bounds.end.timeIntervalSince(bounds.start) == 23 * 3600)
        #expect(cal.isDate(bounds.start, inSameDayAs: noon))
        #expect(!cal.isDate(bounds.end, inSameDayAs: noon))
    }

    @Test func perDayReads_returnOnlyThatDay_atTheBoundaries() throws {
        let container = try makeModelContainer(inMemory: true)
        let context = ModelContext(container)
        let repo = SwiftDataRepository(context: context)
        let cal = Calendar.current
        let day = cal.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000))
        let nextDay = try #require(cal.date(byAdding: .day, value: 1, to: day))

        // Two rows inside the day (first instant, last second) and one on each side of it.
        let stamps: [(Date, Int)] = [
            (day.addingTimeInterval(-1), 1),
            (day, 2),
            (nextDay.addingTimeInterval(-1), 3),
            (nextDay, 4),
        ]
        for (stamp, severity) in stamps {
            let reading = CurrentSchema.SymptomReading()
            reading.occurredOn = stamp
            reading.typeRaw = SymptomType.fatigue.rawValue
            reading.severity = severity
            context.insert(reading)

            let factor = CurrentSchema.FactorReading()
            factor.occurredOn = stamp
            context.insert(factor)

            let point = CurrentSchema.PainPoint()
            point.occurredOn = stamp
            point.severity = severity
            context.insert(point)
        }
        try context.save()

        #expect(try repo.symptomReadings(on: day).compactMap(\.severity).sorted() == [2, 3])
        #expect(try repo.painPoints(on: day).compactMap(\.severity).sorted() == [2, 3])
        #expect(try repo.factorReadings(on: day).count == 2)
        // Any moment of the day selects the same rows.
        #expect(try repo.symptomReadings(on: day.addingTimeInterval(13 * 3600)).count == 2)
    }
}
