// GitHub issue #45 — what the Insights screen shows first.
//
// Pure ordering rules, no UI and no store: which findings rank highest, which few a category shows
// before "Show all", and which are new since the last visit. The screen renders the result.
import Foundation
import EndoInsights

enum InsightsLayout {

    /// Findings named at the top of the screen.
    static let highlightLimit = 3
    /// Cards a category shows before the rest is folded behind "Show all".
    static let collapsedLimit = 4

    /// The categories in screen order. The early-warning card stays first (position, not styling).
    static let kindOrder: [InsightKind] = [.flare, .trend, .cyclePhase, .correlation, .recommendation]

    /// Real findings, without the "not enough data yet" notices.
    static func findings(_ insights: [Insight]) -> [Insight] {
        insights.filter { !$0.isInsufficiencyNotice }
    }

    /// The "not enough data yet" notices, shown together as one progress card.
    static func notices(_ insights: [Insight]) -> [Insight] {
        insights.filter(\.isInsufficiencyNotice)
    }

    /// Overview cards first (what changed, usual level, weekdays: they sum up many single trends), then
    /// strongest first: more confidence, then more logged days behind it, then a stable tie-break so
    /// the order never flickers between recomputes.
    static func ranked(_ insights: [Insight]) -> [Insight] {
        findings(insights).sorted { a, b in
            let aOverview = InsightSignal.isOverview(a.signalKey), bOverview = InsightSignal.isOverview(b.signalKey)
            if aOverview != bOverview { return aOverview }
            if a.confidence != b.confidence { return a.confidence > b.confidence }
            if a.sampleSize != b.sampleSize { return a.sampleSize > b.sampleSize }
            return a.signalKey < b.signalKey
        }
    }

    /// One category's findings, strongest first.
    static func ranked(_ insights: [Insight], kind: InsightKind) -> [Insight] {
        ranked(insights.filter { $0.kind == kind })
    }

    /// The few findings named at the top: the early-warning card when there is one, then possible
    /// associations, cycle-phase patterns and recommendations by strength. A plain count ("logged on 12
    /// days") is a trend and only fills what is left. One line per signal and per headline: the same
    /// trend over two time windows is named once.
    static func highlights(_ insights: [Insight]) -> [Insight] {
        let all = ranked(insights)
        let ordered = all.filter { $0.kind == .flare }
            + all.filter { $0.kind != .flare && $0.kind != .trend }
            + all.filter { $0.kind == .trend }
        var seenHeadlines = Set<String>(), seenKeys = Set<String>()
        let unique = ordered.filter { !seenHeadlines.contains($0.headline) && !seenKeys.contains($0.signalKey) && {
            seenHeadlines.insert($0.headline); seenKeys.insert($0.signalKey); return true
        }($0) }
        return Array(unique.prefix(highlightLimit))
    }

    /// The cards a category shows. Expanded: all of them. Folded: the strongest few, one per signal —
    /// a trend exists once per time window (7, 30, 90 days, all time), and four cards about the same
    /// symptom would fill the fold on their own.
    static func visible(_ ranked: [Insight], expanded: Bool) -> [Insight] {
        if expanded { return ranked }
        var seenKeys = Set<String>()
        return Array(ranked.filter { seenKeys.insert($0.signalKey).inserted }.prefix(collapsedLimit))
    }

    /// How many patterns still lack data. One per signal: the same notice exists once per time window.
    static func pendingCount(_ insights: [Insight]) -> Int {
        Set(notices(insights).map(\.signalKey)).count
    }

    // MARK: New since the last visit

    /// Findings whose key was not on screen at the last visit. On the very first visit nothing is
    /// marked: everything would be new, which says nothing.
    static func newKeys(_ insights: [Insight], seen: Set<String>?) -> Set<String> {
        guard let seen else { return [] }
        return Set(findings(insights).map(\.signalKey)).subtracting(seen)
    }

    /// The seen keys as stored (one per line), and back. `nil` means "never visited".
    static func encodeSeen(_ insights: [Insight]) -> String {
        findings(insights).map(\.signalKey).sorted().joined(separator: "\n")
    }

    static func decodeSeen(_ stored: String?) -> Set<String>? {
        stored.map { Set($0.split(separator: "\n").map(String.init)) }
    }
}
