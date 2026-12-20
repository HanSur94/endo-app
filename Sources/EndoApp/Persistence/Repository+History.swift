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

    /// One summary per day in `[start, end)`, keyed by start of day, from a few range reads in total —
    /// not several reads per row. Built once per data change for the rows on screen.
    func historySummaries(from start: Date, to end: Date) throws -> [Date: HomeDaySummary] {
        assertConsented()
        let firstKey = key(start)
        // `end` is exclusive: the last day is the one the instant just before it falls on.
        let lastKey = max(firstKey, key(end.addingTimeInterval(-1)))
        let keys = firstKey...lastKey
        // Rows are loaded by a date window the store can filter (see `lookup`), then kept by day key.
        let from = dayStart(start).addingTimeInterval(-Self.lookupSlack)
        let to = end.addingTimeInterval(Self.lookupSlack)

        let readings = try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>(
            predicate: #Predicate { $0.occurredOn >= from && $0.occurredOn < to }))
        let events = try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>(
            predicate: #Predicate { $0.occurredAt >= from && $0.occurredAt < to }))
        let factors = try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>(
            predicate: #Predicate { $0.occurredOn >= from && $0.occurredOn < to }))

        let eventsByDay = Dictionary(grouping: events) { rowKey($0.dayKey, $0.occurredAt) }.filter { keys.contains($0.key) }
        let factorsByDay = Dictionary(grouping: factors) { rowKey($0.dayKey, $0.occurredOn) }.filter { keys.contains($0.key) }
        let importedByDay = try importedDaysByKey().filter { keys.contains($0.key) }

        var result: [String: HomeDaySummary] = [:]
        for reading in readings {
            let key = rowKey(reading.dayKey, reading.occurredOn)
            if keys.contains(key) { result[key, default: HomeDaySummary()].symptomCount += 1 }
        }
        for (day, dayEvents) in eventsByDay {
            result[day, default: HomeDaySummary()].flow = dayEvents.first.flatMap { FlowIntensity(raw: $0.flowRaw) }
        }
        for (day, dayFactors) in factorsByDay {
            result[day, default: HomeDaySummary()].feelingCount = Set(dayFactors
                .filter { FactorKind(raw: $0.kindRaw) == .emotion }
                .compactMap { EmotionTag(raw: $0.valueRaw) }).count
        }
        for day in importedByDay.keys {
            let sources = Self.sources(
                factors: factorsByDay[day] ?? [], bleeding: eventsByDay[day] ?? [], imported: importedByDay[day] ?? [])
            result[day, default: HomeDaySummary()].fromAppleHealth =
                [sources.flow, sources.sleep, sources.activity, sources.food].contains(.appleHealth)
        }
        return Dictionary(uniqueKeysWithValues: result.map { (date(forKey: $0.key), $0.value) })
    }
}
