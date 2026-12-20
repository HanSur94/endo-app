// EndoInsights — shared golden vectors (GitHub issue #54): the JSON codec and the file locations.
//
// The vectors live in `EndoInsights/GoldenVectors/` and are read by BOTH test suites:
//   • Swift:  `GoldenVectorTests` (this package)
//   • Kotlin: `android/insights/src/test/kotlin/com/endoapp/insights/GoldenVectorTests.kt`
// Each scenario is three files: `<name>.input.json` (the day snapshots, the reference day, the optional
// run context), `<name>.expected.json` (the insights the engine returns for it, in English) and
// `<name>.expected.de.json` (the same run in German).
// See `EndoInsights/GoldenVectors/README.md` for the format and for how to regenerate.
import Foundation
@testable import EndoInsights

enum GoldenFiles {

    /// `EndoInsights/` (this file is `EndoInsights/Tests/EndoInsightsTests/GoldenVectorSupport.swift`).
    static let packageRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let directory: URL = packageRoot.appendingPathComponent("GoldenVectors", isDirectory: true)

    static func input(_ name: String) -> URL { directory.appendingPathComponent("\(name).input.json") }
    /// `<name>.expected.json` for English (the source language), `<name>.expected.de.json` for German.
    static func expected(_ name: String, language: InsightLanguage = .en) -> URL {
        switch language {
        case .en: return directory.appendingPathComponent("\(name).expected.json")
        case .de: return directory.appendingPathComponent("\(name).expected.de.json")
        }
    }

    /// `true` when the suite is asked to REWRITE the vectors instead of checking them:
    /// `ENDO_WRITE_GOLDEN=1 swift test --filter Golden`.
    static var writeMode: Bool { ProcessInfo.processInfo.environment["ENDO_WRITE_GOLDEN"] == "1" }

    static func write(_ object: Any, to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var text = String(decoding: data, as: UTF8.self)
        text = text.replacingOccurrences(of: " : ", with: ": ")
        try (text + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    static func read(_ url: URL) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    }
}

/// One scenario as it is stored in `<name>.input.json`.
struct GoldenScenario {
    var name: String
    var description: String
    var today: Date
    var dismissed: [String] = []
    var days: [DaySnapshot]
    /// `nil` = the run uses the plain entry point; non-nil = the run passes these periods.
    var suppression: [(start: Date, end: Date?)]? = nil
    var medicationNames: [UUID: String] = [:]
}

enum GoldenCodec {

    /// Every golden run uses this calendar: Gregorian, UTC. Days are written as `yyyy-MM-dd`.
    static let calendar: Calendar = Fixtures.calendar

