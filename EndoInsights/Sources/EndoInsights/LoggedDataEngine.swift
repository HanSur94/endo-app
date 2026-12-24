// EndoInsights — cards for logged data that reached no insight before (GitHub issue #30).
//
// Foundation ONLY — NO SwiftData/SwiftUI/UIKit (SC1). Pure: an INJECTED `today` + `calendar`.
//
// Medications used to collapse into one yes/no flag, pain regions were unused, and sleep hours and
// activity minutes were reduced to a threshold. This engine adds five DESCRIPTIVE cards. None of them is
// a test and none of them makes a claim about what a medication, sleep or activity does:
//   • per medication: the severity of the most-logged symptom in the 30 days before and the 30 days
//     from the first day the medication was logged. Two averages and their day counts, plus the
//     sentence that many things change over time. No word about the medication's effect.
//   • per pain region: "logged on x of the last 30 days", with the 30 days before for comparison.
//   • sleep hours / activity minutes: the average severity of the most-logged symptom in three bands.
//     Shown only when the bands differ by at least a point, with the note that the order can change.
//   • clots: "logged on x of the last N bleeding days", with the N bleeding days before for comparison.
//     Only days with logged bleeding count, and only those after the last suppression period (the rule of
//     `Suppression.swift`). Without a clots entry there is no card: a missing entry is not "no clots".
// All five are `.trend` insights, so the apps render them without a new kind.
//
// NAMES GO IN AFTER THE GATE. A medication name is the user's own text: it is never analysed and never
// passes the claims scan (a name must not be able to trip the fail-closed scan, or to smuggle a claim
// past it). A body-region name is a fixed label of the body map, but "Shoulder" contains "should", which
// the scan forbids in engine sentences. Both cards are therefore built with a placeholder, and
// `resolveMedicationNames` puts the names in AFTER the gate. The sentences around them are scanned.
import Foundation

enum LoggedDataEngine {

    // MARK: - Tunable, unit-asserted constants.

    /// Days compared on each side of a medication's first logged day, and the length of the region window.
    static let windowDays = 30
    /// Severity readings needed on EACH side of the first logged day.
    static let medicationMinReadings = 5
    /// At most this many medication cards (the most recently first-logged ones).
    static let medicationLimit = 3
    /// A region needs at least this many marked days in the window.
    static let regionMinDays = 3
    /// At most this many region cards.
    static let regionLimit = 3
    /// A band needs at least this many days with a severity.
    static let bandMinDays = 5
    /// At least this many bands have to qualify.
    static let bandMinCount = 2
    /// The highest and the lowest band mean have to differ by at least this many severity points.
    static let bandMinSpread = 1.0
    /// With at least this many days in every shown band the card is `.medium`, else `.low`.
    static let bandMediumDays = 8

    /// The clots card looks at this many of the most recent bleeding days (about two periods) …
    static let clotBleedingDays = 10
    /// … and needs at least this many (about one period).
    static let clotMinBleedingDays = 5

    /// Sleep-hour bands: under 6, 6 to 8 (both included), over 8.
    static let sleepLowerHours = 6.0
    static let sleepUpperHours = 8.0
    /// Activity-minute bands: under 30, 30 to 60 (both included), over 60.
    static let activityLowerMinutes = 30.0
    static let activityUpperMinutes = 60.0

    // MARK: - Entry point.

