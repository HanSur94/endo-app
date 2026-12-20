// The Home history's per-day summaries (issue #39): a few range reads for all rows on screen.
import Foundation
import SwiftData

// MARK: - Home history summaries (issue #39)

/// What one row of the Home history shows about its day.
struct HomeDaySummary: Equatable, Sendable {
    var symptomCount = 0
    var flow: FlowIntensity?
    var feelingCount = 0
    var fromAppleHealth = false
}

extension SwiftDataRepository {

    /// How many history rows the Home screen shows at first, and how many each "show earlier days" adds.
    static let historyPageSize = 30

    /// One summary per day in `[start, end)`, keyed by start of day, from FOUR range reads in total —
    /// not several reads per row. Built once per data change for the rows on screen.
    func historySummaries(from start: Date, to end: Date, calendar: Calendar = .current) throws -> [Date: HomeDaySummary] {
        assertConsented()
        let readings = try context.fetch(FetchDescriptor<SchemaV1.SymptomReading>(
            predicate: #Predicate { $0.occurredOn >= start && $0.occurredOn < end }))
        let events = try context.fetch(FetchDescriptor<SchemaV1.BleedingEvent>(
            predicate: #Predicate { $0.occurredAt >= start && $0.occurredAt < end }))
        let factors = try context.fetch(FetchDescriptor<SchemaV1.FactorReading>(
            predicate: #Predicate { $0.occurredOn >= start && $0.occurredOn < end }))
        let imported = try context.fetch(FetchDescriptor<SchemaV1.ImportedSample>(
            predicate: #Predicate { $0.day >= start && $0.day < end }))

        let eventsByDay = Dictionary(grouping: events) { calendar.startOfDay(for: $0.occurredAt) }
        let factorsByDay = Dictionary(grouping: factors) { calendar.startOfDay(for: $0.occurredOn) }
        let importedByDay = Dictionary(grouping: imported) { calendar.startOfDay(for: $0.day) }

        var result: [Date: HomeDaySummary] = [:]
        for reading in readings {
            result[calendar.startOfDay(for: reading.occurredOn), default: HomeDaySummary()].symptomCount += 1
        }
        for (day, dayEvents) in eventsByDay {
            result[day, default: HomeDaySummary()].flow = dayEvents.first.flatMap { FlowIntensity(raw: $0.flowRaw) }
        }
        for (day, dayFactors) in factorsByDay {
            result[day, default: HomeDaySummary()].feelingCount = Set(dayFactors
                .filter { FactorKind(raw: $0.kindRaw) == .emotion }
                .compactMap { EmotionTag(raw: $0.valueRaw) }).count
        }
        for day in Set(importedByDay.keys) {
            let sources = Self.sources(
                factors: factorsByDay[day] ?? [], bleeding: eventsByDay[day] ?? [], imported: importedByDay[day] ?? [])
            result[day, default: HomeDaySummary()].fromAppleHealth =
                [sources.flow, sources.sleep, sources.activity, sources.food].contains(.appleHealth)
        }
        return result
    }
}
