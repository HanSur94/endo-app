// Plain CSV export of the user's own log (GitHub issue #31).
//
// One row per calendar day that has any manual entry. The file is built in memory from the store and
// handed to the system share sheet; the app sends it nowhere. Records imported from Apple Health are
// not included — they already live in Health.
import Foundation
import SwiftData
import CoreTransferable
import UniformTypeIdentifiers

/// The share-sheet payload: the CSV text plus the file name it is offered under.
struct CSVExportFile: Transferable {
    let text: String
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data($0.text.utf8) }
            .suggestedFileName { $0.fileName }
    }
}

enum DataExportCSV {

    /// Column names are stable English identifiers so the file opens the same in every language.
    static var header: [String] {
        ["date", "bleeding", "clots"]
            + SymptomType.allCases.map { "symptom_\($0.rawValue)" }
            + ["pain_regions", "sleep_hours", "sleep_quality", "stress", "mood",
               "activity", "activity_minutes", "food", "feelings", "medications", "as_needed_medication", "note"]
    }

    /// Build the CSV from everything logged by hand. `calendar` decides which day a row belongs to.
    static func make(context: ModelContext, calendar: Calendar = .current) throws -> String {
        // Keyed by day key (issue #36); a row without one counts for the day of its stored instant.
        var days: [String: Day] = [:]
        func slot(_ key: String?, _ date: Date, _ change: (inout Day) -> Void) {
            change(&days[DayKey.resolve(key, fallback: date, calendar: calendar), default: Day()])
        }

        for r in try context.fetch(FetchDescriptor<CurrentSchema.SymptomReading>()) {
            guard let raw = r.typeRaw, let severity = r.severity else { continue }
            slot(r.dayKey, r.occurredOn) { $0.symptoms[raw] = max($0.symptoms[raw] ?? 0, severity) }
        }
        for p in try context.fetch(FetchDescriptor<CurrentSchema.PainPoint>()) {
            guard let region = p.regionRaw else { continue }
            slot(p.dayKey, p.occurredOn) { $0.pain[region] = max($0.pain[region] ?? 0, p.severity ?? 0) }
        }
        for e in try context.fetch(FetchDescriptor<CurrentSchema.BleedingEvent>()) {
            slot(e.dayKey, e.occurredAt) {
                if let flow = e.flowRaw { $0.flow = flow }
                if let clots = e.clots { $0.clots = clots }
            }
        }
        for entry in try context.fetch(FetchDescriptor<CurrentSchema.DayEntry>()) {
            slot(entry.dayKey, entry.date) { if let note = entry.note { $0.note = note } }
        }
        let medNames = Dictionary(
            try context.fetch(FetchDescriptor<CurrentSchema.Medication>()).map { ($0.id.uuidString, $0.name ?? "") },
            uniquingKeysWith: { first, _ in first })
        for f in try context.fetch(FetchDescriptor<CurrentSchema.FactorReading>()) {
            slot(f.dayKey, f.occurredOn) { day in
                switch FactorKind(raw: f.kindRaw) {
                case .food:
                    if let tag = f.valueRaw { day.food.insert(tag) }
                    if let text = f.note { day.food.insert(text) }
                case .emotion:
                    if let tag = f.valueRaw { day.feelings.insert(tag) }
                case .activity:
                    day.activity = f.valueRaw
                    day.activityMinutes = f.amount
                case .sleep:
                    day.sleepHours = f.amount
                    day.sleepQuality = f.valueRaw
                case .stress:
                    day.stress = f.level
                case .mood:
                    day.mood = f.level
                case .medication:
                    if f.valueRaw == "prn" {
                        day.prn = true
                    } else if let id = f.valueRaw {
                        // A medication whose definition is gone keeps a neutral placeholder, not its id.
                        let name = medNames[id] ?? ""
                        day.medications.insert(name.isEmpty ? "medication" : name)
                    }
                case .other:
                    break
                }
            }
        }

        var lines = [header.map(escape).joined(separator: ",")]
        for date in days.keys.sorted() {
            guard let day = days[date] else { continue }
            var cells: [String] = [date, day.flow ?? "", day.clots.map { $0 ? "yes" : "no" } ?? ""]
            cells += SymptomType.allCases.map { day.symptoms[$0.rawValue].map(String.init) ?? "" }
            cells += [
                day.pain.keys.sorted().map { "\($0):\(day.pain[$0] ?? 0)" }.joined(separator: "; "),
                day.sleepHours.map(number) ?? "",
                day.sleepQuality ?? "",
                day.stress.map(String.init) ?? "",
                day.mood.map(String.init) ?? "",
                day.activity ?? "",
                day.activityMinutes.map(number) ?? "",
                day.food.sorted().joined(separator: "; "),
                day.feelings.sorted().joined(separator: "; "),
                day.medications.sorted().joined(separator: "; "),
                day.prn ? "yes" : "",
                day.note ?? "",
            ]
            lines.append(cells.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// RFC 4180 quoting, plus a leading apostrophe on text a spreadsheet would run as a formula (a note
    /// that starts with `=`, `+`, `-` or `@`).
    static func escape(_ cell: String) -> String {
        var value = cell
        // Compared as unicode scalars: "\r\n" is ONE Character in Swift and would hide a lone "\n".
        if let first = value.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(first), Double(value) == nil {
            value = "'" + value
        }
        guard value.unicodeScalars.contains(where: { ",\"\r\n".unicodeScalars.contains($0) }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private struct Day {
        var flow: String?
        var clots: Bool?
        var symptoms: [String: Int] = [:]
        var pain: [String: Int] = [:]
        var sleepHours: Double?
        var sleepQuality: String?
        var stress: Int?
        var mood: Int?
        var activity: String?
        var activityMinutes: Double?
        var food = Set<String>()
        var feelings = Set<String>()
        var medications = Set<String>()
        var prn = false
        var note: String?
    }
}