    static func insights(
        from rawSnapshots: [DaySnapshot],
        asOf today: Date,
        calendar: Calendar = .current,
        suppression explicit: Suppression? = nil
    ) -> [Insight] {
        // One snapshot per day (last wins), ascending — the same defence as the other engines.
        let snapshots = Dictionary(rawSnapshots.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            .values
            .sorted { $0.day < $1.day }
        let today0 = calendar.startOfDay(for: today)
        let suppression = Suppression.resolve(explicit, snapshots: snapshots, calendar: calendar)
        return medicationCards(snapshots, today0: today0, calendar: calendar)
            + regionCards(snapshots, today0: today0, calendar: calendar)
            + bandCards(snapshots)
            + clotCards(snapshots, today0: today0, calendar: calendar, suppression: suppression)
    }

    // MARK: - Medication: before and after the first logged day.

    /// Private-use characters that frame the placeholder `<ordinal>|<uuid>`.
    static let placeholderOpen: Character = "\u{E000}"
    static let placeholderClose: Character = "\u{E001}"

    static func placeholder(ordinal: Int, id: UUID) -> String {
        "\(placeholderOpen)\(ordinal)|\(id.uuidString.lowercased())\(placeholderClose)"
    }

    /// The placeholder of a body-region name: `region|<position in the case list>`. Not the raw value:
    /// "shoulder" would trip the scan just the same.
    static func placeholder(region: BodyRegion) -> String {
        let index = BodyRegion.allCases.firstIndex(of: region) ?? 0
        return "\(placeholderOpen)\(regionToken)|\(index)\(placeholderClose)"
    }

    private static let regionToken = "region"

    /// The severity of `type` on a day (the max when it is logged more than once), or `nil`.
    private static func severity(_ snap: DaySnapshot, _ type: SymptomType) -> Int? {
        snap.symptoms.filter { $0.type == type }.compactMap(\.severity).max()
    }

    static func medicationCards(_ snapshots: [DaySnapshot], today0: Date, calendar: Calendar) -> [Insight] {
        // The first day each medication was logged, in order of that day (ties: by id).
        var firstDay: [UUID: Date] = [:]
        for snap in snapshots {
            let day = calendar.startOfDay(for: snap.day)
            for id in snap.medicationsTaken where firstDay[id] == nil { firstDay[id] = day }
        }
        let ordered = firstDay.sorted { a, b in
            a.value != b.value ? a.value < b.value : a.key.uuidString < b.key.uuidString
        }

        var cards: [Insight] = []
        // Newest first-logged day first, so the cap keeps the most recent medications.
        for (index, entry) in ordered.enumerated().reversed() where cards.count < medicationLimit {
            guard let beforeStart = calendar.date(byAdding: .day, value: -windowDays, to: entry.value),
                  let afterEnd = calendar.date(byAdding: .day, value: windowDays - 1, to: entry.value),
                  afterEnd <= today0 else { continue }       // the 30 days after are not over yet
            let before = snapshots.filter { $0.day >= beforeStart && $0.day < entry.value }
            let after = snapshots.filter { $0.day >= entry.value && $0.day <= afterEnd }

            // The symptom with the most severity readings that has enough of them on BOTH sides.
            struct Side { let type: SymptomType; let before: [Double]; let after: [Double] }
            let sides: [Side] = SymptomType.allCases.compactMap { type in
                let b = before.compactMap { severity($0, type) }.map(Double.init)
                let a = after.compactMap { severity($0, type) }.map(Double.init)
                guard b.count >= medicationMinReadings, a.count >= medicationMinReadings else { return nil }
                return Side(type: type, before: b, after: a)
            }
            guard let chosen = sides.sorted(by: { x, y in
                let cx = x.before.count + x.after.count, cy = y.before.count + y.after.count
                return cx != cy ? cx > cy : x.type.rawValue < y.type.rawValue
            }).first,
                  let beforeMean = TrendsEngine.average(chosen.before),
                  let afterMean = TrendsEngine.average(chosen.after) else { continue }

            let label = TrendsEngine.displayName(chosen.type)
            let name = placeholder(ordinal: index + 1, id: entry.key)
            cards.append(Insight.derived(
                kind: .trend, window: .allTime,
                signalKey: "medication.\(entry.key.uuidString.lowercased()).beforeAfter",
                headline: loc(
                    "\(label) severity before and after you first logged \(name)",
                    de: "\(label): Stärke vor und nach dem ersten Eintrag von \(name)"),
                detail: loc(
                    "\(label) severity averaged \(TrendsEngine.format(beforeMean)) across \(chosen.before.count) logged days in the "
                        + "\(windowDays) days before you first logged \(name), and \(TrendsEngine.format(afterMean)) across "
                        + "\(chosen.after.count) logged days in the \(windowDays) days from that day on. Many things change over time, "
                        + "so this describes your log and says nothing about the medication itself.",
                    de: "\(label): Die Stärke lag in den \(windowDays) Tagen vor dem ersten Eintrag von \(name) im Schnitt bei "
                        + "\(TrendsEngine.format(beforeMean)) (\(chosen.before.count) eingetragene Tage) und in den \(windowDays) Tagen ab "
                        + "diesem Tag bei \(TrendsEngine.format(afterMean)) (\(chosen.after.count) eingetragene Tage). Im Lauf der Zeit "
                        + "ändert sich vieles; das beschreibt deine Einträge und sagt nichts über das Medikament selbst aus."),
                confidence: TrendsEngine.confidence(forLoggedDays: min(chosen.before.count, chosen.after.count)),
                points: [],
                sampleSize: chosen.before.count + chosen.after.count))
        }
        return cards
    }

    /// Replace every placeholder in the finished cards. A medication: the user's own name for it when
    /// `names` has one, else "Medication 1", "Medication 2", … (the order the medications were first
    /// logged in). A body region: its label. Runs AFTER the claims scan, on purpose (see the file header).
    static func resolveMedicationNames(in insights: [Insight], names: [UUID: String]) -> [Insight] {
        insights.map { insight in
            guard insight.headline.contains(placeholderOpen) || insight.detail.contains(placeholderOpen) else { return insight }
            return Insight(
                id: insight.id, kind: insight.kind,
                headline: resolve(insight.headline, names: names),
                detail: resolve(insight.detail, names: names),
                window: insight.window, confidence: insight.confidence, points: insight.points,
                signalKey: insight.signalKey, sampleSize: insight.sampleSize,
                isInsufficiencyNotice: insight.isInsufficiencyNotice)
        }
    }

    /// The longest name that is put into a card.
    static let maxNameLength = 40

    private static func resolve(_ text: String, names: [UUID: String]) -> String {
        var out = ""
        var token: String?
        for character in text {
            if character == placeholderOpen {
                token = ""
            } else if character == placeholderClose, let current = token {
                out += displayName(forToken: current, names: names)
                token = nil
            } else if token != nil {
                token!.append(character)
            } else {
                out.append(character)
            }
        }
        return out
    }

    private static func displayName(forToken token: String, names: [UUID: String]) -> String {
        let parts = token.split(separator: "|", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[0] == regionToken {
            guard let index = Int(parts[1]), BodyRegion.allCases.indices.contains(index) else { return "" }
            return BodyRegion.allCases[index].displayName
        }
        let ordinal = parts.first.flatMap(Int.init) ?? 1
        if parts.count == 2, let id = UUID(uuidString: parts[1]), let raw = names[id] {
            // One line, no control characters, bounded length.
            let cleaned = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) })
                .trimmingCharacters(in: .whitespaces)
            if !cleaned.isEmpty {
                let bounded = String(cleaned.prefix(maxNameLength))
                return loc(bounded, de: quoted(bounded))
            }
        }
        return loc("Medication \(ordinal)", de: "Medikament \(ordinal)")
    }

    // MARK: - Pain regions: logged on x of the last 30 days.

    static func regionCards(_ snapshots: [DaySnapshot], today0: Date, calendar: Calendar) -> [Insight] {
        let recent = TrendsEngine.bucket(snapshots, window: .last30, endingAt: today0, calendar: calendar)
        let prior = TrendsEngine.priorBucket(snapshots, window: .last30, endingAt: today0, calendar: calendar) ?? []
        // "The 30 days before" is only said when the log reaches back that far.
        let priorStart = calendar.date(byAdding: .day, value: -(2 * windowDays - 1), to: today0)
        let hasFullPrior = priorStart.map { start in snapshots.contains { $0.day <= start } } ?? false

        func days(_ bucket: [DaySnapshot], _ region: BodyRegion) -> [DaySnapshot] {
            bucket.filter { snap in snap.pain.contains { $0.region == region } }
        }
        let ranked = BodyRegion.allCases
            .map { (region: $0, days: days(recent, $0)) }
            .filter { $0.days.count >= regionMinDays }
            .sorted { a, b in
                a.days.count != b.days.count ? a.days.count > b.days.count : a.region.rawValue < b.region.rawValue
            }

        return ranked.prefix(regionLimit).map { entry in
            let name = placeholder(region: entry.region)
            let count = entry.days.count
            let before = days(prior, entry.region).count
            let severities = entry.days.compactMap { snap in
                snap.pain.filter { $0.region == entry.region }.compactMap(\.severity).max()
            }.map(Double.init)

            var detail = hasFullPrior
                ? loc("You marked this area on \(count) of the last \(windowDays) days and on \(before) of the \(windowDays) days before.",
                      de: "Du hast diesen Bereich an \(count) der letzten \(windowDays) Tage markiert und an \(before) der \(windowDays) Tage davor.")
                : loc("You marked this area on \(count) of the last \(windowDays) days.",
                      de: "Du hast diesen Bereich an \(count) der letzten \(windowDays) Tage markiert.")
            if severities.count >= TrendsEngine.minLoggedDays, let mean = TrendsEngine.average(severities) {
                detail += loc(
                    " The marked severity averaged \(TrendsEngine.format(mean)) across \(severities.count) days with a severity.",
                    de: " Die markierte Stärke lag im Schnitt bei \(TrendsEngine.format(mean)) (\(severities.count) Tage mit Stärke).")
            }
            return Insight.derived(
                kind: .trend, window: .last30,
                signalKey: "pain.\(entry.region.rawValue).frequency",
                headline: loc(
                    "\(name): pain logged on \(count) of the last \(windowDays) days",
                    de: "\(name): Schmerz an \(count) der letzten \(windowDays) Tage eingetragen"),
                detail: detail,
                confidence: TrendsEngine.confidence(forLoggedDays: count),
                points: [],
                sampleSize: count)
        }
    }

    // MARK: - Clots: logged on x of the last N bleeding days.

    /// At most one card. The bleeding days are those between the last suppression period and today: while
    /// a period is going on there are none, and breakthrough bleeding never counts.
    static func clotCards(
        _ snapshots: [DaySnapshot], today0: Date, calendar: Calendar, suppression: Suppression
    ) -> [Insight] {
        let bleeding = snapshots.filter { snap in
            snap.flow != nil && calendar.startOfDay(for: snap.day) <= today0
                && !suppression.intersects(from: snap.day, through: today0, calendar: calendar)
        }
        let recent = bleeding.suffix(clotBleedingDays)
        let count = recent.filter(\.clots).count
        let total = recent.count
        guard total >= clotMinBleedingDays, count >= 1 else { return [] }

        // "The N bleeding days before" is only said when there are as many of them.
        let earlier = bleeding.dropLast(total).suffix(total)
        let compares = earlier.count == total
        let earlierCount = earlier.filter(\.clots).count
        var detail = compares
            ? loc("You logged clots on \(count) of your last \(total) bleeding days and on \(earlierCount) of the \(total) bleeding days before.",
                  de: "Du hast Blutklümpchen an \(count) deiner letzten \(total) Blutungstage eingetragen und an \(earlierCount) der \(total) Blutungstage davor.")
            : loc("You logged clots on \(count) of your last \(total) bleeding days.",
                  de: "Du hast Blutklümpchen an \(count) deiner letzten \(total) Blutungstage eingetragen.")
        // Absence is not 0: the other days are days without an entry, not days without clots.
        if count < total || (compares && earlierCount < total) {
            detail += loc(
                " On the other bleeding days, nothing was logged about clots.",
                de: " An den anderen Blutungstagen ist nichts zu Blutklümpchen eingetragen.")
        }
        return [Insight.derived(
            kind: .trend, window: .allTime,
            signalKey: "bleeding.clots.frequency",
            headline: loc(
                "Clots logged on \(count) of the last \(total) bleeding days",
                de: "Blutklümpchen an \(count) der letzten \(total) Blutungstage eingetragen"),
            detail: detail,
            confidence: TrendsEngine.confidence(forLoggedDays: total),
            points: [],
            sampleSize: total)]
    }

    // MARK: - Sleep hours and activity minutes in bands.

    /// One band of a banded card: its wording and the severities that fell into it.
    struct Band {
        let phraseEN: String
        let phraseDE: String
        var values: [Double] = []
    }

    static func bandCards(_ snapshots: [DaySnapshot]) -> [Insight] {
        var out: [Insight] = []
        if let card = bandCard(
            snapshots, value: { $0.sleepHours },
            lower: sleepLowerHours, upper: sleepUpperHours,
            bands: [
                Band(phraseEN: "under \(whole(sleepLowerHours)) hours of sleep", phraseDE: "unter \(whole(sleepLowerHours)) Stunden Schlaf"),
                Band(phraseEN: "\(whole(sleepLowerHours)) to \(whole(sleepUpperHours)) hours of sleep", phraseDE: "\(whole(sleepLowerHours)) bis \(whole(sleepUpperHours)) Stunden Schlaf"),
                Band(phraseEN: "over \(whole(sleepUpperHours)) hours of sleep", phraseDE: "über \(whole(sleepUpperHours)) Stunden Schlaf"),
            ],
            signalPrefix: "sleep.hours.bands",
            titleEN: "by hours of sleep", titleDE: "nach Schlafdauer") {
            out.append(card)
        }
        if let card = bandCard(
            snapshots, value: { $0.activityMinutes },
            lower: activityLowerMinutes, upper: activityUpperMinutes,
            bands: [
                Band(phraseEN: "under \(whole(activityLowerMinutes)) minutes of activity", phraseDE: "unter \(whole(activityLowerMinutes)) Minuten Aktivität"),
                Band(phraseEN: "\(whole(activityLowerMinutes)) to \(whole(activityUpperMinutes)) minutes of activity", phraseDE: "\(whole(activityLowerMinutes)) bis \(whole(activityUpperMinutes)) Minuten Aktivität"),
                Band(phraseEN: "over \(whole(activityUpperMinutes)) minutes of activity", phraseDE: "über \(whole(activityUpperMinutes)) Minuten Aktivität"),
            ],
            signalPrefix: "activity.minutes.bands",
            titleEN: "by minutes of activity", titleDE: "nach Aktivitätsminuten") {
            out.append(card)
        }
        return out
    }

    private static func whole(_ value: Double) -> String { String(Int(value)) }

    /// The banded card for the symptom with the most severity readings on days that carry the value,
    /// or `nil` when fewer than `bandMinCount` bands have `bandMinDays` days, or the band means lie
    /// within `bandMinSpread` of each other.
    static func bandCard(
        _ snapshots: [DaySnapshot],
        value: (DaySnapshot) -> Double?,
        lower: Double, upper: Double,
        bands template: [Band],
        signalPrefix: String,
        titleEN: String, titleDE: String
    ) -> Insight? {
        let withValue = snapshots.filter { value($0) != nil }
        var best: (type: SymptomType, count: Int)?
        for candidate in SymptomType.allCases {
            let count = withValue.filter { severity($0, candidate) != nil }.count
            guard count > 0 else { continue }
            if let current = best {
                let wins = count != current.count ? count > current.count : candidate.rawValue < current.type.rawValue
                if wins { best = (candidate, count) }
            } else {
                best = (candidate, count)
            }
        }
        guard let type = best?.type else { return nil }

        var bands = template
        for snap in withValue {
            guard let v = value(snap), let s = severity(snap, type) else { continue }
            let index = v < lower ? 0 : (v <= upper ? 1 : 2)
            bands[index].values.append(Double(s))
        }
        let shown = bands.filter { $0.values.count >= bandMinDays }
        guard shown.count >= bandMinCount else { return nil }
        let means = shown.compactMap { TrendsEngine.average($0.values) }
        guard means.count == shown.count, let highest = means.max(), let lowest = means.min(),
              highest - lowest >= bandMinSpread else { return nil }

        let label = TrendsEngine.displayName(type)
        let partsEN = zip(shown, means).map { band, mean in
            "\(TrendsEngine.format(mean)) across \(band.values.count) days with \(band.phraseEN)"
        }
        let partsDE = zip(shown, means).map { band, mean in
            "bei \(TrendsEngine.format(mean)) an \(band.values.count) Tagen mit \(band.phraseDE)"
        }
        let smallest = shown.map(\.values.count).min() ?? 0
        return Insight.derived(
            kind: .trend, window: .allTime,
            signalKey: "\(signalPrefix).symptom.\(type.rawValue)",
            headline: loc("\(label) severity \(titleEN)", de: "\(label): Stärke \(titleDE)"),
            detail: loc(
                "Average severity was \(joined(partsEN, and: "and")). This describes your log; with this few days per group, "
                    + "the order can change as you log more.",
                de: "Die Stärke lag im Schnitt \(joined(partsDE, and: "und")). Das beschreibt deine Einträge; bei so wenigen "
                    + "Tagen je Gruppe kann sich die Reihenfolge noch ändern."),
            confidence: smallest >= bandMediumDays ? .medium : .low,
            points: [],
            sampleSize: shown.reduce(0) { $0 + $1.values.count })
    }

    /// "a and b" / "a, b and c".
    private static func joined(_ parts: [String], and word: String) -> String {
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " \(word) " + parts[parts.count - 1]
    }
}