    static func dayString(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func day(_ text: String) -> Date {
        let parts = text.split(separator: "-").map { Int($0)! }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
    }

    // MARK: - Input

    /// Keys with their default value (empty list, `false`, `null`) are left out, so the files stay small.
    static func encode(_ snap: DaySnapshot) -> [String: Any] {
        var out: [String: Any] = ["day": dayString(snap.day)]
        if !snap.symptoms.isEmpty {
            out["symptoms"] = snap.symptoms.map { point -> [String: Any] in
                var p: [String: Any] = ["type": point.type.rawValue]
                if let s = point.severity { p["severity"] = s }
                return p
            }
        }
        if !snap.pain.isEmpty {
            out["pain"] = snap.pain.map { point -> [String: Any] in
                var p: [String: Any] = ["region": point.region.rawValue]
                if let s = point.severity { p["severity"] = s }
                return p
            }
        }
        if let flow = snap.flow { out["flow"] = flow.rawValue }
        if snap.clots { out["clots"] = true }
        if !snap.foodTags.isEmpty { out["foodTags"] = snap.foodTags.map(\.rawValue) }
        if let v = snap.activityType { out["activityType"] = v.rawValue }
        if let v = snap.activityMinutes { out["activityMinutes"] = v }
        if let v = snap.activityIntensity { out["activityIntensity"] = v.rawValue }
        if let v = snap.sleepHours { out["sleepHours"] = v }
        if let v = snap.sleepQuality { out["sleepQuality"] = v.rawValue }
        if !snap.medicationsTaken.isEmpty { out["medicationsTaken"] = snap.medicationsTaken.map { $0.uuidString.lowercased() } }
        if snap.tookPRN { out["tookPRN"] = true }
        if let v = snap.stress { out["stress"] = v }
        if let v = snap.mood { out["mood"] = v }
        if snap.hasNote { out["hasNote"] = true }
        if snap.suppressed { out["suppressed"] = true }
        return out
    }

    static func decodeSnapshot(_ json: [String: Any]) -> DaySnapshot {
        let symptoms = (json["symptoms"] as? [[String: Any]] ?? []).map {
            SymptomPoint(type: SymptomType(rawValue: $0["type"] as! String)!, severity: $0["severity"] as? Int)
        }
        let pain = (json["pain"] as? [[String: Any]] ?? []).map {
            PainPoint(region: BodyRegion(rawValue: $0["region"] as! String)!, severity: $0["severity"] as? Int)
        }
        return DaySnapshot(
            day: day(json["day"] as! String),
            symptoms: symptoms,
            pain: pain,
            flow: (json["flow"] as? String).map { FlowIntensity(rawValue: $0)! },
            clots: json["clots"] as? Bool ?? false,
            foodTags: (json["foodTags"] as? [String] ?? []).map { FoodTag(rawValue: $0)! },
            activityType: (json["activityType"] as? String).map { ActivityType(rawValue: $0)! },
            activityMinutes: (json["activityMinutes"] as? NSNumber)?.doubleValue,
            activityIntensity: (json["activityIntensity"] as? String).map { ActivityIntensity(rawValue: $0)! },
            sleepHours: (json["sleepHours"] as? NSNumber)?.doubleValue,
            sleepQuality: (json["sleepQuality"] as? String).map { SleepQuality(rawValue: $0)! },
            medicationsTaken: (json["medicationsTaken"] as? [String] ?? []).map { UUID(uuidString: $0)! },
            tookPRN: json["tookPRN"] as? Bool ?? false,
            stress: json["stress"] as? Int,
            mood: json["mood"] as? Int,
            hasNote: json["hasNote"] as? Bool ?? false,
            suppressed: json["suppressed"] as? Bool ?? false
        )
    }

    static func encode(_ scenario: GoldenScenario) -> [String: Any] {
        var out: [String: Any] = [
            "name": scenario.name,
            "description": scenario.description,
            "today": dayString(scenario.today),
            "dismissed": scenario.dismissed.sorted(),
            "days": scenario.days.map(encode),
        ]
        var context: [String: Any] = [:]
        if let suppression = scenario.suppression {
            context["suppression"] = suppression.map { period -> [String: Any] in
                var p: [String: Any] = ["start": dayString(period.start)]
                if let end = period.end { p["end"] = dayString(end) }
                return p
            }
        }
        if !scenario.medicationNames.isEmpty {
            context["medicationNames"] = Dictionary(
                uniqueKeysWithValues: scenario.medicationNames.map { ($0.key.uuidString.lowercased(), $0.value) })
        }
        if !context.isEmpty { out["context"] = context }
        return out
    }

    static func decodeScenario(_ any: Any) -> GoldenScenario {
        let json = any as! [String: Any]
        let context = json["context"] as? [String: Any] ?? [:]
        let suppression = (context["suppression"] as? [[String: Any]])?.map {
            (start: day($0["start"] as! String), end: ($0["end"] as? String).map(day))
        }
        let names = (context["medicationNames"] as? [String: String] ?? [:])
        return GoldenScenario(
            name: json["name"] as! String,
            description: json["description"] as! String,
            today: day(json["today"] as! String),
            dismissed: json["dismissed"] as? [String] ?? [],
            days: (json["days"] as! [[String: Any]]).map(decodeSnapshot),
            suppression: suppression,
            medicationNames: Dictionary(uniqueKeysWithValues: names.map { (UUID(uuidString: $0.key)!, $0.value) })
        )
    }

    // MARK: - Expected output

    static func confidenceName(_ confidence: InsightConfidence) -> String {
        switch confidence {
        case .none: return "none"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        }
    }

    /// One insight as it is stored. The chart points are summarised (count, first and last day, sum of the
    /// values rounded to six decimals) so a long series does not bloat the file.
    static func encode(_ insight: Insight) -> [String: Any] {
        let days = insight.points.map(\.date).sorted()
        var points: [String: Any] = [
            "count": insight.points.count,
            "sum": String(format: "%.6f", insight.points.reduce(0) { $0 + $1.value }),
        ]
        if let first = days.first, let last = days.last {
            points["first"] = dayString(first)
            points["last"] = dayString(last)
        }
        return [
            "id": insight.id.uuidString.lowercased(),
            "kind": insight.kind.rawValue,
            "window": insight.window.rawValue,
            "signalKey": insight.signalKey,
            "headline": insight.headline,
            "detail": insight.detail,
            "confidence": confidenceName(insight.confidence),
            "sampleSize": insight.sampleSize,
            "isInsufficiencyNotice": insight.isInsufficiencyNotice,
            "points": points,
        ]
    }

    static func encodeExpected(scenario: GoldenScenario, insights: [Insight]) -> [String: Any] {
        ["name": scenario.name, "insights": insights.map(encode)]
    }
}
